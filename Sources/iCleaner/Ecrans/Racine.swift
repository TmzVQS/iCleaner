import Moteur
import SwiftUI

struct Racine: View {
    @Environment(Modele.self) private var m

    var body: some View {
        @Bindable var m = m
        NavigationSplitView {
            List(selection: Binding(get: { m.page }, set: { if let p = $0 { m.page = p } })) {
                ligne(.accueil)
                Section("Faire de la place") { ligne(.apps); ligne(.restes); ligne(.installateurs); ligne(.place) }
                Section("Prendre soin de ton Mac") { ligne(.sante); ligne(.fond) }
                Section("Revenir en arrière") { ligne(.historique) }
            }
            .navigationSplitViewColumnWidth(min: 230, ideal: 245, max: 290)
            .safeAreaInset(edge: .bottom) {
                Label(m.lieux.fictif ? "Démo : faux fichiers" : "Rien ne part sans ton accord", systemImage: "checkmark.shield.fill")
                    .font(.callout).foregroundStyle(.secondary).padding(14).frame(maxWidth: .infinity, alignment: .leading)
            }
        } detail: {
            Group {
                switch m.page {
                case .accueil: EcranAccueil()
                case .apps: EcranApps()
                case .restes: EcranRestes()
                case .fond: EcranFond()
                case .installateurs: EcranInstallateurs()
                case .place: EcranPlace()
                case .sante: EcranSante()
                case .historique: EcranHistorique()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(m.page.titre).sansTitreDeBarre()
            .barreTransparente()
            .toolbar {
                if #available(macOS 26, *) { ToolbarSpacer(.flexible) }
                ToolbarItem(placement: .primaryAction) {
                    Button { Task { await m.actualiser() } } label: {
                        if m.enCours || m.mesure { ProgressView().controlSize(.small) } else { Label("Actualiser", systemImage: "arrow.clockwise") }
                    }
                    .disabled(m.enCours || m.mesure).help("Actualiser (⌘R)")
                }
            }
        }
        .sheet(item: $m.apercu) { FeuilleApercu(apercu: $0) }
        .background { ReglageFenetre(options: m.options) }
    }

    private func ligne(_ p: Page) -> some View {
        Label { Text(p.titre) } icon: { Vignette(symbole: p.symbole, couleur: p.couleur) }.padding(.vertical, 3).tag(p)
    }
}

/// Apparence et taille imposées pour les captures de la démo.
private struct ReglageFenetre: NSViewRepresentable {
    let options: Options
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            if let s = options.sombre { NSApp.appearance = NSAppearance(named: s ? .darkAqua : .aqua) }
            if let t = options.taille { v.window?.setContentSize(t) }
        }
        return v
    }
    func updateNSView(_ v: NSView, context: Context) {}
}

struct EcranAccueil: View {
    @Environment(Modele.self) private var m

