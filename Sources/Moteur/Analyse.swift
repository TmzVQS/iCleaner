import Foundation

public struct Analyse: Sendable {
    public let lieux: Lieux
    public let inventaire: Inventaire
    let gardien: Gardien

    public init(_ lieux: Lieux, _ inventaire: Inventaire) {
        self.lieux = lieux; self.inventaire = inventaire; gardien = Gardien(lieux)
    }

    private struct Entree { let url: URL; let nom: String; let categorie: Categorie; let systeme: Bool }

    private func entrees() -> [Entree] {
        var r: [Entree] = []
        for (z, c) in Gardien.zonesUtilisateur {
            for u in Disque.contenu(lieux.biblio.appending(path: z)) {
                r.append(Entree(url: u, nom: nomReel(u, c), categorie: c, systeme: false))
            }
        }
        for (z, c) in Gardien.zonesSysteme {
            for u in Disque.contenu(lieux.biblioSysteme.appending(path: z)) {
                r.append(Entree(url: u, nom: u.lastPathComponent, categorie: c, systeme: true))
            }
        }
        for u in Disque.contenu(lieux.partage) { r.append(Entree(url: u, nom: u.lastPathComponent, categorie: .donnees, systeme: false)) }
        return r.filter { !Identifiants.estApple($0.nom) && !Identifiants.estApple($0.url.lastPathComponent) }
    }

    /// Certains conteneurs portent un nom aléatoire : leur vrai identifiant est dans leurs métadonnées.
    private func nomReel(_ u: URL, _ c: Categorie) -> String {
        guard c == .conteneur || c == .groupe, UUID(uuidString: u.lastPathComponent) != nil else { return u.lastPathComponent }
        return Disque.plist(u.appending(path: ".com.apple.containermanagerd.metadata.plist"))?["MCMMetadataIdentifier"] as? String
            ?? u.lastPathComponent
    }

    private func element(_ u: URL, _ c: Categorie, _ certitude: Certitude, _ raison: String, systeme: Bool = false) -> Element? {
        var certitude = certitude, raison = raison
        do { try gardien.verifier(u) } catch Refus.personnel {
            certitude = .protege
            raison = "Gardé : contient sans doute des sauvegardes ou des documents à toi"
        } catch Refus.illisible {
            certitude = .protege
            raison = "Gardé : macOS bloque la lecture de ce dossier. L'accès complet au disque permet de le vérifier"
        } catch { return nil }
        let admin = systeme || !FileManager.default.isDeletableFile(atPath: u.path)
        return Element(url: u, categorie: c, certitude: certitude, raison: raison, taille: Disque.taille(u), admin: admin)
    }

    // MARK: Désinstallation

