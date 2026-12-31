import AppKit
import Moteur
import SwiftUI

@main
struct ICleanerApp: App {
    @State private var modele = Modele(Options.lire())
    @AppStorage(SelfUpdate.automaticKey) private var majAuto = true

    var body: some Scene {
        Window("iCleaner", id: "principale") {
            Racine().environment(modele)
                .frame(minWidth: 820, minHeight: 560)
                .task {
                    if !modele.lieux.fictif { SelfUpdate.start(repo: "TmzVQS/iCleaner") }
                    await modele.demarrer()
                }
        }
        .defaultSize(width: 1080, height: 740)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Actualiser") { Task { await modele.actualiser() } }.keyboardShortcut("r")
            }
            CommandGroup(after: .appInfo) {
                Button(SelfUpdate.menuTitle) { SelfUpdate.checkNow() }.disabled(modele.lieux.fictif)
                Toggle(SelfUpdate.automaticTitle, isOn: $majAuto)
            }
        }
    }
}

/// `--demo <dossier>` ouvre l'app sur un faux Mac. `--ecran` et `--etape` servent aux captures.
struct Options {
    var demo: URL?
    var ecran: Page = .accueil
    var sombre: Bool?
    var taille: CGSize?
    var etape = ""

    static func lire() -> Options {
        var o = Options()
        let a = CommandLine.arguments
        if a.contains("--verifier-acces") {
            for t in Disque.temoinsAcces(.reel) { print(Disque.accesComplet(temoins: [t]) ? "ok ou absent" : "refusé", t) }
            print("accès complet :", Disque.accesComplet(temoins: Disque.temoinsAcces(.reel)))
            exit(0)
        }
        // Pour comparer avec « du » : seulement les totaux.
        if a.contains("--mesurer") {
            let fin = DispatchSemaphore(value: 0)
            Task.detached {
                let v = try? Lieux.reel.maison.resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeTotalCapacityKey])
                let c = await CarteDisque.mesurer(.reel, occupe: Int64((v?.volumeTotalCapacity ?? 0) - (v?.volumeAvailableCapacity ?? 0)))
                for r in c.racines { print(octets(r.taille), r.nom) }
                print(octets(c.systeme), "macOS et le reste")
                fin.signal()
            }
            fin.wait()
            exit(0)
        }
        func valeur(_ n: String) -> String? { a.firstIndex(of: n).flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil } }
        if let d = valeur("--demo") { o.demo = URL(fileURLWithPath: d) }
        if let e = valeur("--ecran").flatMap(Page.init) { o.ecran = e }
        if o.demo != nil {
            o.etape = valeur("--etape") ?? ""
            o.sombre = valeur("--apparence").map { $0 == "sombre" }
            if let t = valeur("--taille")?.split(separator: "x").compactMap({ Double($0) }), t.count == 2 { o.taille = CGSize(width: t[0], height: t[1]) }
        }
        return o
    }
}

enum Page: String, CaseIterable, Identifiable {
    case accueil, apps, restes, installateurs, place, sante, fond, historique
    var id: Self { self }
    var titre: String {
        switch self {
        case .accueil: "Accueil"
        case .apps: "Désinstaller une app"
        case .restes: "Anciennes apps"
        case .fond: "Lancements automatiques"
        case .installateurs: "Fichiers d'installation"
        case .place: "Ce qui prend de la place"
        case .sante: "Santé du Mac"
        case .historique: "Historique"
        }
    }
    var phrase: String {
        switch self {
        case .accueil: ""
        case .apps: "Choisis une app pour voir la place qu'elle prend et la retirer proprement."
        case .restes: "Des apps que tu as déjà supprimées ont laissé des fichiers derrière elles."
        case .fond: "Certains programmes s'ouvrent tout seuls. Voici à quoi ils servent."
        case .place: "Ouvre les dossiers du plus gros au plus petit pour comprendre où part la place."
        case .sante: "Les points importants, et quoi faire si quelque chose ne va pas."
        case .historique: "Ce que tu as mis à la Corbeille avec iCleaner. Tant qu'elle n'est pas vidée, tu peux tout remettre."
        case .installateurs: "Une fois l'app installée, ces fichiers ne servent plus."
        }
    }
    var symbole: String {
        switch self {
        case .accueil: "house.fill"
        case .apps: "square.grid.2x2.fill"
        case .restes: "shippingbox.fill"
        case .fond: "bolt.fill"
        case .installateurs: "arrow.down.circle.fill"
        case .place: "chart.pie.fill"
        case .sante: "heart.fill"
        case .historique: "clock.arrow.circlepath"
        }
    }
    var couleur: Color {
        switch self {
        case .accueil: .teal
        case .apps: .blue
        case .restes: .orange
        case .fond: .indigo
        case .installateurs: .green
        case .place: Color(red: 0.05, green: 0.60, blue: 0.80)
        case .sante: .pink
        case .historique: .brown
        }
    }
}

func octets(_ n: Int64) -> String {
    n == 0 ? "vide" : n.formatted(.byteCount(style: .file).locale(Locale(identifier: "fr_FR")))
}

func pluriel(_ n: Int, _ un: String, _ plusieurs: String) -> String { "\(n) \(n > 1 ? plusieurs : un)" }
