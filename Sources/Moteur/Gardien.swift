import Foundation

public enum Refus: LocalizedError, Equatable {
    case horsZone, apple, personnel, illisible, lien, absent, pasUneApp
    public var errorDescription: String? {
        switch self {
        case .horsZone: "Cet emplacement n'est pas dans ceux qu'iCleaner a le droit de nettoyer."
        case .apple: "Ce fichier appartient à macOS ou à une app Apple."
        case .personnel: "Ce dossier semble contenir des sauvegardes ou des documents à toi."
        case .illisible: "macOS refuse l'accès à ce dossier : impossible de vérifier qu'il ne contient rien de personnel."
        case .lien: "Le chemin passe par un lien vers un autre dossier."
        case .absent: "Le fichier n'existe plus."
        case .pasUneApp: "Ce n'est pas une application."
        }
    }
}

/// Dernier contrôle avant la Corbeille. Tout ce qui n'est pas explicitement permis est refusé.
public struct Gardien: Sendable {
    public let lieux: Lieux
    public init(_ lieux: Lieux) { self.lieux = lieux }

    static let zonesUtilisateur: [(String, Categorie)] = [
        ("Application Support", .donnees), ("Caches", .cache), ("Preferences", .reglages), ("Preferences/ByHost", .reglages),
        ("Containers", .conteneur), ("Group Containers", .groupe), ("Application Scripts", .conteneur),
        ("Saved Application State", .etat), ("HTTPStorages", .web), ("WebKit", .web), ("Cookies", .web),
        ("Logs", .journaux), ("LaunchAgents", .arrierePlan),
    ]
    static let zonesSysteme: [(String, Categorie)] = [
        ("Application Support", .donnees), ("Caches", .cache), ("Preferences", .reglages), ("Logs", .journaux),
        ("LaunchAgents", .arrierePlan), ("LaunchDaemons", .arrierePlan), ("PrivilegedHelperTools", .outil),
    ]
    static let extensionsInstallateur: Set<String> = ["dmg", "pkg", "mpkg", "xip"]
    /// Dossiers communs : on peut proposer une app rangée dedans, jamais le dossier entier.
    static let dossiersCommuns: Set<String> = [
        "byhost", "google", "microsoft", "mozilla", "adobe", "bravesoftware", "nch software", "crashreporter", "apple",
        "relocated items", "sc info", "adi", "addressbook", "clouddocs", "icloud", "mobilesync", "fileprovider", "knowledge", "dock", "music", "facetime",
    ]

    /// Caches d'outils de développement : ces chemins exacts, et rien d'autre, se recréent tout seuls.
    static let recreables: [(chemin: String, nom: String, texte: String)] = [
        ("Library/Developer/Xcode/DerivedData", "Constructions Xcode", "Xcode les refait à la prochaine compilation."),
        ("Library/Developer/Xcode/iOS DeviceSupport", "Fichiers d'appareils Xcode", "Recréés quand tu branches un iPhone ou un iPad."),
        ("Library/Developer/CoreSimulator/Caches", "Cache des simulateurs", "Recréé par le simulateur."),
        (".gradle/caches", "Cache Gradle (Android)", "Téléchargé à nouveau à la prochaine construction."),
        (".npm/_cacache", "Cache npm", "Téléchargé à nouveau si besoin."),
        (".cargo/registry/cache", "Cache Rust", "Téléchargé à nouveau si besoin."),
        ("Library/Caches/Homebrew", "Cache Homebrew", "D'anciens téléchargements d'outils."),
        ("Library/Caches/pip", "Cache Python", "Téléchargé à nouveau si besoin."),
        ("Library/Caches/CocoaPods", "Cache CocoaPods", "Téléchargé à nouveau si besoin."),
        ("Library/Caches/Yarn", "Cache Yarn", "Téléchargé à nouveau si besoin."),
        ("Library/Caches/go-build", "Cache Go", "Refait à la prochaine compilation."),
        ("Library/Caches/ms-playwright", "Navigateurs de test Playwright", "À réinstaller avec « playwright install » si tu t'en sers."),
        ("Library/Caches/org.swift.swiftpm", "Cache Swift", "Téléchargé à nouveau si besoin."),
    ]