    public func fichiers(de app: AppInstallee) -> [Element] {
        guard !app.apple, let bundle = element(app.url, .application, .sure, "L'application elle-même") else { return [] }
        var res = [bundle]
        let nomApp = Identifiants.simplifier(app.nom)
        let dernier = Identifiants.simplifier(app.identifiant.split(separator: ".").last.map(String.init) ?? "")
        let homonyme = inventaire.toutes.contains { $0.id != app.id && Identifiants.simplifier($0.nom) == nomApp }
        let morceaux = app.identifiant.split(separator: ".")
        let editeur = morceaux.count >= 3 ? Identifiants.simplifier(String(morceaux[1])) : ""

        let autresNoms = Set(inventaire.toutes.filter { $0.id != app.id }.map { Identifiants.simplifier($0.nom) })
        func ajouter(_ e: Entree, _ u: URL, _ c: Certitude, _ raison: String) {
            // Mots de passe, conversations… : jamais cochés d'office.
            let precieux = [.donnees, .conteneur, .groupe].contains(e.categorie) ? app.precieux : nil
            if let x = element(u, e.categorie, precieux == nil ? c : .aVerifier, precieux.map { "Peut contenir \($0)" } ?? raison, systeme: e.systeme) { res.append(x) }
        }

        for e in entrees() {
            let net = Identifiants.nettoyer(e.nom)
            let proprios = inventaire.proprietaires(net)
            if proprios.contains(where: { $0.id == app.id }) {
                let partage = proprios.count > 1
                ajouter(e, e.url, partage ? .aVerifier : .sure, partage ? "Partagé avec une autre copie de l'app" : "Porte l'identifiant de l'app")
                continue
            }
            if !proprios.isEmpty { continue }
            if e.categorie == .groupe, app.groupes.contains(e.nom) {
                let partage = inventaire.toutes.contains { $0.id != app.id && $0.groupes.contains(e.nom) }
                ajouter(e, e.url, partage ? .aVerifier : .sure, partage ? "Partagé avec une autre app" : "Déclaré dans la signature de l'app")
                continue
            }
            if e.categorie == .arrierePlan, let p = Taches.programme(e.url), lieux.resoudre(p).path.hasPrefix(app.url.path + "/") {
                ajouter(e, e.url, .sure, "Lance un programme de l'app")
                continue
            }
            guard [.donnees, .cache, .journaux].contains(e.categorie), nomApp.count >= 3 else { continue }
            let n = Identifiants.simplifier(e.nom)
            if n == nomApp {
                ajouter(e, e.url, .aVerifier, homonyme ? "Même nom, mais plusieurs apps le portent" : "Même nom que l'app")
            } else if Identifiants.prolonge(e.nom, app.nom, autres: autresNoms) {
                ajouter(e, e.url, .aVerifier, "Son nom commence comme celui de l'app")
            } else if e.categorie != .journaux, editeur.count >= 3, n.hasPrefix(editeur) || editeur.hasPrefix(n), n.count >= 3 {
                for u in Disque.contenu(e.url) {
                    let s = Identifiants.simplifier(u.lastPathComponent)
                    if s == nomApp || (dernier.count >= 4 && s == dernier) {
                        ajouter(e, u, .aVerifier, "Dossier de l'app chez son éditeur")
                    }
                }
            }
        }
        return res
    }

    // MARK: Restes

