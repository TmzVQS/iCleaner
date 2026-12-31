import Foundation

public struct Passage: Codable, Identifiable, Sendable {
    public struct Fichier: Codable, Sendable, Hashable {
        public let origine: String
        public let corbeille: String?
        public let taille: Int64
    }
    public let id: UUID
    public let date: Date
    public let titre: String
    public let nomApp: String?
    public let identifiantApp: String?
    public var fichiers: [Fichier]
    public var taille: Int64 { fichiers.reduce(0) { $0 + $1.taille } }

    public init(titre: String, app: AppInstallee?, bilan: Bilan, date: Date = Date()) {
        id = UUID(); self.date = date; self.titre = titre
        nomApp = app?.nom; identifiantApp = app?.identifiant
        fichiers = bilan.deplaces.map { Fichier(origine: $0.origine.path, corbeille: $0.corbeille?.path, taille: $0.taille) }
    }

    /// Ce qui est encore dans la Corbeille et peut donc revenir.
    public var recuperables: [Bilan.Deplace] {
        fichiers.compactMap { f in
            guard let c = f.corbeille, Disque.existe(URL(fileURLWithPath: c)) else { return nil }
            return Bilan.Deplace(origine: URL(fileURLWithPath: f.origine), corbeille: URL(fileURLWithPath: c), taille: f.taille)
        }
    }
}

/// Les nettoyages passés, gardés dans un petit fichier sur ce Mac.
public struct Historique: Sendable {
    let fichier: URL
    public init(_ l: Lieux) { fichier = l.biblio.appending(path: "Application Support/io.github.tmzvqs.iCleaner/historique.json") }

    public func lire() -> [Passage] {
        guard let d = try? Data(contentsOf: fichier) else { return [] }
        return (try? JSONDecoder().decode([Passage].self, from: d)) ?? []
    }

    public func ecrire(_ p: [Passage]) {
        try? FileManager.default.createDirectory(at: fichier.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(Array(p.prefix(100))).write(to: fichier, options: .atomic)
    }
}
