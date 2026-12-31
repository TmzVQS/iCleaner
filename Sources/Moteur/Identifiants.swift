import Foundation

/// Comparaison des noms de fichiers avec les identifiants d'apps (« com.editeur.app »).
public enum Identifiants {
    private static let domaines: Set<String> = [
        "com", "org", "net", "io", "app", "ch", "de", "fr", "me", "co", "dev", "tv", "uk", "eu", "us", "ca", "jp", "cn",
        "ru", "nl", "se", "fi", "info", "xyz", "ai", "gg", "at", "be", "it", "es", "pl", "cz", "im", "sh", "so", "to",
        "no", "dk", "au", "br", "kr", "unity",
    ]
    private static let hebergeurs: Set<String> = ["com.github", "io.github", "com.gitlab", "io.gitlab", "com.electron"]

    /// Outils partagés ou composants de macOS qui n'ont pas d'app visible : jamais présentés comme des restes.
    private static let jamaisUnReste = [
        "org.swift.", "is.workflow.", "io.sentry", "com.bugsnag", "com.crashlytics", "com.google.keystone", "com.google.gmp",
        "org.python.", "homebrew.", "org.cups.", "com.segment", "com.hackemist", "com.plausiblelabs", "com.openssh",
        "com.android.", "org.gradle.", "org.jetbrains.kotlin", "org.llvm.", "org.nodejs.", "org.git",
        "com.onevcat.kingfisher", "org.sparkle-project", "com.breakpad", "org.webkit.",
    ]

    static func estApple(_ nom: String) -> Bool {
        let n = "." + nom.lowercased() + "."
        return n.contains(".com.apple.")
    }

    private static let extensions = [".plist", ".savedstate", ".binarycookies", ".shipit", ".lockfile", ".log"]

    /// « ABCDE12345.group.com.x.y.plist » devient « com.x.y ».
    static func nettoyer(_ nom: String) -> String {
        var n = nom
        for e in extensions where n.lowercased().hasSuffix(e) { n = String(n.dropLast(e.count)) }
        let morceaux = n.split(separator: ".", omittingEmptySubsequences: false)
        if let p = morceaux.first, p.count == 10, morceaux.count > 1, p.allSatisfy({ $0.isASCII && ($0.isUppercase || $0.isNumber) }) {
            n = morceaux.dropFirst().joined(separator: ".")
        }
        for p in ["group.", "groups."] where n.lowercased().hasPrefix(p) { n = String(n.dropFirst(p.count)) }
        return n.lowercased()
    }

    /// Vrai si le nom (déjà nettoyé) désigne cet identifiant ou l'un de ses composants.
    static func correspond(_ nom: String, _ identifiant: String) -> Bool {
        let i = identifiant.lowercased()
        let n = i.split(separator: ".").count
        if n < 2 { return false }
        if nom == i { return true }
        // Un identifiant très court (« com.foo ») attraperait les autres apps de l'éditeur.
        return n >= 3 && nom.hasPrefix(i + ".")
    }

    static func ressembleAUnIdentifiant(_ nom: String) -> Bool {
        let m = nom.split(separator: ".", omittingEmptySubsequences: false)
        guard m.count >= 3, domaines.contains(String(m[0])) else { return false }
        return m.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || "-_ ".contains($0) } }
    }

    static func ignorePourLesRestes(_ nom: String) -> Bool {
        estApple(nom) || jamaisUnReste.contains { nom.hasPrefix($0) }
    }

    static func editeur(_ identifiant: String) -> String {
        let m = identifiant.lowercased().split(separator: ".")
        let deux = m.prefix(2).joined(separator: ".")
        return hebergeurs.contains(deux) ? m.prefix(3).joined(separator: ".") : deux
    }

    private static let motsVagues: Set<String> = [
        "app", "client", "agent", "launcher", "ios", "mac", "macos", "desktop", "mobile", "shared", "helper", "main", "swift",
    ]

    /// Regroupe les fichiers d'une même app : « com.radiosilenceapp.client » et « com.radiosilenceapp.agent » vont ensemble.
    static func racineApp(_ identifiant: String) -> String {
        let m = identifiant.lowercased().split(separator: ".")
        if let c = Taches.connu(identifiant.lowercased()), c.prefixe.split(separator: ".").count == 2, c.prefixe != "com.nchsoftware" { return c.prefixe }
        let e = editeur(identifiant)
        let suivant = m.count > e.split(separator: ".").count ? String(m[e.split(separator: ".").count]) : ""
        if motsVagues.contains(suivant) || (suivant.count >= 8 && suivant.allSatisfy(\.isHexDigit)) { return e }
        let deux = m.prefix(2).joined(separator: ".")
        return m.prefix(hebergeurs.contains(deux) ? 4 : 3).joined(separator: ".")
    }

    /// Une app installée porte à peu près ce nom : son identifiant a peut-être changé.
    static func rappelle(_ net: String, _ nomsInstalles: Set<String>) -> Bool {
        net.split(separator: ".").dropFirst().map { simplifier(String($0)) }.contains { c in
            c.count >= 4 && nomsInstalles.contains { n in
                n == c || (min(n.count, c.count) >= 5 && (n.hasPrefix(c) || c.hasPrefix(n)))
            }
        }
    }

    static func simplifier(_ nom: String) -> String {
        nom.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .filter { $0.isLetter || $0.isNumber }
    }
}
