import Foundation
import Security

public struct Inventaire: Sendable {
    /// Apps affichées dans la liste.
    public let apps: [AppInstallee]
    /// Apps trouvées ailleurs sur le Mac : elles servent seulement à ne pas prendre leurs fichiers pour des restes.
    public let ailleurs: [AppInstallee]
    public var toutes: [AppInstallee] { apps + ailleurs }

    public static func lire(_ lieux: Lieux) -> Inventaire {
        var vues = Set<String>()
        var apps: [AppInstallee] = []
        for d in lieux.dossiersApps {
            for u in trouverApps(d, profondeur: 3) where vues.insert(u.path).inserted {
                if let a = lireApp(u) { apps.append(a) }
            }
        }
        var ailleurs: [AppInstallee] = []
        if !lieux.fictif {
            for u in spotlight() where !u.path.contains("/.Trash/") && !u.path.hasPrefix("/System/") && vues.insert(u.path).inserted {
                if let a = lireApp(u, complet: false) { ailleurs.append(a) }
            }
        }
        apps.sort { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
        return Inventaire(apps: apps, ailleurs: ailleurs)
    }

    /// Les apps encore dans la Corbeille : leurs restes peuvent être reconnus à leur nom.
    public static func dansLaCorbeille(_ lieux: Lieux) -> [AppPartie] {
        Disque.contenu(lieux.corbeille).filter { $0.pathExtension == "app" }.compactMap { u in
            guard let id = Disque.plist(u.appending(path: "Contents/Info.plist"))?["CFBundleIdentifier"] as? String, !Identifiants.estApple(id) else { return nil }
            return AppPartie(nom: u.deletingPathExtension().lastPathComponent, identifiant: id)
        }
    }

    static func trouverApps(_ dossier: URL, profondeur: Int) -> [URL] {
        guard profondeur > 0 else { return [] }
        return Disque.contenu(dossier).flatMap { u -> [URL] in
            if Disque.estLien(u) { return [] }
            if u.pathExtension == "app" { return [u] }
            return u.hasDirectoryPath || (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
                ? trouverApps(u, profondeur: profondeur - 1) : []
        }
    }

    static func spotlight() -> [URL] {
        let sortie = Commande.lancer("/usr/bin/mdfind", ["kMDItemContentType == 'com.apple.application-bundle'"])
        return sortie.split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
    }

    static func lireApp(_ url: URL, complet: Bool = true) -> AppInstallee? {
        guard let info = Disque.plist(url.appending(path: "Contents/Info.plist")) else { return nil }
        let id = info["CFBundleIdentifier"] as? String ?? ""
        let nom = url.deletingPathExtension().lastPathComponent
        var inclus: [String] = []
        let schemas = (info["CFBundleURLTypes"] as? [[String: Any]] ?? []).flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        let types = (info["CFBundleDocumentTypes"] as? [[String: Any]] ?? []).flatMap {
            ($0["LSItemContentTypes"] as? [String] ?? []) + ($0["CFBundleTypeExtensions"] as? [String] ?? [])
        }.map { $0.lowercased() }
        // Un lecteur vidéo ouvre aussi des liens : un navigateur ouvre les liens et les pages HTML.
        let web = schemas.contains { $0.lowercased() == "https" } && types.contains { ["public.html", "html", "htm"].contains($0) }
        for sous in ["Contents/PlugIns", "Contents/Extensions", "Contents/XPCServices", "Contents/Library/LoginItems",
                     "Contents/Library/SystemExtensions", "Contents/Helpers", "Contents/Frameworks"] {
            for u in Disque.contenu(url.appending(path: sous)) where ["app", "appex", "xpc", "systemextension"].contains(u.pathExtension) {
                if let i = Disque.plist(u.appending(path: "Contents/Info.plist"))?["CFBundleIdentifier"] as? String, i != id { inclus.append(i) }
            }
        }
        for sous in ["Contents/Library/LaunchAgents", "Contents/Library/LaunchDaemons", "Contents/Library/LaunchServices"] {
            for u in Disque.contenu(url.appending(path: sous)) { inclus.append(Identifiants.nettoyer(u.lastPathComponent)) }
        }
        let usage = complet ? (NSMetadataItem(url: url)?.value(forAttribute: "kMDItemLastUsedDate") as? Date) : nil
        return AppInstallee(url: url, nom: nom, identifiant: id,
                            version: info["CFBundleShortVersionString"] as? String ?? info["CFBundleVersion"] as? String ?? "",
                            identifiantsInclus: Array(Set(inclus)).sorted(), groupes: Signature.groupes(url),
                            apple: Identifiants.estApple(id),
                            precieux: web ? Identifiants.favoris : Identifiants.precieux(id), derniereUtilisation: usage)
    }

    /// À qui appartient ce nom ? L'identifiant le plus précis gagne.
    func proprietaires(_ nomNettoye: String) -> [AppInstallee] {
        var longueur = 0
        var res: [AppInstallee] = []
        for a in toutes {
            guard let l = a.tousIdentifiants.filter({ Identifiants.correspond(nomNettoye, $0) }).map(\.count).max() else { continue }
            if l > longueur { longueur = l; res = [a] } else if l == longueur { res.append(a) }
        }
        return res
    }
}

enum Signature {
    private static func infos(_ url: URL) -> [String: Any]? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        var d: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &d) == errSecSuccess else { return nil }
        return d as? [String: Any]
    }