    /// Un fichier ne peut être remis en place que là où iCleaner aurait eu le droit de le prendre.
    func destinationPermise(_ url: URL) -> Bool {
        guard !url.pathComponents.contains(".."), !url.pathComponents.contains(where: Identifiants.estApple) else { return false }
        let u = URL(fileURLWithPath: url.path), parent = u.deletingLastPathComponent()
        guard Disque.cheminReel(parent).path == parent.path else { return false }
        return estRecreable(u) || zonePermise(u, parent)
            || lieux.dossiersApps.contains { u.path.hasPrefix($0.path + "/") && u.pathExtension == "app" }
            || (lieux.dossiersInstallateurs.contains { $0.path == parent.path } && Self.extensionsInstallateur.contains(u.pathExtension.lowercased()))
    }

    private func estRecreable(_ u: URL) -> Bool { Self.recreables.contains { lieux.maison.appending(path: $0.chemin).path == u.path } }

    public func verifier(_ url: URL) throws {
        guard !url.pathComponents.contains("..") else { throw Refus.horsZone }
        let u = URL(fileURLWithPath: url.path)
        guard Disque.existe(u) else { throw Refus.absent }
        let parent = u.deletingLastPathComponent()
        guard Disque.cheminReel(parent).path == parent.path else { throw Refus.lien }
        guard !u.pathComponents.contains(where: Identifiants.estApple) else { throw Refus.apple }

        if estRecreable(u) {
            guard !Disque.estLien(u) else { throw Refus.lien }
            return
        }
        // 1. Une app
        for d in lieux.dossiersApps where u.path.hasPrefix(d.path + "/") {
            guard u.pathExtension == "app" else { throw Refus.pasUneApp }
            guard let info = Disque.plist(u.appending(path: "Contents/Info.plist")) else { throw Refus.pasUneApp }
            let id = info["CFBundleIdentifier"] as? String ?? ""
            guard !id.isEmpty else { throw Refus.pasUneApp }
            guard !Identifiants.estApple(id) else { throw Refus.apple }
            return
        }
        // 2. Un installateur, directement dans Téléchargements ou sur le Bureau
        if lieux.dossiersInstallateurs.contains(where: { $0.path == parent.path }) {
            guard Self.extensionsInstallateur.contains(u.pathExtension.lowercased()) else { throw Refus.horsZone }
            return
        }
        // 3. Un fichier d'app dans une Bibliothèque
        guard zonePermise(u, parent) else { throw Refus.horsZone }
        // Dans le dossier partagé, un simple fichier est peut-être un document : seulement les dossiers.
        if parent.path == lieux.partage.path, (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory != true { throw Refus.personnel }
        guard !Self.dossiersCommuns.contains(u.lastPathComponent.lowercased()) else { throw Refus.horsZone }
        switch Disque.examiner(u) {
        case .banal: break
        case .personnel: throw Refus.personnel
        case .illisible: throw Refus.illisible
        }
    }

    private func zonePermise(_ u: URL, _ parent: URL) -> Bool {
        if parent.path == lieux.partage.path { return !u.lastPathComponent.hasPrefix(".") && !u.lastPathComponent.lowercased().hasPrefix("previously relocated") }
        for (base, zones) in [(lieux.biblio, Self.zonesUtilisateur), (lieux.biblioSysteme, Self.zonesSysteme)] {
            for (z, c) in zones {
                let zone = base.appending(path: z).path
                if parent.path == zone { return true }
                // Un niveau de plus pour « Application Support/Éditeur/App ».
                if c == .donnees || c == .cache, parent.deletingLastPathComponent().path == zone { return true }
            }
        }
        return false
    }
}
