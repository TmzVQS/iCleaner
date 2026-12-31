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
    public typealias Depot = @Sendable (URL) throws -> URL?
    public typealias DepotAdmin = @Sendable ([URL]) -> [URL: URL]
    let lieux: Lieux
    let depot: Depot
    let depotAdmin: DepotAdmin?

    /// - Parameter depotAdmin: passe par le Finder, qui demande le mot de passe une seule fois pour tous les fichiers protégés.
    public init(_ lieux: Lieux, depot: Depot? = nil, depotAdmin: DepotAdmin? = nil) {
        self.lieux = lieux
        self.depot = depot ?? (lieux.fictif ? { try Self.fausseCorbeille($0, lieux) } : { try Self.vraieCorbeille($0) })
        self.depotAdmin = depotAdmin
    }

    public func mettreALaCorbeille(_ elements: [Element]) -> Bilan {
        var b = Bilan()
        let gardien = Gardien(lieux)
        var bons: [Element] = []
        for e in elements {
            do {
                try gardien.verifier(e.url)
                guard e.certitude != .protege else { throw Refus.personnel }
                bons.append(e)
            } catch { b.echecs.append(.init(url: e.url, message: error.localizedDescription)) }
        }
        // L'app part en premier : si elle résiste, on ne touche pas à ses réglages.
        if let app = elements.first(where: { $0.categorie == .application }) {
            guard bons.contains(app) else { b.echecs.removeAll { $0.url != app.url }; return b }
            bons.removeAll { $0 == app }
            if !direct(app, &b) {
                let avec = bons.filter(\.admin)
                parLeFinder([app] + avec, &b, gardien)
                if Disque.existe(app.url) { b.echecs.removeAll { $0.url != app.url }; return b }
                bons.removeAll(where: avec.contains)
            }
        }
        let restants = bons.filter { !direct($0, &b) }
        if !restants.isEmpty { parLeFinder(restants, &b, gardien) }
        return b
    }

    private func direct(_ e: Element, _ b: inout Bilan) -> Bool {
        if e.categorie == .arrierePlan, !e.admin, !lieux.fictif, let label = Disque.plist(e.url)?["Label"] as? String {
            _ = Commande.lancer("/bin/launchctl", ["bootout", "gui/\(getuid())/\(label)"])
        }
        do { b.deplaces.append(.init(origine: e.url, corbeille: try depot(e.url), taille: e.taille)); return true } catch { return false }
    }

    private func parLeFinder(_ l: [Element], _ b: inout Bilan, _ gardien: Gardien) {
        // Du temps a pu passer : on revérifie juste avant.
        let ok = l.filter { (try? gardien.verifier($0.url)) != nil }
        let places = ok.isEmpty ? [:] : (depotAdmin?(ok.map(\.url)) ?? [:])
        for e in l {
            if Disque.existe(e.url) { b.echecs.append(.init(url: e.url, message: "macOS a refusé, ou la demande de mot de passe a été annulée.")) }
            else { b.deplaces.append(.init(origine: e.url, corbeille: places[e.url], taille: e.taille)) }
        }
    }

    private static func vraieCorbeille(_ u: URL) throws -> URL? {
        var dest: NSURL?
        try FileManager.default.trashItem(at: u, resultingItemURL: &dest)
        return dest as URL?
    }

    private static func fausseCorbeille(_ u: URL, _ l: Lieux) throws -> URL? {
        try FileManager.default.createDirectory(at: l.corbeille, withIntermediateDirectories: true)
        var dest = l.corbeille.appending(path: u.lastPathComponent)
        if Disque.existe(dest) { dest = l.corbeille.appending(path: "\(UUID().uuidString.prefix(8)) \(u.lastPathComponent)") }
        try FileManager.default.moveItem(at: u, to: dest)
        return dest
    }

    /// Remet en place ce qui est encore à la Corbeille, sans jamais écraser un fichier.
    public func remettre(_ l: [Bilan.Deplace]) -> [Bilan.Echec] {
        let gardien = Gardien(lieux)
        return l.compactMap { d in
            guard let c = d.corbeille, Disque.existe(c) else { return .init(url: d.origine, message: "Il n'est plus dans la Corbeille, ou il faut le remettre depuis le Finder.") }
            guard Disque.cheminReel(c).path.hasPrefix(lieux.corbeille.path + "/") || c.path.contains("/.Trashes/"), gardien.destinationPermise(d.origine)
            else { return .init(url: d.origine, message: Refus.horsZone.localizedDescription) }
            guard !Disque.existe(d.origine) else { return .init(url: d.origine, message: "Un autre fichier a pris sa place. Je ne l'écrase pas.") }
            do { try FileManager.default.moveItem(at: c, to: d.origine); return nil }
            catch { return .init(url: d.origine, message: "macOS a refusé. Dans la Corbeille, fais un clic droit dessus, puis « Remettre ».") }
        }
    }
}