    static func groupes(_ url: URL) -> [String] {
        let e = infos(url)?[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        return e?["com.apple.security.application-groups"] as? [String] ?? []
    }

    /// Nom du développeur inscrit dans la signature, par exemple « Juuso Salonen ».
    static func editeur(_ url: URL) -> String? {
        guard let certs = infos(url)?[kSecCodeInfoCertificates as String] as? [SecCertificate], let c = certs.first else { return nil }
        var nom: CFString?
        SecCertificateCopyCommonName(c, &nom)
        guard var s = nom as String? else { return nil }
        if s == "Software Signing" || s.hasPrefix("Apple Mac OS") { return s.hasPrefix("Apple") ? "App Store" : "Apple" }
        if let r = s.range(of: ": ") { s = String(s[r.upperBound...]) }
        if let r = s.range(of: " (", options: .backwards) { s = String(s[..<r.lowerBound]) }
        return s
    }
}

/// Le Finder demande lui-même le mot de passe pour les fichiers protégés, puis les met à la Corbeille.
public enum Finder {
    /// Le Finder rend les places dans l'ordre, et renomme en cas de doublon (« nom 2 »). Au moindre doute, on n'associe rien.
    static func associer(_ urls: [URL], _ places: [URL]) -> [URL: URL] {
        guard places.count == urls.count, zip(urls, places).allSatisfy({ u, p in
            p.lastPathComponent.hasPrefix(u.deletingPathExtension().lastPathComponent)
        }) else { return [:] }
        return Dictionary(zip(urls, places)) { a, _ in a }
    }

    /// Un seul appel pour tous les fichiers, donc un seul mot de passe. Rend leur nouvelle place dans la Corbeille.
    @Sendable public static func mettreALaCorbeille(_ urls: [URL]) -> [URL: URL] {
        // Le chemin est passé en argument, jamais collé dans le script.
        let script = """
        on run argv
            set lesFichiers to {}
            repeat with p in argv
                set end of lesFichiers to (POSIX file (contents of p)) as alias
            end repeat
            with timeout of 600 seconds
                tell application "Finder" to set r to delete lesFichiers
            end timeout
            if class of r is not list then set r to {r}
            set sortie to ""
            repeat with x in r
                set sortie to sortie & (POSIX path of ((contents of x) as alias)) & linefeed
            end repeat
            return sortie
        end run
        """
        let places = Commande.lancer("/usr/bin/osascript", ["-e", script] + urls.map(\.path)).split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
        // Sans correspondance certaine, on ne propose pas de remettre en place.
        return associer(urls, places)
    }
}

enum Commande {
    static func lancer(_ outil: String, _ args: [String]) -> String {
        let p = Process()
        let t = Pipe()
        p.executableURL = URL(fileURLWithPath: outil)
        p.arguments = args
        p.standardOutput = t
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return "" }
        let d = t.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: d, as: UTF8.self)
    }
}
