import Moteur
import SwiftUI

struct EcranApps: View {
    @Environment(Modele.self) private var m
    @State private var recherche = ""
    @State private var tri = Tri.taille
    enum Tri: String, CaseIterable { case taille = "Les plus grosses", nom = "Par nom", usage = "Les moins utilisées" }

    private var visibles: [AppInstallee] {
        let l = m.apps.filter { recherche.isEmpty || $0.nom.localizedStandardContains(recherche) }
        switch tri {
        case .nom: return l
        case .taille: return l.sorted { (m.tailles[$0.id] ?? 0) > (m.tailles[$1.id] ?? 0) }
        case .usage: return l.sorted { ($0.derniereUtilisation ?? .distantPast) < ($1.derniereUtilisation ?? .distantPast) }
        }
    }

    var body: some View {
        if let a = m.apps.first(where: { $0.id == m.appChoisie }) { DetailApp(a: a) } else {
            PageCadre(page: .apps) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                        TextField("Chercher une app", text: $recherche).textFieldStyle(.plain)
                        if !recherche.isEmpty {
                            Button("Effacer", systemImage: "xmark.circle.fill") { recherche = "" }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                        }
                    }
                    .font(.title3).padding(.horizontal, 14).padding(.vertical, 9).verre(rayon: 20).frame(maxWidth: 340)
                    Spacer()
                    Picker("Trier", selection: $tri) { ForEach(Tri.allCases, id: \.self) { Text($0.rawValue) } }
                        .labelsHidden().fixedSize().controlSize(.large)
                }
                if m.inventaire == nil { Attente(texte: "Je cherche tes apps…") }
                else if visibles.isEmpty { ContentUnavailableView.search(text: recherche).padding(.vertical, 50) }
                else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14)], spacing: 14) {
                        ForEach(visibles) { CarteApp(a: $0) }
                    }
                }
            }
        }
    }
}

private struct CarteApp: View {
    @Environment(Modele.self) private var m
    let a: AppInstallee
    @State private var survol = false
    var body: some View {
        Button { m.choisirApp(a) } label: {
            VStack(spacing: 8) {
                IconeApp(a: a, cote: 64)
                Text(a.nom).font(.headline).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 4) {
                    if a.apple { Image(systemName: "lock.fill").font(.caption).accessibilityLabel("App Apple, protégée") }
                    Text(m.tailles[a.id].map(octets) ?? "…").monospacedDigit()
                }
                .font(.callout).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10).padding(.vertical, 16).frame(maxWidth: .infinity).carte()
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.blue.opacity(survol ? 0.7 : 0), lineWidth: 2) }
            .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.plain).onHover { survol = $0 }.help(a.nom)
    }
}

private struct DetailApp: View {
    @Environment(Modele.self) private var m
    let a: AppInstallee
    @State private var details = false

    var body: some View {
        PageCadre(page: .apps, titreVisible: false) {
            Button { m.choisirApp(nil) } label: { Label("Toutes les apps", systemImage: "chevron.left") }.controlSize(.large).boutonVerre()
            HStack(spacing: 20) {
                IconeApp(a: a, cote: 104)
                VStack(alignment: .leading, spacing: 5) {
                    Text(a.nom).font(.largeTitle).fontWeight(.bold).lineLimit(2).accessibilityAddTraits(.isHeader)
                    Text(usage).font(.title3).foregroundStyle(.secondary)
                }
                Spacer()
                if let f = m.fichiersApp, !f.isEmpty, !m.estIci(a) {
                    Button { m.montrerApercu("Désinstaller \(a.nom) ?", f, app: a) } label: {
                        Label("Désinstaller…", systemImage: "trash.fill").padding(.horizontal, 8).padding(.vertical, 3)
                    }
                    .controlSize(.large).boutonPrincipal(.red)
                }
            }
            if a.apple {
                Encart(symbole: "lock.fill", couleur: .blue, titre: "Cette app est protégée", texte: "Elle vient d'Apple. iCleaner n'y touche pas, pour ne rien casser.") { EmptyView() }
            } else if m.estIci(a) {
                Encart(symbole: "heart.fill", couleur: .pink, titre: "C'est moi !", texte: "Pour retirer iCleaner, glisse-le à la Corbeille depuis le dossier Applications.") { EmptyView() }
            } else if let f = m.fichiersApp {
                Repartition(fichiers: f)
                if f.contains(where: { $0.certitude == .protege }) {
                    Encart(symbole: "lock.shield.fill", couleur: .blue, titre: "Certains fichiers seront gardés",
                           texte: "Ils contiennent peut-être des sauvegardes ou des documents à toi, ou macOS empêche de les vérifier.") { EmptyView() }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Button { withAnimation { details.toggle() } } label: {
                        HStack {
                            Text(details ? "Cacher les détails" : "Voir les détails (\(pluriel(f.count, "élément", "éléments")))")
                            Spacer()
                            Image(systemName: "chevron.down").rotationEffect(.degrees(details ? 180 : 0))
                        }
                        .fontWeight(.medium).padding(16).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if details { ForEach(f) { e in Divider(); LigneFichier(e: e).padding(.horizontal, 16) } }
                }
                .carte()
            } else { Attente(texte: "Je cherche ses fichiers…") }
        }
    }

    private var usage: String {
        guard let d = a.derniereUtilisation else { return "Dernière ouverture inconnue" }
        return "Ouverte pour la dernière fois le \(d.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR"))))"
    }
}

/// La place prise, en une barre colorée et des mots simples.
private struct Repartition: View {
    let fichiers: [Element]

    /// Place réservée aux parts trop petites pour être visibles.
    private func petits(_ parts: [(Famille, Int64)], _ total: Int64, _ largeur: Double) -> Double {
        parts.reduce(0) { $0 + max(0, 5 - largeur * Double($1.1) / Double(total)) }
    }

    var body: some View {
        let parts = Famille.allCases.map { f in (f, fichiers.filter { Famille($0.categorie) == f }.reduce(Int64(0)) { $0 + $1.taille }) }.filter { $0.1 > 0 }
        let total = max(1, parts.reduce(Int64(0)) { $0 + $1.1 })
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(octets(total)).font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                Text("sur ton Mac").font(.title3).foregroundStyle(.secondary)
            }
            GeometryReader { g in
                HStack(spacing: 3) {
                    ForEach(parts, id: \.0) { f, t in
                        Rectangle().fill(f.couleur.gradient).frame(width: max(5, (g.size.width - Double(parts.count - 1) * 3 - petits(parts, total, g.size.width)) * Double(t) / Double(total)))
                    }
                }
                .clipShape(.capsule)
            }
            .frame(height: 16).accessibilityHidden(true)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 185), alignment: .leading)], alignment: .leading, spacing: 10) {
                ForEach(parts, id: \.0) { f, t in
                    HStack(spacing: 9) {
                        Vignette(symbole: f.symbole, couleur: f.couleur, cote: 28)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(f.titre).fontWeight(.medium)
                            Text(octets(t)).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(20).carte()
    }
}