    var body: some View {
        PageCadre(page: .accueil, titreVisible: false) {
            HStack(spacing: 22) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 104, height: 104).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    if m.enCours && m.restes.isEmpty {
                        Text("Je regarde ton Mac…").font(.largeTitle).fontWeight(.bold)
                        Text("Ça prend quelques secondes. Rien n'est modifié.").font(.title3).foregroundStyle(.secondary)
                    } else if m.aRanger > 1_000_000 {
                        Text("Tu peux libérer \(octets(m.aRanger))").font(.largeTitle).fontWeight(.bold)
                        Text("Choisis une rubrique pour voir quoi. Tu décides de tout.").font(.title3).foregroundStyle(.secondary)
                    } else {
                        Text("Ton Mac est bien rangé").font(.largeTitle).fontWeight(.bold)
                        Text("Tu peux quand même retirer les apps dont tu ne te sers plus.").font(.title3).foregroundStyle(.secondary)
                    }
                    if let d = m.disque { JaugeDisque(libre: d.libre, total: d.total).padding(.top, 8) }
                }
            }
            .padding(.vertical, 12)

            Group {
                Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                    GridRow {
                        CarteRubrique(page: .apps, titre: "Désinstaller une app", chiffre: pluriel(m.apps.count, "app", "apps"),
                                      texte: "Retire une app et tout ce qui va avec.")
                        CarteRubrique(page: .restes, titre: "Anciennes apps", chiffre: resteTexte,
                                      texte: "Ce qu'ont laissé les apps déjà supprimées.")
                    }
                    GridRow {
                        CarteRubrique(page: .installateurs, titre: "Fichiers d'installation",
                                      chiffre: installateurTexte,
                                      texte: "Inutiles une fois l'app installée.")
                        CarteRubrique(page: .place, titre: "Ce qui prend de la place", chiffre: m.disque.map { octets($0.total - $0.libre) } ?? "…",
                                      texte: "Explore ton disque, du plus gros au plus petit.")
                    }
                    GridRow {
                        CarteRubrique(page: .sante, titre: "Santé du Mac", chiffre: santeTexte, texte: "Sauvegarde, batterie, disque et protections.")
                        CarteRubrique(page: .fond, titre: "Lancements automatiques", chiffre: fondTexte,
                                      texte: "Ce qui s'ouvre tout seul, expliqué simplement.")
                    }
                }
            }

            .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 0) {
                etape("1", "Tu choisis", "Coche ce dont tu ne veux plus.")
                etape("2", "Tu vérifies", "Une liste te montre tout avant.")
                etape("3", "Corbeille", "Tu peux tout remettre tant qu'elle n'est pas vidée.")
            }
            .padding(18).carte()
        }
    }

    private var resteTexte: String {
        let t = m.restes.flatMap(\.elements).filter { $0.certitude == .sure }.reduce(0) { $0 + $1.taille }
        return m.restes.isEmpty ? "Rien à ranger" : (t > 0 ? octets(t) : "À vérifier")
    }
    private var installateurTexte: String {
        let t = m.installateurs.filter(\.ancien).reduce(0) { $0 + $1.element.taille }
        return t > 0 ? octets(t) : (m.installateurs.isEmpty ? "Rien à ranger" : pluriel(m.installateurs.count, "récent", "récents"))
    }
    private var santeTexte: String {
        let n = m.sante.filter { $0.etat == .probleme || $0.etat == .attention }.count
        return n > 0 ? "\(n) à regarder" : "Tout va bien"
    }
    private var fondTexte: String {
        let n = m.taches.filter { $0.etat == .orpheline }.count
        return n > 0 ? pluriel(n, "inutile", "inutiles") : (m.taches.isEmpty ? "Aucun" : "Tout va bien")
    }

    private func etape(_ n: String, _ titre: String, _ texte: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(n).font(.system(.headline, design: .rounded)).foregroundStyle(.white).frame(width: 26, height: 26).background(.teal.gradient, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(titre).font(.headline)
                Text(texte).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

private struct CarteRubrique: View {
    @Environment(Modele.self) private var m
    let page: Page
    let titre: String
    let chiffre: String
    let texte: String
    @State private var survol = false

    var body: some View {
        Button { m.page = page } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Vignette(symbole: page.symbole, couleur: page.couleur, cote: 42)
                    Spacer()
                    Image(systemName: "chevron.right").fontWeight(.semibold).foregroundStyle(.secondary).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(m.enCours && m.restes.isEmpty ? "…" : chiffre).font(.system(.title, design: .rounded)).fontWeight(.bold).monospacedDigit()
                    Text(titre).font(.headline)
                    Text(texte).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            .padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).contentShape(.rect(cornerRadius: 24))
        }
        .buttonStyle(.plain).carteColoree(page.couleur, survol: survol).onHover { v in withAnimation(.smooth(duration: 0.2)) { survol = v } }
    }
}

private struct JaugeDisque: View {
    let libre: Int64, total: Int64
    var body: some View {
        let part = total > 0 ? Double(total - libre) / Double(total) : 0
        VStack(alignment: .leading, spacing: 5) {
            GeometryReader { g in
                Capsule().fill(.primary.opacity(0.1)).overlay(alignment: .leading) {
                    Capsule().fill((part > 0.9 ? Color.red : .teal).gradient).frame(width: max(10, g.size.width * part))
                }
            }
            .frame(height: 10)
            Text("Il reste \(octets(libre)) sur \(octets(total))").font(.callout).foregroundStyle(.secondary).monospacedDigit()
        }
        .frame(maxWidth: 420).accessibilityElement(children: .combine)
    }
}
