import Foundation

/// Tous les chemins utilisés par l'app. En test et en démo, ils pointent vers un faux Mac.
public struct Lieux: Sendable {
    public let maison: URL
    public let racine: URL
    public let fictif: Bool

    public init(maison: URL, racine: URL, fictif: Bool) {
        self.maison = Disque.cheminReel(maison)
        self.racine = Disque.cheminReel(racine)
        self.fictif = fictif
    }

    public static let reel = Lieux(maison: FileManager.default.homeDirectoryForCurrentUser,
                                   racine: URL(fileURLWithPath: "/"), fictif: false)

    /// Un faux Mac rangé dans un dossier : `Systeme` joue le rôle de « / ».
    public static func faux(dans dossier: URL) -> Lieux {
        Lieux(maison: dossier.appending(path: "Maison"), racine: dossier.appending(path: "Systeme"), fictif: true)
    }

    public var biblio: URL { maison.appending(path: "Library") }
    public var biblioSysteme: URL { racine.appending(path: "Library") }
    public var partage: URL { racine.appending(path: "Users/Shared") }
    public var dossiersApps: [URL] { [racine.appending(path: "Applications"), maison.appending(path: "Applications")] }
    public var dossiersInstallateurs: [URL] { [maison.appending(path: "Downloads"), maison.appending(path: "Desktop")] }
    public var corbeille: URL { maison.appending(path: ".Trash") }

    /// Un chemin écrit dans un fichier de réglages (« /Applications/X.app ») vu depuis ce Mac.
    public func resoudre(_ chemin: String) -> URL {
        if chemin.hasPrefix("~/") { return maison.appending(path: String(chemin.dropFirst(2))) }
        return fictif ? racine.appending(path: String(chemin.drop(while: { $0 == "/" }))) : URL(fileURLWithPath: chemin)
    }

    public func cheminCourt(_ url: URL) -> String {
        let p = url.path
        if p.hasPrefix(maison.path + "/") { return "~" + p.dropFirst(maison.path.count) }
        if fictif, p.hasPrefix(racine.path + "/") { return String(p.dropFirst(racine.path.count)) }
        return p
    }
}

public enum Certitude: Int, Comparable, Sendable {
    case protege, aVerifier, sure
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

public enum Categorie: String, CaseIterable, Sendable {
    case application = "Application"
    case donnees = "Données de l'app"
    case reglages = "Réglages"
    case cache = "Cache"
    case conteneur = "Conteneur"
    case groupe = "Conteneur partagé"
    case journaux = "Journaux"
    case etat = "Fenêtres enregistrées"
    case web = "Données web"
    case arrierePlan = "Lancement en arrière-plan"
    case outil = "Outil système de l'app"
    case installateur = "Installateur"
    case recreable = "Fichiers recréables"
}

public struct Element: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let categorie: Categorie
    public let certitude: Certitude
    public let raison: String
    public var taille: Int64
    public let admin: Bool

    public init(url: URL, categorie: Categorie, certitude: Certitude, raison: String, taille: Int64, admin: Bool) {
        self.url = url; self.categorie = categorie; self.certitude = certitude
        self.raison = raison; self.taille = taille; self.admin = admin
    }
}

public struct AppInstallee: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let nom: String
    public let identifiant: String
    public let version: String
    /// Extensions et assistants livrés dans l'app.
    public let identifiantsInclus: [String]
    public let groupes: [String]
    public let apple: Bool
    /// Ce que ses données contiennent d'irremplaçable : « tes favoris et tes mots de passe », « tes conversations »…
    public let precieux: String?
    public let derniereUtilisation: Date?

    public var tousIdentifiants: [String] { [identifiant] + identifiantsInclus }
}

public struct Reste: Identifiable, Sendable {
    public let id: String
    public let nom: String
    public let elements: [Element]
    public var taille: Int64 { elements.reduce(0) { $0 + $1.taille } }
    public var certitude: Certitude { elements.map(\.certitude).max() ?? .aVerifier }
}

public struct TacheFond: Identifiable, Sendable {
    public enum Etat: Sendable { case active, inactive, orpheline }
    public var id: String { url.path }
    public let url: URL
    public let label: String
    public let nom: String
    public let editeur: String?
    public let explication: String
    public let quand: String
    public let programme: String?
    public let etat: Etat
    public let toutLeMac: Bool
    public let element: Element
}

public struct Installateur: Identifiable, Sendable {
    public var id: String { element.id }
    public let element: Element
    public let date: Date
    public func jours(depuis maintenant: Date = Date()) -> Int {
        max(0, Calendar.current.dateComponents([.day], from: date, to: maintenant).day ?? 0)
    }
}

/// Une app déjà supprimée, connue par l'historique ou encore dans la Corbeille.
public struct AppPartie: Hashable, Sendable {
    public let nom: String
    public let identifiant: String
    public init(nom: String, identifiant: String) { self.nom = nom; self.identifiant = identifiant }
}
