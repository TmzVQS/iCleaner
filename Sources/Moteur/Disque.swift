import Foundation

public enum Disque {
    static let fm = FileManager.default

    /// Faux seulement si macOS refuse vraiment la lecture. Un témoin absent ne prouve rien : on essaie le suivant.
    public static func accesComplet(temoins: [String]) -> Bool {
        var refuse = false
        for t in temoins {
            let f = open(t, O_RDONLY)
            if f >= 0 {
                // Un dossier peut s'ouvrir sans que son contenu soit lisible.
                close(f)
                var dossier: ObjCBool = false
                fm.fileExists(atPath: t, isDirectory: &dossier)
                if !dossier.boolValue || (try? fm.contentsOfDirectory(atPath: t)) != nil { return true }
                refuse = true
            } else if errno == EPERM || errno == EACCES { refuse = true }
        }
        return !refuse
    }

    public static func temoinsAcces(_ l: Lieux) -> [String] {
        ["/Library/Application Support/com.apple.TCC/TCC.db"]
            + ["Library/Application Support/com.apple.TCC/TCC.db", "Library/Safari", "Library/Messages", "Library/Mail"]
            .map { l.maison.appending(path: $0).path }
    }

    /// Place réellement occupée sur le disque. Les liens symboliques ne sont jamais suivis.
    public static func taille(_ url: URL) -> Int64 {
        let cles: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey]
        guard let v = try? url.resourceValues(forKeys: cles) else { return 0 }
        if v.isSymbolicLink == true { return 0 }
        if v.isRegularFile == true { return Int64(v.totalFileAllocatedSize ?? 0) }
        guard let e = fm.enumerator(at: url, includingPropertiesForKeys: Array(cles), options: [], errorHandler: { _, _ in true })
        else { return 0 }
        var total: Int64 = 0
        for case let f as URL in e {
            if Task.isCancelled { return total }
            autoreleasepool {
                if let v = try? f.resourceValues(forKeys: cles), v.isRegularFile == true {
                    total += Int64(v.totalFileAllocatedSize ?? 0)
                }
            }
        }
        return total
    }

    static func contenu(_ dossier: URL) -> [URL] {
        ((try? fm.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent != ".DS_Store" && $0.lastPathComponent != ".localized" }
            .map { dossier.appending(path: $0.lastPathComponent) }
            .sorted { $0.path < $1.path }
    }

    /// Chemin sans aucun lien symbolique, même si la fin n'existe pas encore.
    static func cheminReel(_ url: URL) -> URL {
        if let p = realpath(url.path, nil) { defer { free(p) }; return URL(fileURLWithPath: String(cString: p)) }
        let parent = url.deletingLastPathComponent()
        return parent.path == url.path ? url : cheminReel(parent).appending(path: url.lastPathComponent)
    }

    static func existe(_ url: URL) -> Bool { (try? fm.attributesOfItem(atPath: url.path)) != nil }

    static func estLien(_ url: URL) -> Bool {
        (try? fm.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType == .typeSymbolicLink
    }

    static func plist(_ url: URL) -> [String: Any]? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any]
    }

    private static let nomsPersonnels: Set<String> = [
        "memcards", "worlds", "wii", "gc", "nand", "sdcard", "states", "documents", "backup", "backups",
        "projects", "projets", "recordings", "enregistrements",
    ]
    private static let extensionsPersonnelles: Set<String> = ["sav", "srm", "gci", "mcd", "mcr", "ps2", "dsv", "eep", "sra"]

    private static func nomPersonnel(_ nom: String) -> Bool {
        let n = nom.lowercased()
        return nomsPersonnels.contains(n) || n.contains("sauvegarde") || (n.contains("save") && !n.hasSuffix(".savedstate"))
    }

    enum Contenu { case banal, personnel, illisible }

    /// Cherche des sauvegardes de jeux ou des documents. Un dossier qu'on ne peut pas lire n'est jamais jugé sans risque.
    static func examiner(_ url: URL, profondeur: Int = 5) -> Contenu {
        guard !estLien(url), (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return .banal }
        var illisible = (try? fm.contentsOfDirectory(atPath: url.path)) == nil
        guard !illisible,
              let e = fm.enumerator(at: url, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [],
                                    errorHandler: { _, _ in illisible = true; return true }) else { return .illisible }
        for case let f as URL in e {
            if e.level > profondeur { e.skipDescendants(); continue }
            if extensionsPersonnelles.contains(f.pathExtension.lowercased()) { return .personnel }
            guard nomPersonnel(f.lastPathComponent), let v = try? f.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  v.isDirectory == true, v.isSymbolicLink != true else { continue }
            if contientUnFichier(f) { return .personnel }
        }
        return illisible ? .illisible : .banal
    }

    private static func contientUnFichier(_ dossier: URL) -> Bool {
        guard let e = fm.enumerator(at: dossier, includingPropertiesForKeys: [.isRegularFileKey]) else { return false }
        for case let f as URL in e where f.lastPathComponent != ".DS_Store" && f.lastPathComponent != ".localized" {
            if (try? f.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true { return true }
        }
        return false
    }
}
