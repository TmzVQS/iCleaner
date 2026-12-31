import Foundation

public struct Controle: Identifiable, Sendable {
    public enum Etat: Int, Sendable { case probleme, attention, inconnu, bien }
    public let id: String
    public let titre: String
    public let etat: Etat
    public let texte: String
    public var bouton: String?
    public var lien: String?
}

/// Des contrôles en lecture seule. Chaque lecture est une fonction simple, testée à part.
public enum Sante {
    private static let reglages = "x-apple.systempreferences:"

    public static func examiner(_ l: Lieux, libre: Int64, total: Int64) async -> [Controle] {
        if l.fictif { return exemple(libre: libre, total: total) }
        async let batterie = Task.detached { Self.batterie(json: Commande.lancer("/usr/sbin/system_profiler", ["SPPowerDataType", "-json"])) }.value
        async let smart = Task.detached { Self.smart(plist: Commande.lancer("/usr/sbin/diskutil", ["info", "-plist", "/"])) }.value
        async let coffre = Task.detached { Self.fileVault(Commande.lancer("/usr/bin/fdesetup", ["status"])) }.value
        async let mur = Task.detached { Self.pareFeu(Commande.lancer("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"])) }.value
        async let macos = Task.detached {
            Self.protections(sip: Commande.lancer("/usr/bin/csrutil", ["status"]), gatekeeper: Commande.lancer("/usr/sbin/spctl", ["--status"]))
        }.value
        async let copie = Task.detached { Self.sauvegarde(destinations: Commande.lancer("/usr/bin/tmutil", ["destinationinfo"]), derniere: Self.derniereCopie()) }.value
        let maj = misesAJour(Disque.plist(URL(fileURLWithPath: "/Library/Preferences/com.apple.SoftwareUpdate.plist")))
        let r: [Controle?] = await [copie, place(libre: libre, total: total), maj, batterie, smart, coffre, mur, macos, redemarrage(depuis: demarrage())]
        return r.compactMap { $0 }.enumerated().sorted { ($0.element.etat.rawValue, $0.offset) < ($1.element.etat.rawValue, $1.offset) }.map(\.element)
    }

    static func place(libre: Int64, total: Int64) -> Controle? {
        guard total > 0 else { return nil }
        let part = Double(libre) / Double(total)
        let etat: Controle.Etat = part < 0.05 ? .probleme : (part < 0.12 ? .attention : .bien)
        let texte = switch etat {
        case .bien: "Il reste assez de place pour que ton Mac travaille bien."
        case .attention: "La place commence à manquer. Regarde ce qui en prend le plus."
        default: "Il ne reste presque plus de place. Ton Mac peut ralentir et refuser les mises à jour."
        }
        return Controle(id: "place", titre: "Place libre", etat: etat, texte: texte)
    }

    static func sauvegarde(destinations: String, derniere: Date?, maintenant: Date = Date()) -> Controle {
        func c(_ e: Controle.Etat, _ t: String) -> Controle {
            Controle(id: "sauvegarde", titre: "Sauvegarde", etat: e, texte: t, bouton: "Time Machine", lien: reglages + "com.apple.Time-Machine-Settings.extension")
        }
        if destinations.contains("No destinations") {
            return c(.attention, "Time Machine n'est pas configuré. Sans sauvegarde ailleurs, une panne ou un vol te ferait tout perdre.")
        }
        guard destinations.contains("Name") || destinations.contains("ID") else { return c(.inconnu, "Je n'ai pas pu lire l'état de Time Machine.") }
        guard let derniere else { return c(.inconnu, "Time Machine est configuré, mais je n'ai pas trouvé la date de la dernière sauvegarde.") }
        let j = max(0, Int(maintenant.timeIntervalSince(derniere) / 86_400))
        if j <= 10 { return c(.bien, j == 0 ? "Dernière sauvegarde aujourd'hui." : "Dernière sauvegarde il y a \(j) jour\(j > 1 ? "s" : "").") }
        return c(j > 30 ? .probleme : .attention, "La dernière sauvegarde date de \(j) jours. Rebranche ton disque de sauvegarde.")
    }

    private static func derniereCopie() -> Date? {
        let d = Disque.plist(URL(fileURLWithPath: "/Library/Preferences/com.apple.TimeMachine.plist"))
        return (d?["Destinations"] as? [[String: Any]] ?? []).flatMap { $0["SnapshotDates"] as? [Date] ?? [] }.max()
    }

    static func misesAJour(_ plist: [String: Any]?) -> Controle {
        let lien = reglages + "com.apple.Software-Update-Settings.extension"
        guard let plist else { return Controle(id: "maj", titre: "Mises à jour de macOS", etat: .inconnu, texte: "À vérifier dans les réglages.", bouton: "Vérifier", lien: lien) }
        let n = (plist["RecommendedUpdates"] as? [[String: Any]] ?? []).compactMap { $0["Display Name"] as? String }
        if let p = n.first { return Controle(id: "maj", titre: "Mises à jour de macOS", etat: .attention, texte: "\(p) est disponible. Les mises à jour corrigent des failles de sécurité.", bouton: "Installer…", lien: lien) }
        return Controle(id: "maj", titre: "Mises à jour de macOS", etat: .bien, texte: "Rien en attente lors de la dernière vérification de macOS.", bouton: "Vérifier", lien: lien)
    }

    static func batterie(json: String) -> Controle? {
        guard let o = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any], let l = o["SPPowerDataType"] as? [[String: Any]],
              let s = l.compactMap({ $0["sppower_battery_health_info"] as? [String: Any] }).first else { return nil }
        let brut = s["sppower_battery_health_maximum_capacity"] as? String ?? ""
        let capacite = Int(brut.filter(\.isNumber))
        let cycles = (s["sppower_battery_cycle_count"] as? Int).map { " après \($0) cycles" } ?? ""
        let bonne = ["Good", "Normal"].contains(s["sppower_battery_health"] as? String ?? "Good")
        let etat: Controle.Etat = !bonne || (capacite ?? 100) < 80 ? .attention : .bien
        let phrase = capacite.map { "Elle garde \($0) % de sa capacité d'origine\(cycles)." } ?? "macOS ne signale aucun problème."
        return Controle(id: "batterie", titre: "Batterie", etat: etat, texte: phrase + (etat == .bien ? "" : " Elle tiendra moins longtemps. Tu peux la faire remplacer."),
                        bouton: "Voir", lien: reglages + "com.apple.Battery-Settings.extension")
    }

    static func smart(plist: String) -> Controle? {
        guard let d = (try? PropertyListSerialization.propertyList(from: Data(plist.utf8), format: nil)) as? [String: Any], let s = d["SMARTStatus"] as? String else { return nil }
        switch s {
        case "Verified": return Controle(id: "disque", titre: "État du disque", etat: .bien, texte: "Le disque ne signale aucun problème.")
        case "Failing": return Controle(id: "disque", titre: "État du disque", etat: .probleme, texte: "Le disque annonce une panne. Sauvegarde tes fichiers tout de suite.")
        default: return Controle(id: "disque", titre: "État du disque", etat: .inconnu, texte: "Ce disque ne donne pas son état.")
        }
    }

    static func fileVault(_ s: String) -> Controle {
        let lien = reglages + "com.apple.settings.PrivacySecurity.extension?FileVault"
        if s.contains("FileVault is On") { return Controle(id: "filevault", titre: "Chiffrement (FileVault)", etat: .bien, texte: "Si on te vole ton Mac, tes fichiers restent illisibles.") }
        guard s.contains("FileVault is Off") else { return Controle(id: "filevault", titre: "Chiffrement (FileVault)", etat: .inconnu, texte: "Je n'ai pas pu lire son état.", bouton: "Vérifier", lien: lien) }
        return Controle(id: "filevault", titre: "Chiffrement (FileVault)", etat: .attention, texte: "Désactivé. En cas de vol, tes fichiers seraient moins bien protégés.", bouton: "Activer…", lien: lien)
    }

    static func pareFeu(_ s: String) -> Controle {
        let lien = reglages + "com.apple.Network-Settings.extension?Firewall"
        if s.contains("enabled") || s.contains("State = 1") || s.contains("State = 2") {
            return Controle(id: "parefeu", titre: "Pare-feu", etat: .bien, texte: "Activé. Il bloque les connexions non voulues vers ton Mac.")
        }
        guard s.contains("disabled") || s.contains("State = 0") else { return Controle(id: "parefeu", titre: "Pare-feu", etat: .inconnu, texte: "Je n'ai pas pu lire son état.", bouton: "Vérifier", lien: lien) }
        return Controle(id: "parefeu", titre: "Pare-feu", etat: .attention, texte: "Désactivé. Utile surtout sur les Wi-Fi publics.", bouton: "Activer…", lien: lien)
    }

    static func protections(sip: String, gatekeeper: String) -> Controle {
        let t = "Protections de macOS"
        if sip.contains("disabled") || gatekeeper.contains("disabled") {
            return Controle(id: "protections", titre: t, etat: .probleme, texte: "Une protection importante contre les logiciels malveillants est désactivée. Si ce n'est pas toi, demande de l'aide.")
        }
        guard sip.contains("enabled"), gatekeeper.contains("enabled") else { return Controle(id: "protections", titre: t, etat: .inconnu, texte: "Je n'ai pas pu tout vérifier.") }
        return Controle(id: "protections", titre: t, etat: .bien, texte: "Les protections contre les logiciels malveillants sont actives.")
    }

    static func redemarrage(depuis: Date?, maintenant: Date = Date()) -> Controle? {
        guard let depuis else { return nil }
        let j = Int(maintenant.timeIntervalSince(depuis) / 86_400)
        return j >= 21 ? Controle(id: "redemarrage", titre: "Redémarrage", etat: .attention, texte: "Ton Mac n'a pas redémarré depuis \(j) jours. S'il est lent, un redémarrage aide souvent.")
            : Controle(id: "redemarrage", titre: "Redémarrage", etat: .bien, texte: j < 1 ? "Démarré il y a moins d'un jour." : "Démarré il y a \(j) jour\(j > 1 ? "s" : "").")
    }

    private static func demarrage() -> Date? {
        var t = timeval(), n = MemoryLayout<timeval>.size
        return sysctlbyname("kern.boottime", &t, &n, nil, 0) == 0 ? Date(timeIntervalSince1970: Double(t.tv_sec)) : nil
    }

    private static func exemple(libre: Int64, total: Int64) -> [Controle] {
        [sauvegarde(destinations: "No destinations configured.", derniere: nil), place(libre: libre, total: total)!, misesAJour([:]),
         batterie(json: #"{"SPPowerDataType":[{"sppower_battery_health_info":{"sppower_battery_cycle_count":212,"sppower_battery_health":"Good","sppower_battery_health_maximum_capacity":"93 %"}}]}"#)!,
         fileVault("FileVault is On."), pareFeu("Firewall is enabled. (State = 1)"), protections(sip: "enabled", gatekeeper: "enabled"),
         redemarrage(depuis: Date(timeIntervalSinceNow: -3 * 86_400))!]
    }
}
