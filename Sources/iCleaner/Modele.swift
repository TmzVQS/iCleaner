import AppKit
import Moteur
import Observation

struct Apercu: Identifiable {
    let id = UUID()
    let titre: String
    let elements: [Element]
    let app: AppInstallee?
}

@MainActor @Observable
final class Modele {
    let options: Options
    let lieux: Lieux
    var page: Page
    var inventaire: Inventaire?
    var tailles: [String: Int64] = [:]
    var restes: [Reste] = []
    var taches: [TacheFond] = []
    var installateurs: [Installateur] = []
    var enCours = false
    var accesComplet = true

    var appChoisie: AppInstallee.ID?
    var fichiersApp: [Element]?
    var cochesRestes: Set<String> = []
    var cochesInstallateurs: Set<String> = []
    var disque: (libre: Int64, total: Int64)?

    var apercu: Apercu?
    var bilan: Bilan?
    var suppression = false
    var echecsAnnulation: [Bilan.Echec]?
    private var demarre = false

    init(_ o: Options) {
        options = o
        page = o.ecran
        if let d = o.demo {
            // Un dossier de démo déjà rempli est réutilisé, jamais effacé.
            let rempli = FileManager.default.fileExists(atPath: d.appending(path: "Systeme").path)
            lieux = rempli ? .faux(dans: d) : ((try? FauxMac.creer(dans: d)) ?? .faux(dans: d))
        } else { lieux = .reel }
    }

    var apps: [AppInstallee] { inventaire?.apps ?? [] }

    func demarrer() async {
        guard !demarre else { return }
        demarre = true
        await analyser()
        await preparerCapture()
    }

    func analyser() async {
        guard !enCours else { return }
        enCours = true
        defer { enCours = false }
        verifierAcces()
        lireDisque()
        let l = lieux
        let inv = await Task.detached { Inventaire.lire(l) }.value
        inventaire = inv
        if appChoisie == nil || !inv.apps.contains(where: { $0.id == appChoisie }) { appChoisie = nil; fichiersApp = nil }
        let connue: @Sendable (String) -> Bool = { id in
            guard !l.fictif, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return false }
            return !u.path.contains("/.Trash/")
        }
        async let r = Task.detached { Analyse(l, inv).restes(connue: connue) }.value
        async let t = Task.detached { Analyse(l, inv).taches() }.value
        async let i = Task.detached { Analyse(l, inv).installateurs() }.value
        (restes, taches, installateurs) = await (r, t, i)
        cochesRestes.formIntersection(restes.flatMap(\.elements).map(\.id))
        cochesInstallateurs.formIntersection(installateurs.map(\.id))
        await withTaskGroup(of: (String, Int64).self) { g in
            for a in inv.apps { g.addTask { (a.id, Disque.taille(a.url)) } }
            for await (id, n) in g { tailles[id] = n }
        }
        if appChoisie != nil { await chargerFichiers() }
    }

    func verifierAcces() {
        guard !lieux.fictif else { return }
        accesComplet = Disque.accesComplet(temoins: Disque.temoinsAcces(lieux))
    }

    private func lireDisque() {
        if lieux.fictif { disque = (128_000_000_000, 494_000_000_000); return }
        let v = try? lieux.maison.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        if let l = v?.volumeAvailableCapacityForImportantUsage, let t = v?.volumeTotalCapacity { disque = (l, Int64(t)) }
    }

    /// Ce qu'on peut proposer de ranger sans hésiter : apps disparues et installateurs de plus de 30 jours.
    var aRanger: Int64 {
        restes.flatMap(\.elements).filter { $0.certitude == .sure }.reduce(0) { $0 + $1.taille }
            + installateurs.filter(\.ancien).reduce(0) { $0 + $1.element.taille }
    }

    func choisirApp(_ a: AppInstallee?) {
        appChoisie = a?.id
        fichiersApp = nil
        if a != nil { Task { await chargerFichiers() } }
    }

    func chargerFichiers() async {
        guard let inv = inventaire, let app = apps.first(where: { $0.id == appChoisie }) else { fichiersApp = nil; return }
        fichiersApp = nil
        let l = lieux
        let f = await Task.detached { Analyse(l, inv).fichiers(de: app) }.value
        if appChoisie == app.id { fichiersApp = f }
    }

    func estIci(_ a: AppInstallee) -> Bool { a.url.path == Bundle.main.bundleURL.path }

    func ouverte(_ a: AppInstallee) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == a.url.path }
    }

    // MARK: Suppression

    func montrerApercu(_ titre: String, _ e: [Element], app: AppInstallee? = nil) {
        bilan = nil
        echecsAnnulation = nil
        apercu = Apercu(titre: titre, elements: e, app: app)
    }

    func supprimer(_ e: [Element]) async {
        guard !suppression else { return }
        suppression = true
        let n = nettoyeur
        bilan = await Task.detached { n.mettreALaCorbeille(e) }.value
        suppression = false
        await analyser()
    }

    func annuler() async {
        guard let b = bilan else { return }
        let n = nettoyeur
        echecsAnnulation = await Task.detached { n.annuler(b) }.value
        await analyser()
    }

    private var nettoyeur: Nettoyeur { Nettoyeur(lieux, demandeAdmin: lieux.fictif ? nil : Finder.mettreALaCorbeille) }

    // MARK: Captures (démo seulement)

    private func preparerCapture() async {
        guard lieux.fictif else { return }
        if page == .apps, options.etape != "grille", let a = apps.first(where: { $0.nom == "Papillon Notes" }) {
            appChoisie = a.id
            await chargerFichiers()
        }
        if page == .restes { cocherSurs() }
        if page == .installateurs { cochesInstallateurs = Set(installateurs.filter(\.ancien).map(\.id)) }
        if options.etape == "acces" { accesComplet = false; return }
        guard !options.etape.isEmpty, options.etape != "grille" else { return }
        let e: [Element]
        switch page {
        case .apps: e = fichiersApp ?? []; montrerApercu("Désinstaller Papillon Notes ?", e, app: apps.first { $0.id == appChoisie })
        case .restes: e = restesCoches; montrerApercu("Supprimer ces restes ?", e)
        case .installateurs: e = installateursCoches; montrerApercu("Supprimer ces fichiers ?", e)
        case .accueil: return
        case .fond: e = taches.filter { $0.etat == .orpheline }.map(\.element); montrerApercu("Supprimer ce lancement ?", e)
        }
        if options.etape == "bilan" || options.etape == "annule" { await supprimer(e.filter { $0.certitude == .sure }) }
        if options.etape == "annule" { await annuler() }
    }

    var restesCoches: [Element] { restes.flatMap(\.elements).filter { cochesRestes.contains($0.id) } }
    var installateursCoches: [Element] { installateurs.map(\.element).filter { cochesInstallateurs.contains($0.id) } }
    func cocherSurs() { cochesRestes = Set(restes.flatMap(\.elements).filter { $0.certitude == .sure }.map(\.id)) }
}

extension Installateur { var ancien: Bool { jours() >= 30 } }