    /// - Parameter connue: demande à macOS s'il connaît encore une app avec cet identifiant.
    /// - Parameter parties: apps supprimées récemment, pour reconnaître leurs dossiers au nom.
    public func restes(parties: [AppPartie] = [], connue: @Sendable (String) -> Bool = { _ in false }) -> [Reste] {
        let editeurs = Set(inventaire.toutes.flatMap(\.tousIdentifiants).map(Identifiants.editeur))
        let groupesInstalles = Set(inventaire.toutes.flatMap(\.groupes))
        let nomsInstalles = Set(inventaire.toutes.map { Identifiants.simplifier($0.nom) })
        let toutes = entrees()
        var paquets: [String: [Element]] = [:]
        var noms: [String: String] = [:]
        var memoire: [String: Bool] = [:]

        for e in toutes {
            let net = Identifiants.nettoyer(e.nom)
            guard Identifiants.ressembleAUnIdentifiant(net), !Identifiants.ignorePourLesRestes(net),
                  !groupesInstalles.contains(e.nom), inventaire.proprietaires(net).isEmpty else { continue }
            let cle = Identifiants.racineApp(net)
            if memoire[cle] == nil { memoire[cle] = connue(cle) || connue(net) }
            if memoire[cle] == true { continue }

            var certitude = Certitude.sure
            var raison = "Aucune app installée n'a cet identifiant"
            if e.categorie == .arrierePlan, let p = Taches.programme(e.url) {
                if !Disque.existe(lieux.resoudre(p)) { raison = "Lance un programme qui n'existe plus" }
                else if !p.contains("/PrivilegedHelperTools/") { continue }
            }
            if editeurs.contains(Identifiants.editeur(net)) {
                certitude = .aVerifier
                raison = "Une autre app du même éditeur est installée"
            }
            if Identifiants.rappelle(net, nomsInstalles) {
                certitude = .aVerifier
                raison = "Une app installée porte un nom proche"
            }
            if let p = Identifiants.precieux(net), [.donnees, .conteneur, .groupe].contains(e.categorie) {
                certitude = .aVerifier
                raison = "Peut contenir \(p)"
            }
            // Tout le monde peut y déposer un fichier : jamais coché d'office.
            if e.url.deletingLastPathComponent().path == lieux.partage.path { certitude = .aVerifier }
            guard let x = element(e.url, e.categorie, certitude, raison, systeme: e.systeme) else { continue }
            paquets[cle, default: []].append(x)
            if noms[cle] == nil {
                let i = cle.split(separator: ".").count - 1
                let m = Self.morceauxOriginaux(e.nom, net)
                noms[cle] = Taches.base.first { $0.prefixe == cle }?.nom ?? (i < m.count ? m[i] : cle)
            }
        }
        // Tâches sans identifiant classique, mais dont le programme a disparu.
        for e in toutes where e.categorie == .arrierePlan {
            guard !paquets.values.joined().contains(where: { $0.url == e.url }), inventaire.proprietaires(Identifiants.nettoyer(e.nom)).isEmpty,
                  let p = Taches.programme(e.url), p.hasPrefix("/"), !Disque.existe(lieux.resoudre(p)),
                  let x = element(e.url, e.categorie, .aVerifier, "Lance un programme introuvable", systeme: e.systeme) else { continue }
            paquets[e.nom, default: []].append(x)
            noms[e.nom] = e.url.deletingPathExtension().lastPathComponent
        }
        // Un dossier au nom simple (« Voxal ») n'est proposé que si un identifiant orphelin porte le même nom.
        for e in toutes where [.donnees, .cache, .journaux].contains(e.categorie) {
            let n = Identifiants.simplifier(e.nom)
            guard n.count >= 4, !nomsInstalles.contains(n), !Identifiants.ressembleAUnIdentifiant(Identifiants.nettoyer(e.nom)),
                  let cle = noms.first(where: { Identifiants.simplifier($0.value) == n })?.key,
                  let x = element(e.url, e.categorie, .aVerifier, "Même nom que l'app disparue", systeme: e.systeme) else { continue }
            paquets[cle, default: []].append(x)
        }
        // Les apps qu'on sait parties : leurs dossiers se reconnaissent à leur nom, même sans identifiant.
        let installes = Set(inventaire.toutes.map { $0.identifiant.lowercased() })
        var pris = Set(paquets.values.joined().map(\.id))
        for p in parties where !installes.contains(p.identifiant.lowercased()) {
            let nom = Identifiants.simplifier(p.nom), cle = Identifiants.racineApp(p.identifiant)
            guard nom.count >= 3, !nomsInstalles.contains(nom) else { continue }
            if paquets[cle] != nil { noms[cle] = p.nom }
            for e in toutes where [.donnees, .cache, .journaux].contains(e.categorie) && !pris.contains(e.url.path) {
                guard Identifiants.simplifier(e.nom) == nom || Identifiants.prolonge(e.nom, p.nom, autres: nomsInstalles),
                      inventaire.proprietaires(Identifiants.nettoyer(e.nom)).isEmpty else { continue }
                let raison = Identifiants.precieux(p.identifiant).map { "Peut contenir \($0)" } ?? "Porte le nom de \(p.nom), que tu as supprimée"
                guard let x = element(e.url, e.categorie, .aVerifier, raison, systeme: e.systeme) else { continue }
                paquets[cle, default: []].append(x)
                noms[cle] = p.nom
                pris.insert(x.id)
            }
        }
        return paquets.map { Reste(id: $0.key, nom: noms[$0.key] ?? $0.key, elements: $0.value) }
            .sorted { $0.taille > $1.taille }
    }

    private static func morceauxOriginaux(_ nom: String, _ net: String) -> [String] {
        guard let r = nom.range(of: net, options: .caseInsensitive) else { return net.split(separator: ".").map(String.init) }
        return nom[r].split(separator: ".").map(String.init)
    }

    // MARK: Fichiers recréables

    public func recreables() -> [Recreable] {
        Gardien.recreables.compactMap { r in
            let u = lieux.maison.appending(path: r.chemin)
            guard Disque.existe(u), !Disque.estLien(u), let x = element(u, .recreable, .sure, r.texte), x.taille >= 1_000_000 else { return nil }
            return Recreable(nom: r.nom, texte: r.texte, element: x)
        }.sorted { $0.element.taille > $1.element.taille }
    }

