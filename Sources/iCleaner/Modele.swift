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
    var sante: [Controle] = []
    var recreables: [Recreable] = []
    var cochesRecreables: Set<String> = []
    var passages: [Passage] = []
    var corbeille: Int64 = 0
    var carte: CarteDisque?
    var mesure = false
    var chemin: [Noeud] = []

    var apercu: Apercu?
    var bilan: Bilan?
    var suppression = false
    var echecsAnnulation: [Bilan.Echec]?
    private var demarre = false
    private var numeroCarte = 0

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

    /// Le bouton Actualiser refait aussi les mesures longues.
    func actualiser() async {
        tailles = [:]
        let refaire = carte != nil
        carte = nil
        chemin = []
        await analyser()
        if refaire || page == .place { await mesurer() }
    }

    func mesurer() async {
        guard !mesure, carte == nil else { return }
        mesure = true
        let l = lieux, d = disque, n = numeroCarte
        let (seuil, gros): (Int64, Int64) = l.fictif ? (1_000_000, 50_000_000) : (5_000_000, 100_000_000)
        let c = await Task.detached { await CarteDisque.mesurer(l, occupe: l.fictif ? 3_000_000_000 : (d?.total ?? 0) - (d?.libre ?? 0), seuil: seuil, gros: gros) }.value
        mesure = false
        // Un nettoyage a eu lieu pendant la mesure : elle n'est plus juste, on la refait.
        if n == numeroCarte { carte = c } else { await mesurer() }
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
        passages = Historique(l).lire()
        let anciennes = passages.compactMap { p in p.nomApp.flatMap { n in p.identifiantApp.map { AppPartie(nom: n, identifiant: $0) } } }
        let d = disque
        async let r = Task.detached { Analyse(l, inv).restes(parties: Array(Set(anciennes + Inventaire.dansLaCorbeille(l))), connue: connue) }.value
        async let k = Task.detached { Analyse(l, inv).recreables() }.value
        async let s = Task.detached { await Sante.examiner(l, libre: d?.libre ?? 0, total: d?.total ?? 0) }.value
        async let c = Task.detached { Disque.taille(l.corbeille) }.value
        async let t = Task.detached { Analyse(l, inv).taches() }.value
        async let i = Task.detached { Analyse(l, inv).installateurs() }.value
        (restes, taches, installateurs, recreables, sante, corbeille) = await (r, t, i, k, s, c)
        cochesRecreables.formIntersection(recreables.map(\.id))
        cochesRestes.formIntersection(restes.flatMap(\.elements).map(\.id))
        cochesInstallateurs.formIntersection(installateurs.map(\.id))
        await withTaskGroup(of: (String, Int64).self) { g in
            for a in inv.apps where tailles[a.id] == nil { g.addTask { (a.id, Disque.taille(a.url)) } }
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
        if let b = bilan, !b.deplaces.isEmpty {
            // L'app n'est notée comme partie que si elle l'est vraiment.
            let app = apercu?.app.flatMap { a in b.deplaces.contains { $0.origine == a.url } ? a : nil }
            passages.insert(Passage(titre: app.map { "\($0.nom) désinstallée" } ?? pluriel(b.deplaces.count, "élément supprimé", "éléments supprimés"), app: app, bilan: b), at: 0)
            Historique(lieux).ecrire(passages)
        }
        oublierLaCarte()
        await analyser()
    }

    func annuler() async {
        guard let b = bilan else { return }
        let n = nettoyeur
        let echecs = await Task.detached { n.remettre(b.deplaces) }.value
        echecsAnnulation = echecs
        if let p = passages.first { retirer(p, sauf: echecs) }
        oublierLaCarte()
        await analyser()
    }

    /// Remet en place un ancien nettoyage. Rend ce qui n'a pas pu revenir.
    func remettre(_ p: Passage) async -> [Bilan.Echec] {
        let n = nettoyeur, l = p.recuperables
        let echecs = await Task.detached { n.remettre(l) }.value
        retirer(p, sauf: echecs, parmi: Set(l.map(\.origine.path)))
        oublierLaCarte()
        await analyser()
        return echecs
    }

    private func retirer(_ p: Passage, sauf echecs: [Bilan.Echec], parmi: Set<String>? = nil) {
        guard let i = passages.firstIndex(where: { $0.id == p.id }) else { return }
        let rates = Set(echecs.map(\.url.path))
        passages[i].fichiers.removeAll { !rates.contains($0.origine) && (parmi?.contains($0.origine) ?? true) }
        if passages[i].fichiers.isEmpty { passages.remove(at: i) }
        Historique(lieux).ecrire(passages)
    }

    private func oublierLaCarte() { carte = nil; chemin = []; numeroCarte += 1 }

    private var nettoyeur: Nettoyeur { Nettoyeur(lieux, depotAdmin: lieux.fictif ? nil : Finder.mettreALaCorbeille) }

    // MARK: Captures (démo seulement)

    private func preparerCapture() async {
        guard lieux.fictif else { return }
        if page == .apps, options.etape != "grille", let a = apps.first(where: { $0.nom == (options.etape == "navigateur" ? "Boussole" : "Papillon Notes") }) {
            appChoisie = a.id
            await chargerFichiers()
        }
        if page == .restes { cocherSurs() }
        if page == .place { await mesurer(); if options.etape == "dossier", let r = carte?.racines.first { chemin = [r] } }
        if page == .historique, let a = apps.first(where: { $0.nom == "Papillon Notes" }), let inv = inventaire {
            montrerApercu("", [], app: a)
            await supprimer(Analyse(lieux, inv).fichiers(de: a).filter { $0.certitude == .sure })
            apercu = nil
        }
        if page == .installateurs { cochesInstallateurs = Set(installateurs.filter(\.ancien).map(\.id)) }
        if options.etape == "acces" { accesComplet = false; return }
        guard !options.etape.isEmpty, options.etape != "grille", options.etape != "dossier" else { return }
        let e: [Element]
        switch page {
        case .apps: e = fichiersApp ?? []; let a = apps.first { $0.id == appChoisie }; montrerApercu("Désinstaller \(a?.nom ?? "") ?", e, app: a)
        case .restes: e = restesCoches; montrerApercu("Supprimer ces restes ?", e)
        case .installateurs: e = installateursCoches; montrerApercu("Supprimer ces fichiers ?", e)
        case .accueil, .sante, .historique: return
        case .place: e = recreables.map(\.element); montrerApercu("Supprimer ces fichiers ?", e)
        case .fond: e = taches.filter { $0.etat == .orpheline }.map(\.element); montrerApercu("Supprimer ce lancement ?", e)
        }
        if options.etape == "bilan" || options.etape == "annule" { await supprimer(e.filter { $0.certitude == .sure }) }
        if options.etape == "annule" { await annuler() }
    }

    var restesCoches: [Element] { restes.flatMap(\.elements).filter { cochesRestes.contains($0.id) } }
    var recreablesCoches: [Element] { recreables.map(\.element).filter { cochesRecreables.contains($0.id) } }
    var installateursCoches: [Element] { installateurs.map(\.element).filter { cochesInstallateurs.contains($0.id) } }
    func cocherSurs() { cochesRestes = Set(restes.flatMap(\.elements).filter { $0.certitude == .sure }.map(\.id)) }
}

extension Installateur { var ancien: Bool { jours() >= 30 } }
