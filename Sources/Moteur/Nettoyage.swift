import Foundation

public struct Bilan: Sendable {
    public struct Deplace: Sendable, Identifiable {
        public var id: String { origine.path }
        public let origine: URL
        public let corbeille: URL?
        public let taille: Int64
    }
    public struct Echec: Sendable, Identifiable {
        public var id: String { url.path }
        public let url: URL
        public let message: String
    }
    public var deplaces: [Deplace] = []
    public var echecs: [Echec] = []
    public var taille: Int64 { deplaces.reduce(0) { $0 + $1.taille } }
    public var annulable: Bool { deplaces.contains { $0.corbeille != nil } }
}

/// La seule façon de retirer un fichier dans iCleaner : le mettre à la Corbeille.
public struct Nettoyeur: Sendable {
    public typealias DemandeAdmin = @Sendable (URL) throws -> Void
    let lieux: Lieux
    let demandeAdmin: DemandeAdmin?

    /// - Parameter demandeAdmin: passe par le Finder, qui demande le mot de passe, pour les fichiers protégés.
    public init(_ lieux: Lieux, demandeAdmin: DemandeAdmin? = nil) { self.lieux = lieux; self.demandeAdmin = demandeAdmin }

    public func mettreALaCorbeille(_ elements: [Element]) -> Bilan {
        var b = Bilan()
        let gardien = Gardien(lieux)
        // L'app part en premier : si elle résiste, on ne touche pas à ses réglages.
        for e in elements.sorted(by: { ($0.categorie == .application ? 0 : 1) < ($1.categorie == .application ? 0 : 1) }) {
            do {
                try gardien.verifier(e.url)
                guard e.certitude != .protege else { throw Refus.personnel }
                let dest = try deplacer(e)
                b.deplaces.append(.init(origine: e.url, corbeille: dest, taille: e.taille))
            } catch {
                b.echecs.append(.init(url: e.url, message: error.localizedDescription))
                if e.categorie == .application { break }
            }
        }
        return b
    }

    private func deplacer(_ e: Element) throws -> URL? {
        if lieux.fictif {
            try FileManager.default.createDirectory(at: lieux.corbeille, withIntermediateDirectories: true)
            var dest = lieux.corbeille.appending(path: e.url.lastPathComponent)
            if Disque.existe(dest) { dest = lieux.corbeille.appending(path: "\(UUID().uuidString.prefix(8)) \(e.url.lastPathComponent)") }
            try FileManager.default.moveItem(at: e.url, to: dest)
            return dest
        }
        if e.categorie == .arrierePlan, !e.admin, let label = Disque.plist(e.url)?["Label"] as? String {
            _ = Commande.lancer("/bin/launchctl", ["bootout", "gui/\(getuid())/\(label)"])
        }
        do {
            var dest: NSURL?
            try FileManager.default.trashItem(at: e.url, resultingItemURL: &dest)
            return dest as URL?
        } catch {
            guard let demandeAdmin else { throw error }
            try demandeAdmin(e.url)
            guard !Disque.existe(e.url) else { throw error }
            return nil
        }
    }

    /// Remet en place ce qui vient d'être mis à la Corbeille, sans jamais écraser un fichier.
    public func annuler(_ b: Bilan) -> [Bilan.Echec] {
        b.deplaces.compactMap { d in
            guard let c = d.corbeille else { return .init(url: d.origine, message: "À remettre depuis la Corbeille, dans le Finder.") }
            do { try FileManager.default.moveItem(at: c, to: d.origine); return nil }
            catch { return .init(url: d.origine, message: error.localizedDescription) }
        }
    }
}