    // MARK: Installateurs

    public func installateurs() -> [Installateur] {
        lieux.dossiersInstallateurs.flatMap(Disque.contenu).compactMap { u in
            guard Gardien.extensionsInstallateur.contains(u.pathExtension.lowercased()), !Disque.estLien(u),
                  let x = element(u, .installateur, .sure, "Fichier d'installation") else { return nil }
            let v = try? u.resourceValues(forKeys: [.addedToDirectoryDateKey, .contentModificationDateKey])
            let date = (lieux.fictif ? nil : v?.addedToDirectoryDate) ?? v?.contentModificationDate ?? Date()
            return Installateur(element: x, date: date)
        }.sorted { $0.element.taille > $1.element.taille }
    }

    // MARK: Arrière-plan

    public func taches() -> [TacheFond] {
        let actives = lieux.fictif ? [:] : Taches.actives()
        var r: [TacheFond] = []
        for (base, z, tout) in [(lieux.biblio, "LaunchAgents", false), (lieux.biblioSysteme, "LaunchAgents", true),
                                (lieux.biblioSysteme, "LaunchDaemons", true)] {
            for u in Disque.contenu(base.appending(path: z)) where u.pathExtension == "plist" {
                guard !Identifiants.estApple(u.lastPathComponent), let d = Disque.plist(u) else { continue }
                let label = d["Label"] as? String ?? u.deletingPathExtension().lastPathComponent
                let prog = Taches.programme(u)
                let cible = prog.map(lieux.resoudre)
                let absent = prog?.hasPrefix("/") == true && !Disque.existe(cible!)
                let net = Identifiants.nettoyer(label)
                let app = inventaire.toutes.first { a in cible?.path.hasPrefix(a.url.path + "/") == true }
                    ?? inventaire.proprietaires(net).first
                let connu = Taches.connu(net)
                let nomBundle = prog.flatMap(Taches.nomApp)
                let nom = app?.nom ?? connu?.nom ?? nomBundle ?? label
                let editeur = (absent ? nil : cible.flatMap(Signature.editeur)) ?? connu?.editeur
                var texte = connu?.texte ?? (app != nil ? "Fait partie de \(app!.nom), qui est installée sur ce Mac."
                                                       : (absent ? "Laissé par une app qui n'est plus là."
                                                                    : "iCleaner ne connaît pas ce programme. Regarde son emplacement avant de décider."))
                if absent { texte += " Le programme n'existe plus : ce lancement ne sert plus à rien." }
                let x = element(u, .arrierePlan, absent && app == nil ? .sure : .aVerifier,
                                absent ? "Lance un programme qui n'existe plus" : "Lancement en arrière-plan", systeme: tout)
                guard let x else { continue }
                r.append(TacheFond(url: u, label: label, nom: nom, editeur: editeur, explication: texte, quand: Taches.quand(d),
                                   programme: prog, etat: absent ? .orpheline : (actives[label] == true ? .active : .inactive),
                                   toutLeMac: tout, element: x))
            }
        }
        return r.sorted { ($0.etat == .orpheline ? 0 : 1, $0.nom.lowercased()) < ($1.etat == .orpheline ? 0 : 1, $1.nom.lowercased()) }
    }
}

enum Taches {
    static func programme(_ plist: URL) -> String? {
        guard let d = Disque.plist(plist) else { return nil }
        return d["Program"] as? String ?? (d["ProgramArguments"] as? [String])?.first
    }

    static func nomApp(_ chemin: String) -> String? {
        chemin.split(separator: "/").first { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }
    }

    /// Label → en cours d'exécution. Seulement la session de l'utilisateur : le reste demande les droits d'admin.
    static func actives() -> [String: Bool] {
        var r: [String: Bool] = [:]
        for l in Commande.lancer("/bin/launchctl", ["list"]).split(separator: "\n").dropFirst() {
            let c = l.split(separator: "\t")
            if c.count == 3 { r[String(c[2])] = c[0] != "-" }
        }
        return r
    }

