import Darwin
import Foundation

public struct Recreable: Identifiable, Sendable {
    public var id: String { element.id }
    public let nom: String
    public let texte: String
    public let element: Element
}

/// Un fichier ou un dossier avec sa taille. iCleaner montre la place prise, mais ne supprime rien d'ici.
public struct Noeud: Identifiable, Sendable, Hashable {
    public var id: String { chemin }
    public let chemin: String
    public let nom: String
    public let taille: Int64
    public let ouvrable: Bool
    public let enfants: [Noeud]
    public var url: URL { URL(fileURLWithPath: chemin) }

    public static func == (a: Noeud, b: Noeud) -> Bool { a.chemin == b.chemin && a.taille == b.taille }
    public func hash(into h: inout Hasher) { h.combine(chemin) }

    /// Place des éléments trop petits pour être listés.
    public var reste: Int64 { max(0, taille - enfants.reduce(0) { $0 + $1.taille }) }
}

public struct CarteDisque: Sendable {
    public let racines: [Noeud]
    /// Occupé, mais hors des dossiers parcourus : macOS, copies locales, autres comptes.
    public let systeme: Int64
    public let grosFichiers: [Noeud]

    public static let conseils: [String: String] = [
        "Library/Application Support/MobileSync/Backup": "Sauvegardes d'iPhone. Dans le Finder, branche l'appareil, puis « Gérer les sauvegardes ».",
        "Library/Developer/CoreSimulator/Devices": "Simulateurs d'iPhone. Se gèrent dans Xcode : Window, puis Devices and Simulators.",
        "Library/Developer/CoreSimulator": "Simulateurs d'iPhone. Se gèrent dans Xcode : Window, puis Devices and Simulators.",
        ".android/avd": "Émulateurs Android. Se gèrent dans Android Studio : Device Manager.",
        ".ollama/models": "Modèles d'IA. Se gèrent avec Ollama.",
        ".lmstudio/models": "Modèles d'IA. Se gèrent dans LM Studio.",
        "Parallels": "Machines virtuelles. Se gèrent dans Parallels Desktop.",
        "Library": "Données et réglages de tes apps. Ne supprime rien ici à la main.",
        "Library/Containers": "Données de tes apps. Pour gagner de la place, désinstalle une app.",
        "Library/Application Support": "Données de tes apps. Pour gagner de la place, désinstalle une app.",
        "Library/Caches": "Fichiers temporaires. Ils reviennent si tu les supprimes.",
        ".Trash": "Ta Corbeille. Vide-la dans le Finder pour récupérer cette place.",
        "Pictures": "Tes photos.", "Movies": "Tes vidéos.", "Music": "Ta musique.", "Documents": "Tes documents.",
        "Downloads": "Ce que tu as téléchargé. Souvent un bon endroit où faire le tri.",
    ]

    private static func racinesConnues(_ l: Lieux) -> [(url: URL, nom: String, conseil: String)] {
        let r = l.racine
        return [
            (l.maison, "Ton dossier personnel", "Tes fichiers et les données de tes apps."),
            (r.appending(path: "Applications"), "Applications", "Les apps installées. Passe par « Désinstaller une app »."),
            (l.biblioSysteme, "Fichiers communs des apps", "Ne supprime rien ici à la main."),
            (l.partage, "Dossier partagé", "Fichiers communs à tous les comptes de ce Mac."),
            (r.appending(path: "private/tmp"), "Fichiers temporaires", "Si c'est gros, redémarre ton Mac : macOS y fait le ménage."),
            (r.appending(path: "System/Library/AssetsV2"), "Téléchargements de macOS", "Siri, traductions, simulateurs… macOS les gère tout seul."),
            (r.appending(path: "private/var"), "Mémoire de travail de macOS", "macOS la gère tout seul. Ne supprime rien ici."),
            (r.appending(path: "opt"), "Outils Homebrew et autres", "Installés depuis le Terminal."),
            (r.appending(path: "usr/local"), "Outils en ligne de commande", "Installés depuis le Terminal."),
        ]
    }

    /// Les noms français du Finder, pour les dossiers que macOS traduit.
    public static func nom(_ n: Noeud, _ l: Lieux) -> String {
        let traduits = ["Downloads": "Téléchargements", "Movies": "Films", "Pictures": "Images", "Music": "Musique", "Desktop": "Bureau",
                        "Library": "Bibliothèque", "Public": "Public", ".Trash": "Corbeille"]
        guard (n.chemin as NSString).deletingLastPathComponent == l.maison.path else { return n.nom }
        return traduits[n.nom] ?? n.nom
    }

    public static func conseil(_ n: Noeud, _ l: Lieux) -> String? {
        if let r = racinesConnues(l).first(where: { $0.url.path == n.chemin }) { return r.conseil }
        guard n.chemin.hasPrefix(l.maison.path + "/") else { return nil }
        let c = String(n.chemin.dropFirst(l.maison.path.count + 1))
        return conseils[c] ?? (c.hasPrefix(".") && !c.contains("/") ? "Dossier caché, créé par une app ou un outil." : nil)
    }

