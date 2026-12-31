import Foundation
import Testing
@testable import Moteur

/// Chaque test travaille dans son propre faux Mac, dans le dossier temporaire.
final class MoteurTests {
    let dossier: URL
    let l: Lieux
    init() throws {
        dossier = FileManager.default.temporaryDirectory.appending(path: "iCleanerTests-\(UUID().uuidString)")
        l = try FauxMac.creer(dans: dossier, octetsParKo: 10)
    }
    deinit { try? FileManager.default.removeItem(at: dossier) }

    var analyse: Analyse { Analyse(l, Inventaire.lire(l)) }
    func app(_ nom: String) throws -> AppInstallee { try #require(Inventaire.lire(l).apps.first { $0.nom == nom }) }
    func courts(_ e: [Element]) -> Set<String> { Set(e.map { l.cheminCourt($0.url) }) }
    func existe(_ base: URL, _ c: String) -> Bool { FileManager.default.fileExists(atPath: base.appending(path: c).path) }
    func empreinte() -> Set<String> {
        Set((FileManager.default.enumerator(atPath: dossier.path)?.allObjects as? [String]) ?? [])
    }

    @Test func listeLesAppsAvecLeurTaille() throws {
        let apps = Inventaire.lire(l).apps
        #expect(apps.count == 7)
        #expect(try app("Safran").apple)
        let t = Disque.taille(try app("Papillon Notes").url)
        #expect(t >= 480_000 && t < 520_000)
    }

    @Test func trouveLesFichiersDUneApp() throws {
        let f = analyse.fichiers(de: try app("Papillon Notes"))
        #expect(courts(f.filter { $0.certitude == .sure }) == [
            "/Applications/Papillon Notes.app",
            "~/Library/Application Support/com.papillon.notes", "~/Library/Caches/com.papillon.notes",
            "~/Library/Preferences/com.papillon.notes.plist", "~/Library/Containers/com.papillon.notes.widget",
            "~/Library/Saved Application State/com.papillon.notes.savedState",
            "~/Library/HTTPStorages/com.papillon.notes.binarycookies", "~/Library/LaunchAgents/com.papillon.notes.rappel.plist",
        ])
        // Le nom seul ne suffit pas : proposé, mais à vérifier.
        #expect(courts(f.filter { $0.certitude == .aVerifier }) == ["~/Library/Application Support/Papillon Notes", l.cheminCourt(l.partage.appending(path: "Papillon Notes_assistant"))])
    }

    @Test func neMelangePasDeuxAppsAuNomProche() throws {
        let notes = courts(analyse.fichiers(de: try app("Papillon Notes")))
        #expect(!notes.contains("~/Library/Caches/com.papillon.notes.pro"))
        #expect(!notes.contains("~/Library/Preferences/com.papillon.notesque.plist"))
        #expect(courts(analyse.fichiers(de: try app("Papillon Notes Pro"))).contains("~/Library/Caches/com.papillon.notes.pro"))
    }

    @Test func trouveLeDossierChezLEditeur() throws {
        let f = analyse.fichiers(de: try app("Studio Corail"))
        #expect(courts(f).contains("~/Library/Application Support/Corail/Studio Corail"))
        #expect(!courts(f).contains("~/Library/Application Support/Corail"))
    }

    @Test func gardeLesSauvegardesDeJeux() throws {
        let f = analyse.fichiers(de: try app("Pixel Quête"))
        let s = try #require(f.first { $0.url.lastPathComponent == "io.pixelquete.jeu" && $0.categorie == .donnees })
        #expect(s.certitude == .protege)
        let b = Nettoyeur(l).mettreALaCorbeille(f)
        #expect(b.echecs.map(\.url) == [s.url])
        #expect(existe(l.biblio, "Application Support/io.pixelquete.jeu/saves/partie1.sav"))
        #expect(!existe(l.racine, "Applications/Pixel Quête.app"))
    }

    @Test func lesAppsAppleSontIntouchables() throws {
        let a = try app("Safran")
        #expect(analyse.fichiers(de: a).isEmpty)
        #expect(throws: Refus.apple) { try Gardien(l).verifier(a.url) }
    }

    @Test func trouveLesRestes() throws {
        let r = analyse.restes()
        let montage = try #require(r.first { $0.nom == "Montage" })
        #expect(courts(montage.elements) == [
            "~/Library/Application Support/com.vieuxstudio.Montage", "~/Library/Application Support/Montage",
            "~/Library/Caches/com.vieuxstudio.Montage", "~/Library/Preferences/com.vieuxstudio.Montage.plist",
            "/Library/LaunchDaemons/com.vieuxstudio.Montage.assistant.plist",
        ])
        #expect(montage.elements.first { $0.url.lastPathComponent == "Montage" }?.certitude == .aVerifier)
        let tous = courts(r.flatMap(\.elements))
        #expect(tous.contains("/Library/LaunchAgents/com.radiosilenceapp.agent.plist"))
        for interdit in ["Knowledge", "apple", "mysql", "pixelquete", "Documents", "Music"] {
            #expect(!tous.contains { $0.contains(interdit) }, "\(interdit) ne doit pas être un reste")
        }
        let jeu = try #require(r.flatMap(\.elements).first { $0.url.path.contains("vieuxjeu") })
        #expect(jeu.certitude == .protege)
    }

    @Test func memeEditeurRendLeResteIncertain() throws {
        let e = try #require(analyse.restes().flatMap(\.elements).first { $0.url.path.contains("AncienOutil") })
        #expect(e.certitude == .aVerifier)
    }

    @Test func unDossierIllisibleEstVerrouille() throws {
        let d = l.biblio.appending(path: "Caches/com.vieuxstudio.Montage")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: d.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: d.path) }
        let e = try #require(analyse.restes().flatMap(\.elements).first { $0.url == d })
        #expect(e.certitude == .protege)
        #expect(throws: Refus.illisible) { try Gardien(l).verifier(d) }
        #expect(Nettoyeur(l).mettreALaCorbeille([e]).deplaces.isEmpty)
    }

    @Test func uneAppQuiAChangeDIdentifiantEstIncertaine() throws {
        try FauxMac.fichier(l.biblio, "Preferences/net.ancien.Minuteur.plist", 1)
        try FauxMac.fichier(l.biblio, "Caches/com.onevcat.Kingfisher.ImageCache/x", 1)
        let e = analyse.restes().flatMap(\.elements)
        #expect(e.first { $0.url.path.contains("net.ancien") }?.certitude == .aVerifier)
        #expect(!e.contains { $0.url.path.contains("Kingfisher") })
    }

    @Test func regroupeLesFichiersDUneMemeApp() throws {
        let r = try #require(analyse.restes().first { $0.nom == "Radio Silence" })
        #expect(r.elements.count == 2)
        #expect(Identifiants.racineApp("org.nxnative.0100cc00102b4000") == "org.nxnative")
    }

    @Test func unIdentifiantConnuDeMacOSNEstPasUnReste() {
        #expect(!analyse.restes(connue: { $0.contains("vieuxstudio") }).contains { $0.nom == "Montage" })
    }

    @Test func expliqueLArrierePlan() throws {
        let t = analyse.taches()
        let radio = try #require(t.first { $0.nom == "Radio Silence" })
        #expect(radio.etat == .orpheline && radio.editeur == "Juuso Salonen" && radio.toutLeMac)
        #expect(radio.explication.contains("Pare-feu"))
        #expect(t.first { $0.nom == "MySQL" }?.etat == .inactive)
        #expect(t.first { $0.nom == "Papillon Notes" }?.quand == "À l'ouverture de session")
    }

    @Test func trouveSeulementLesInstallateurs() {
        let i = analyse.installateurs()
        #expect(Set(i.map { $0.element.url.lastPathComponent }) ==
            ["Studio Corail 12.dmg", "Montage-Installer.pkg", "Minuteur.dmg", "Pilote imprimante.pkg"])
        #expect(i.first { $0.element.url.lastPathComponent == "Minuteur.dmg" }?.jours() == 3)
    }

    @Test func lAnalyseNeModifieRien() throws {
        let avant = empreinte()
        let a = analyse
        for x in a.inventaire.apps { _ = a.fichiers(de: x) }
        _ = a.restes(); _ = a.taches(); _ = a.installateurs()
        #expect(empreinte() == avant)
    }

    @Test func metALaCorbeillePuisRemetEnPlace() throws {
        let avant = empreinte()
        let f = analyse.fichiers(de: try app("Papillon Notes")).filter { $0.certitude == .sure }
        let n = Nettoyeur(l)
        let b = n.mettreALaCorbeille(f)
        #expect(b.echecs.isEmpty && b.deplaces.count == f.count)
        for d in b.deplaces {
            #expect(!FileManager.default.fileExists(atPath: d.origine.path))
            #expect(try #require(d.corbeille).path.hasPrefix(l.corbeille.path + "/"))
        }
        #expect(existe(l.racine, "Applications/Papillon Notes Pro.app"))
        #expect(n.remettre(b.deplaces).isEmpty)
        #expect(empreinte().subtracting(avant) == ["Maison/.Trash"])
        #expect(avant.isSubset(of: empreinte()))
    }

    @Test func annulerNEcraseRien() throws {
        let f = analyse.fichiers(de: try app("Minuteur"))
        let n = Nettoyeur(l)
        let b = n.mettreALaCorbeille(f)
        try FauxMac.fichier(l.maison, "Applications/Minuteur.app/nouveau", 1)
        #expect(n.remettre(b.deplaces).count == 1)
        #expect(existe(l.maison, "Applications/Minuteur.app/nouveau"))
    }

    @Test func leGardienRefuseToutLeReste() throws {
        let g = Gardien(l)
        let interdits = [
            l.maison, l.biblio, l.racine, l.racine.appending(path: "Applications"), l.biblio.appending(path: "Caches"),
            l.biblio.appending(path: "Preferences/com.apple.dock.plist"), l.biblio.appending(path: "Group Containers/group.com.apple.notes"),
            l.biblio.appending(path: "Keychains/login.keychain-db"), l.biblio.appending(path: "Keychains"),
            l.maison.appending(path: "Documents"), l.maison.appending(path: "Documents/com.vieuxstudio.Montage"),
            l.maison.appending(path: "Music/Montage.m4a"), l.maison.appending(path: "Downloads/photo-vacances.jpg"),
            l.maison.appending(path: "Downloads/Projet/release.dmg"), l.maison.appending(path: "Downloads/Projet"),
            l.biblio.appending(path: "Caches/../Keychains"), l.biblio.appending(path: "Application Support/Knowledge"),
            l.racine.appending(path: "Applications/Papillon Notes.app/Contents"),
            URL(fileURLWithPath: "/System/Library"), URL(fileURLWithPath: "/usr/bin/true"),
        ]
        for u in interdits { #expect(throws: Refus.self, "\(u.path) aurait dû être refusé") { try g.verifier(u) } }
    }

    @Test func leGardienNeSuitPasLesLiens() throws {
        let fm = FileManager.default
        // Une zone autorisée remplacée par un lien vers Documents.
        try fm.removeItem(at: l.biblio.appending(path: "Logs"))
        try fm.createSymbolicLink(at: l.biblio.appending(path: "Logs"), withDestinationURL: l.maison.appending(path: "Documents"))
        #expect(throws: Refus.lien) { try Gardien(l).verifier(l.biblio.appending(path: "Logs/com.vieuxstudio.Montage")) }
        // Un lien posé dans une zone : seul le lien part, pas sa cible.
        let lien = l.biblio.appending(path: "Caches/com.vieuxstudio.lien")
        try fm.createSymbolicLink(at: lien, withDestinationURL: l.maison.appending(path: "Documents"))
        let e = Element(url: lien, categorie: .cache, certitude: .sure, raison: "", taille: 0, admin: false)
        #expect(Nettoyeur(l).mettreALaCorbeille([e]).echecs.isEmpty)
        #expect(existe(l.maison, "Documents/com.vieuxstudio.Montage/film.mov"))
    }

    @Test func fonctionneAussiDerriereUnLien() throws {
        let d = URL(fileURLWithPath: "/tmp/iCleanerTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: d) }
        let l = try FauxMac.creer(dans: d, octetsParKo: 10)
        #expect(Analyse(l, Inventaire.lire(l)).restes().count >= 3)
    }

    @Test func siLAppResisteSesReglagesRestent() throws {
        let f = analyse.fichiers(de: try app("Papillon Notes"))
        try FileManager.default.removeItem(at: try app("Papillon Notes").url)
        let b = Nettoyeur(l).mettreALaCorbeille(f)
        #expect(b.deplaces.isEmpty && b.echecs.count == 1)
        #expect(existe(l.biblio, "Preferences/com.papillon.notes.plist"))
    }

    @Test func unTemoinAbsentNeVeutPasDireRefuse() throws {
        let absent = dossier.appending(path: "absent").path, ferme = dossier.appending(path: "ferme"), ouvert = dossier.path
        try FileManager.default.createDirectory(at: ferme, withIntermediateDirectories: true, attributes: [.posixPermissions: 0])
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ferme.path) }
        #expect(Disque.accesComplet(temoins: [absent]))
        #expect(!Disque.accesComplet(temoins: [absent, ferme.path]))
        #expect(Disque.accesComplet(temoins: [absent, ferme.path, ouvert]))
    }

    @Test func nettoieLesIdentifiants() {
        #expect(Identifiants.nettoyer("ABCDE12345.group.com.x.y.plist") == "com.x.y")
        #expect(Identifiants.nettoyer("group.com.x.y") == "com.x.y")
        #expect(!Identifiants.correspond("com.foo.autre", "com.foo"))
        #expect(!Identifiants.ressembleAUnIdentifiant("default.store.shm"))
        #expect(Identifiants.editeur("io.github.moi.App") == "io.github.moi")
        #expect(Identifiants.estApple("243LU875E5.groups.com.apple.podcasts"))
    }

    // MARK: 2.0

    @Test func lesDonneesDUnNavigateurNeSontPasCochees() throws {
        let a = try app("Boussole")
        #expect(a.precieux == Identifiants.favoris)
        #expect(try app("Papillon Notes").precieux == nil)
        let f = analyse.fichiers(de: a)
        let donnees = try #require(f.first { $0.url.path.hasSuffix("Application Support/net.boussole.navigateur") })
        #expect(donnees.certitude == .aVerifier)
        #expect(f.first { $0.categorie == .cache }?.certitude == .sure)
        #expect(Identifiants.precieux("org.whispersystems.signal-desktop") == "tes conversations")
        #expect(Identifiants.precieux("org.mozilla.thunderbird") == "tes e-mails")
        #expect(Identifiants.precieux("ch.protonmail.drive") == nil)
        #expect(Identifiants.precieux("com.brave.Browser") == Identifiants.favoris)
    }

    @Test func leDossierPartageNeDonneQueDesDossiersAVerifier() throws {
        try FauxMac.fichier(l.partage, "com.vieuxstudio.Montage/cache.bin", 1)
        try FauxMac.fichier(l.partage, "com.vieuxstudio.rapport", 1)
        try FauxMac.fichier(l.partage, "photo.jpg", 1)
        let g = Gardien(l)
        #expect(throws: Refus.self) { try g.verifier(l.partage) }
        #expect(throws: Refus.self) { try g.verifier(l.partage.appending(path: "com.vieuxstudio.rapport")) }
        #expect(throws: Refus.self) { try g.verifier(l.partage.appending(path: "photo.jpg")) }
        #expect(throws: Refus.self) { try g.verifier(l.partage.appending(path: "Studio Corail/licence.bin")) }
        let e = analyse.restes().flatMap(\.elements).filter { $0.url.path.hasPrefix(l.partage.path + "/") }
        #expect(e.contains { $0.url.lastPathComponent == "com.vieuxstudio.Montage" })
        #expect(e.allSatisfy { $0.certitude != .sure })
    }

    @Test func reconnaitLesRestesDUneAppPartieASonNom() throws {
        try FauxMac.fichier(l.partage, "Vieux Lecteur_5/x.bin", 1)
        #expect(!analyse.restes().flatMap(\.elements).contains { $0.url.lastPathComponent == "Vieux Lecteur_5" })
        let r = analyse.restes(parties: [AppPartie(nom: "Vieux Lecteur", identifiant: "fr.disparu.lecteur")])
        let x = try #require(r.first { $0.nom == "Vieux Lecteur" }?.elements.first)
        #expect(x.certitude == .aVerifier)
        // Une app encore installée ne laisse pas de restes.
        let n = analyse.restes(parties: [AppPartie(nom: "Papillon Notes", identifiant: "com.papillon.notes")]).flatMap(\.elements)
        #expect(!n.contains { $0.url.lastPathComponent.hasPrefix("Papillon Notes") })
        #expect(Identifiants.prolonge("CleanMyMac_5_HealthMonitor", "CleanMyMac_5", autres: []))
        #expect(!Identifiants.prolonge("Papillon Notes Pro", "Papillon Notes", autres: ["papillonnotespro"]))
        #expect(!Identifiants.prolonge("Notesque", "Notes", autres: []))
    }

    @Test func lHistoriquePermetDeRemettrePlusTard() throws {
        let a = try app("Papillon Notes"), avant = empreinte()
        let b = Nettoyeur(l).mettreALaCorbeille(analyse.fichiers(de: a).filter { $0.certitude == .sure })
        Historique(l).ecrire([Passage(titre: "x", app: a, bilan: b)])
        // Plus tard, dans une nouvelle session.
        let p = try #require(Historique(l).lire().first)
        #expect(p.identifiantApp == "com.papillon.notes" && p.recuperables.count == b.deplaces.count)
        #expect(Nettoyeur(l).remettre(p.recuperables).isEmpty)
        #expect(avant.isSubset(of: empreinte()))
        #expect(p.recuperables.isEmpty)
    }

    @Test func unHistoriqueTrafiqueNeDeplaceRien() throws {
        try FauxMac.fichier(l.corbeille, "x.txt", 1)
        let dansLaCorbeille = l.corbeille.appending(path: "x.txt"), documents = l.maison.appending(path: "Documents")
        try FauxMac.fichier(documents, "secret.txt", 1)
        let secret = documents.appending(path: "secret.txt")
        let mauvais: [(URL, URL)] = [
            (l.maison.appending(path: ".zshrc"), dansLaCorbeille), (documents.appending(path: "a.txt"), dansLaCorbeille),
            (l.biblio.appending(path: "Preferences/com.apple.dock.plist"), dansLaCorbeille),
            (l.biblio.appending(path: "Caches/com.x.y"), secret), (l.biblio.appending(path: "Caches/com.x.y"), l.corbeille.appending(path: "../Documents/secret.txt")),
        ]
        for (o, c) in mauvais { #expect(Nettoyeur(l).remettre([.init(origine: o, corbeille: c, taille: 0)]).count == 1, "\(o.path)") }
        #expect(Disque.existe(secret) && Disque.existe(dansLaCorbeille))
    }

    @Test func seulsLesCachesPrevusSontRecreables() throws {
        let r = analyse.recreables()
        #expect(Set(r.map(\.nom)).isSubset(of: Set(Gardien.recreables.map(\.nom))))
        let g = Gardien(l)
        try g.verifier(l.maison.appending(path: ".gradle/caches"))
        for c in [".gradle", ".gradle/caches/jars.bin", "Library/Developer", "Library/Developer/Xcode", "Library/Developer/Xcode/DerivedData/Projet", ".ssh"] {
            #expect(throws: Refus.self, "\(c)") { try g.verifier(l.maison.appending(path: c)) }
        }
        // DerivedData déplacé ailleurs par un lien : on n'y touche pas.
        let dd = l.biblio.appending(path: "Developer/Xcode/DerivedData")
        try FileManager.default.removeItem(at: dd)
        try FileManager.default.createSymbolicLink(at: dd, withDestinationURL: l.maison.appending(path: "Documents"))
        #expect(throws: Refus.lien) { try g.verifier(dd) }
    }

    @Test func laCarteDuDisqueTombeJuste() async throws {
        let avant = empreinte()
        let c = await CarteDisque.mesurer(l, occupe: 1_000_000_000, seuil: 50_000, gros: 1_000_000)
        #expect(empreinte() == avant)
        let maison = try #require(c.racines.first { $0.chemin == l.maison.path })
        #expect(abs(maison.taille - Disque.taille(l.maison)) < 1_000_000)
        #expect(c.racines == c.racines.sorted { $0.taille > $1.taille })
        #expect(c.systeme + c.racines.reduce(0) { $0 + $1.taille } == 1_000_000_000)
        func verifie(_ n: Noeud) { #expect(n.reste >= 0 && n.enfants.reduce(0) { $0 + $1.taille } <= n.taille); n.enfants.forEach(verifie) }
        c.racines.forEach(verifie)
        #expect(c.grosFichiers.map(\.nom) == ["Studio Corail 12.dmg", "Vacances à la mer.mov", "Anniversaire.mov"])
        #expect(!c.grosFichiers.contains { $0.chemin.hasPrefix(l.biblio.path) })
        // Une app est un seul élément, pas un dossier à ouvrir.
        let apps = try #require(c.racines.first { $0.nom == "Applications" })
        #expect(apps.enfants.allSatisfy { !$0.nom.hasSuffix(".app") || !$0.ouvrable })
    }

    @Test func unSousDossierIllisibleNeFaitPasPerdreSonParent() async throws {
        let mesurer = { [l] in await CarteDisque.mesurer(l, occupe: 0, seuil: 50_000).racines.first { $0.chemin == l.maison.path } }
        let avant = try #require(await mesurer())
        let ferme = l.biblio.appending(path: "Application Support/com.ferme/dedans")
        try FileManager.default.createDirectory(at: ferme, withIntermediateDirectories: true, attributes: [.posixPermissions: 0])
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ferme.path) }
        let apres = try #require(await mesurer())
        #expect(apres.taille == avant.taille)
        #expect(apres.enfants.map(\.nom) == avant.enfants.map(\.nom))
    }

    @Test func litLaSante() throws {
        func j(_ n: Double) -> Date { Date(timeIntervalSinceNow: -n * 86_400) }
        #expect(Sante.sauvegarde(destinations: "No destinations configured.", derniere: nil).etat == .attention)
        #expect(Sante.sauvegarde(destinations: "Name : Disque", derniere: j(2)).etat == .bien)
        #expect(Sante.sauvegarde(destinations: "Name : Disque", derniere: j(60)).etat == .probleme)
        #expect(Sante.sauvegarde(destinations: "", derniere: nil).etat == .inconnu)
        #expect(Sante.place(libre: 2, total: 100)?.etat == .probleme)
        #expect(Sante.place(libre: 50, total: 100)?.etat == .bien)
        #expect(Sante.batterie(json: "{}") == nil)
        #expect(Sante.fileVault("FileVault is Off.").etat == .attention && Sante.fileVault("").etat == .inconnu)
        #expect(Sante.pareFeu("Firewall is disabled. (State = 0)").etat == .attention && Sante.pareFeu("").etat == .inconnu)
        #expect(Sante.protections(sip: "status: disabled.", gatekeeper: "assessments enabled").etat == .probleme)
        #expect(Sante.protections(sip: "", gatekeeper: "").etat == .inconnu)
        #expect(Sante.misesAJour(["RecommendedUpdates": [["Display Name": "macOS 99"]]]).etat == .attention)
        #expect(Sante.redemarrage(depuis: j(40))?.etat == .attention)
    }

    @Test func leFinderNAssociePasAuHasard() {
        let a = URL(fileURLWithPath: "/a/Un.plist"), b = URL(fileURLWithPath: "/a/Deux")
        let ta = URL(fileURLWithPath: "/t/Un 2.plist"), tb = URL(fileURLWithPath: "/t/Deux")
        #expect(Finder.associer([a, b], [ta, tb]) == [a: ta, b: tb])
        #expect(Finder.associer([a, b], [tb, ta]).isEmpty)
        #expect(Finder.associer([a, b], [ta]).isEmpty)
    }

    @Test func unSeulAppelAuFinderPourToutLAdmin() throws {
        let f = analyse.fichiers(de: try app("Papillon Notes")).filter { $0.certitude == .sure }
        let l = self.l
        final class Compteur: @unchecked Sendable { var n = 0 }
        let c = Compteur()
        let n = Nettoyeur(l, depot: { _ in throw Refus.horsZone }, depotAdmin: { urls in
            c.n += 1
            var r: [URL: URL] = [:]
            try? FileManager.default.createDirectory(at: l.corbeille, withIntermediateDirectories: true)
            for u in urls { let d = l.corbeille.appending(path: "\(UUID().uuidString) \(u.lastPathComponent)"); try? FileManager.default.moveItem(at: u, to: d); r[u] = d }
            return r
        })
        let b = n.mettreALaCorbeille(f)
        #expect(b.echecs.isEmpty && b.deplaces.count == f.count && c.n <= 2)
        #expect(n.remettre(b.deplaces).isEmpty)
        // Mot de passe annulé : l'app reste, ses réglages aussi.
        let refus = Nettoyeur(l, depot: { _ in throw Refus.horsZone }, depotAdmin: { _ in [:] }).mettreALaCorbeille(f)
        #expect(refus.deplaces.isEmpty && refus.echecs.count == 1)
    }
}