    static func quand(_ d: [String: Any]) -> String {
        if d["KeepAlive"] as? Bool == true { return "Toujours relancé" }
        if let s = d["StartInterval"] as? Int {
            return s < 3600 ? "Toutes les \(max(1, s / 60)) min" : (s < 7200 ? "Toutes les heures" : "Toutes les \(s / 3600) h")
        }
        if d["StartCalendarInterval"] != nil { return "À heure fixe" }
        if d["RunAtLoad"] as? Bool == true { return "À l'ouverture de session" }
        return "À la demande"
    }

    struct Connu { let prefixe, nom, editeur, texte: String }
    static func connu(_ net: String) -> Connu? { base.first { net.hasPrefix($0.prefixe) } }

    static let base: [Connu] = [
        Connu(prefixe: "com.radiosilenceapp", nom: "Radio Silence", editeur: "Juuso Salonen",
              texte: "Pare-feu qui bloque l'accès à Internet des apps de ton choix. Juuso Salonen est son développeur."),
        Connu(prefixe: "com.microsoft.update", nom: "Microsoft AutoUpdate", editeur: "Microsoft",
              texte: "Cherche les mises à jour des apps Microsoft (Teams, Word, Excel…). Inutile si tu n'en as plus."),
        Connu(prefixe: "com.microsoft.autoupdate", nom: "Microsoft AutoUpdate (assistant)", editeur: "Microsoft",
              texte: "Installe les mises à jour des apps Microsoft avec les droits d'administrateur."),
        Connu(prefixe: "com.microsoft.office.licensing", nom: "Licence Microsoft Office", editeur: "Microsoft",
              texte: "Vérifie la licence de Word, Excel et PowerPoint. Inutile sans Office."),
        Connu(prefixe: "com.nchsoftware", nom: "NCH Software", editeur: "NCH Software",
              texte: "Assistant d'une app audio de NCH (Voxal, WavePad, MixPad…)."),
        Connu(prefixe: "com.pcloud", nom: "pCloud", editeur: "pCloud",
              texte: "Affiche le stockage en ligne pCloud comme un disque dans le Finder."),
        Connu(prefixe: "com.macpaw", nom: "CleanMyMac", editeur: "MacPaw", texte: "Surveillance et mises à jour de CleanMyMac."),
        Connu(prefixe: "com.riot", nom: "Riot Client", editeur: "Riot Games", texte: "Vérifie les jeux Riot installés, comme League of Legends."),
        Connu(prefixe: "com.google.keystone", nom: "Mises à jour Google", editeur: "Google", texte: "Met à jour Chrome et les autres apps Google."),
        Connu(prefixe: "com.google.googleupdater", nom: "Mises à jour Google", editeur: "Google", texte: "Met à jour Chrome et les autres apps Google."),
        Connu(prefixe: "com.adobe", nom: "Adobe", editeur: "Adobe", texte: "Mises à jour et services des apps Adobe."),
        Connu(prefixe: "com.valvesoftware", nom: "Steam", editeur: "Valve", texte: "Nettoyage et mises à jour de Steam."),
        Connu(prefixe: "com.blizzard", nom: "Battle.net", editeur: "Blizzard", texte: "Met à jour Battle.net et les jeux Blizzard."),
        Connu(prefixe: "net.battle", nom: "Battle.net", editeur: "Blizzard", texte: "Met à jour Battle.net et les jeux Blizzard."),
        Connu(prefixe: "com.docker", nom: "Docker", editeur: "Docker", texte: "Assistant réseau de Docker Desktop."),
        Connu(prefixe: "homebrew.mxcl.mysql", nom: "MySQL", editeur: "Homebrew",
              texte: "Serveur de bases de données installé avec Homebrew. Garde-le si tu as des bases dessus."),
        Connu(prefixe: "homebrew.", nom: "Service Homebrew", editeur: "Homebrew",
              texte: "Service installé avec Homebrew. Il se gère avec « brew services » dans Terminal."),
        Connu(prefixe: "proton mail bridge", nom: "Proton Mail Bridge", editeur: "Proton AG", texte: "Relie Proton Mail à une app de mail classique."),
    ]
}