    /// Parcourt le disque une seule fois, en parallèle, sans rien télécharger depuis le cloud.
    public static func mesurer(_ l: Lieux, occupe: Int64, seuil: Int64 = 5_000_000, gros: Int64 = 100_000_000) async -> CarteDisque {
        let chemins = racinesConnues(l)
        var racines: [Noeud] = []
        for (c, nom, _) in chemins where Disque.existe(c) && !Disque.estLien(c) {
            let enfants = await withTaskGroup(of: Noeud?.self) { g in
                // La Bibliothèque est la plus lourde : on la partage aussi en morceaux.
                for u in contenuComplet(c) where u.path != l.biblio.path { g.addTask { parcourir(u.path, seuil) } }
                if c == l.maison { g.addTask { await bibliotheque(l.biblio, seuil) } }
                var r: [Noeud] = []
                for await n in g { if let n { r.append(n) } }
                return r
            }
            if Task.isCancelled { break }
            let total = enfants.reduce(0) { $0 + $1.taille }
            if total >= seuil { racines.append(Noeud(chemin: c.path, nom: nom, taille: total, ouvrable: true, enfants: trier(enfants.filter { $0.taille >= seuil }))) }
        }
        racines = trier(racines)
        let exclus = Set(["Library", "Applications", "Parallels"].map { l.maison.appending(path: $0).path })
        var liste: [Noeud] = []
        func ramasser(_ n: Noeud) {
            if exclus.contains(n.chemin) || n.nom.hasPrefix(".") || n.nom == "node_modules" { return }
            if n.ouvrable { n.enfants.forEach(ramasser) } else if n.taille >= gros { liste.append(n) }
        }
        racines.first { $0.chemin == l.maison.path }?.enfants.forEach(ramasser)
        return CarteDisque(racines: racines, systeme: max(0, occupe - racines.reduce(0) { $0 + $1.taille }), grosFichiers: Array(trier(liste).prefix(50)))
    }

    private static func trier(_ l: [Noeud]) -> [Noeud] { l.sorted { $0.taille > $1.taille } }

    private static func contenuComplet(_ d: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(atPath: d.path)) ?? []).map { d.appending(path: $0) }
    }

    private static func bibliotheque(_ b: URL, _ seuil: Int64) async -> Noeud? {
        let e = await withTaskGroup(of: Noeud?.self) { g in
            for u in contenuComplet(b) { g.addTask { parcourir(u.path, seuil) } }
            var r: [Noeud] = []
            for await n in g { if let n { r.append(n) } }
            return r
        }
        return Noeud(chemin: b.path, nom: "Library", taille: e.reduce(0) { $0 + $1.taille }, ouvrable: true, enfants: trier(e.filter { $0.taille >= seuil }))
    }

    private static let paquets: Set<String> = [
        "app", "photoslibrary", "pvm", "utm", "bundle", "framework", "xcarchive", "logicx", "band", "fcpbundle", "imovielibrary",
        "musiclibrary", "tvlibrary", "sparsebundle", "rtfd", "pages", "numbers", "key",
    ]

    static func parcourir(_ chemin: String, _ seuil: Int64) -> Noeud? {
        // Les fichiers qui sont seulement dans le cloud ne doivent pas se télécharger parce qu'on les compte.
        let avant = getiopolicy_np(3, IOPOL_SCOPE_THREAD)
        setiopolicy_np(3, IOPOL_SCOPE_THREAD, 1)
        defer { if avant >= 0 { setiopolicy_np(3, IOPOL_SCOPE_THREAD, avant) } }

        guard let c = strdup(chemin) else { return nil }
        defer { free(c) }
        var args: [UnsafeMutablePointer<CChar>?] = [c, nil]
        guard let f = fts_open(&args, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return nil }
        defer { fts_close(f) }

        struct Etage { var taille: Int64 = 0; var enfants: [Noeud] = []; var paquet = false }
        var pile = [Etage()]
        var liens = Set<UInt64>()
        var compte = 0
        while let e = fts_read(f) {
            compte += 1
            if compte % 4096 == 0, Task.isCancelled { return nil }
            switch Int32(e.pointee.fts_info) {
            case FTS_D:
                let dansPaquet = pile[pile.count - 1].paquet
                pile.append(Etage(taille: Int64(e.pointee.fts_statp.pointee.st_blocks) * 512, paquet: dansPaquet || estPaquet(e)))
            // Un dossier illisible se termine par FTS_DNR, sans FTS_DP : il faut le fermer aussi.
            case FTS_DP, FTS_DNR:
                let x = pile.removeLast()
                pile[pile.count - 1].taille += x.taille
                if x.taille >= seuil, !pile[pile.count - 1].paquet {
                    pile[pile.count - 1].enfants.append(noeud(e, x.taille, ouvrable: !x.paquet, trier(x.enfants)))
                }
            case FTS_F, FTS_SL, FTS_SLNONE, FTS_DEFAULT:
                let s = e.pointee.fts_statp.pointee
                if s.st_nlink > 1, !liens.insert(s.st_ino).inserted { continue }
                let t = Int64(s.st_blocks) * 512
                pile[pile.count - 1].taille += t
                if t >= seuil, !pile[pile.count - 1].paquet { pile[pile.count - 1].enfants.append(noeud(e, t, ouvrable: false, [])) }
            default: break
            }
        }
        // Un élément trop petit compte dans le total de son dossier, sans être listé.
        return pile[0].enfants.first ?? (pile[0].taille > 0 ? Noeud(chemin: chemin, nom: (chemin as NSString).lastPathComponent, taille: pile[0].taille, ouvrable: false, enfants: []) : nil)
    }

    private static func noeud(_ e: UnsafeMutablePointer<FTSENT>, _ t: Int64, ouvrable: Bool, _ enfants: [Noeud]) -> Noeud {
        let p = String(cString: e.pointee.fts_path)
        return Noeud(chemin: p, nom: (p as NSString).lastPathComponent, taille: t, ouvrable: ouvrable, enfants: enfants)
    }

    private static func estPaquet(_ e: UnsafeMutablePointer<FTSENT>) -> Bool {
        guard let point = strrchr(e.pointee.fts_path, 46), strchr(point, 47) == nil else { return false }
        return paquets.contains(String(cString: point + 1).lowercased())
    }
}
