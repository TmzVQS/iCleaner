import AppKit
import Moteur
import SwiftUI

/// Où part la place : exploration du disque, en lecture seule, et caches qui se recréent.
struct EcranPlace: View {
    @Environment(Modele.self) private var m
    @State private var vue = Vue.dossiers
    @State private var recreablesOuverts = false
    enum Vue: String, CaseIterable { case dossiers = "Dossiers", fichiers = "Plus gros fichiers" }

    var body: some View {
        let c = m.recreablesCoches
        PageCadre(page: .place) {
            if !m.recreables.isEmpty { recreables }
            if let carte = m.carte {
                Picker("Affichage", selection: $vue) { ForEach(Vue.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).labelsHidden().controlSize(.large).fixedSize()
                if vue == .dossiers { explorateur(carte) } else { fichiers(carte) }
                Label("Ici, iCleaner montre mais ne supprime rien : ce sont peut-être tes fichiers personnels. La loupe les ouvre dans le Finder, et tu décides.", systemImage: "hand.raised.fill")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                Attente(texte: "Je mesure tout ton disque. Ça prend moins d'une minute…")
            }
        }
        .task(id: m.carte == nil && !m.enCours) { if m.carte == nil, !m.enCours { await m.mesurer() } }
        .barreEnBas {
            BarreChoix(nombre: c.count, taille: c.reduce(0) { $0 + $1.taille }, couleur: Page.place.couleur) { withAnimation { m.cochesRecreables = [] } }
                continuer: { m.montrerApercu("Supprimer ces fichiers ?", c) }
        }
        .animation(.smooth, value: c.isEmpty)
    }

    @ViewBuilder private var recreables: some View {
        let total = m.recreables.reduce(Int64(0)) { $0 + $1.element.taille }
        Repli(titre: "\(octets(total)) de fichiers qui se recréent tout seuls", texte: "Laissés par des outils de développement. Ferme ces outils avant de les supprimer.", ouvert: $recreablesOuverts) {
            ForEach(m.recreables) { r in
                HStack(spacing: 12) {
                    Coche(nom: r.nom, couleur: Page.place.couleur, active: Binding(get: { m.cochesRecreables.contains(r.id) }, set: { v in
                        withAnimation { if v { m.cochesRecreables.insert(r.id) } else { m.cochesRecreables.remove(r.id) } }
                    }))
                    VStack(alignment: .leading, spacing: 2) { Text(r.nom).font(.headline); Text(r.texte).font(.callout).foregroundStyle(.secondary) }
                    Spacer()
                    Text(octets(r.element.taille)).font(.title3).fontWeight(.medium).monospacedDigit()
                }
                .padding(14).carte()
            }
        }
    }

    // MARK: Dossiers

    @ViewBuilder private func explorateur(_ c: CarteDisque) -> some View {
        let ici = m.chemin.last
        let liste = ici?.enfants ?? c.racines
        let total = max(1, ici?.taille ?? (c.racines.reduce(0) { $0 + $1.taille } + c.systeme))
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                etape("Mon Mac", actif: ici == nil) { m.chemin = [] }
                ForEach(Array(m.chemin.enumerated()), id: \.element.id) { i, n in
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                    etape(nom(n), actif: i == m.chemin.count - 1) { m.chemin = Array(m.chemin.prefix(i + 1)) }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.never)
        if let ici, let t = CarteDisque.conseil(ici, m.lieux) { Label(t, systemImage: "lightbulb.fill").foregroundStyle(.secondary) }
        LazyVStack(spacing: 8) {
            ForEach(liste) { n in
                LigneNoeud(n: n, nom: nom(n), conseil: CarteDisque.conseil(n, m.lieux), part: Double(n.taille) / Double(total)) {
                    withAnimation(.smooth(duration: 0.25)) { m.chemin.append(n) }
                }
            }
            if ici == nil, c.systeme > 0 {
                LigneFixe(symbole: "gearshape.fill", nom: "macOS et le reste", texte: m.accesComplet ? "Le système, sa mémoire de travail et les autres comptes." : "Le système, et des dossiers que je ne peux pas lire sans l'accès complet au disque.", taille: c.systeme, part: Double(c.systeme) / Double(total))
            }
            if let r = ici?.reste, r > 1_000_000 {
                LigneFixe(symbole: "ellipsis", nom: "Tous les petits éléments", texte: "Trop petits pour être listés un par un.", taille: r, part: Double(r) / Double(total))
            }
        }
    }

    private func etape(_ t: String, actif: Bool, _ action: @escaping () -> Void) -> some View {
        Group {
            if actif { Text(t).fontWeight(.semibold).padding(.horizontal, 4) }
            else { Button(t) { withAnimation(.smooth(duration: 0.25)) { action() } }.boutonVerre() }
        }
        .lineLimit(1)
    }

    private func nom(_ n: Noeud) -> String { CarteDisque.nom(n, m.lieux) }

    // MARK: Fichiers

    @ViewBuilder private func fichiers(_ c: CarteDisque) -> some View {
        if c.grosFichiers.isEmpty { ToutVaBien(titre: "Pas de gros fichier", texte: "Aucun fichier de plus de 100 Mo dans tes dossiers.") } else {
            let max = Double(c.grosFichiers.first?.taille ?? 1)
            LazyVStack(spacing: 8) {
                ForEach(c.grosFichiers) { n in
                    LigneNoeud(n: n, nom: n.nom, conseil: m.lieux.cheminCourt(n.url.deletingLastPathComponent()), part: Double(n.taille) / max) {}
                }
            }
        }
    }
}

private struct LigneNoeud: View {
    let n: Noeud
    let nom: String
    let conseil: String?
    let part: Double
    let ouvrir: () -> Void
    @State private var survol = false

    var body: some View {
        HStack(spacing: 10) {
            Button { if n.ouvrable { ouvrir() } else { montrer(n.url) } } label: {
                HStack(spacing: 12) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: n.chemin)).resizable().frame(width: 34, height: 34).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(nom).font(.headline).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(octets(n.taille)).font(.title3).fontWeight(.medium).monospacedDigit()
                        }
                        Barre(part: part)
                        if let conseil { Text(conseil).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
                    }
                    Image(systemName: "chevron.right").fontWeight(.semibold).foregroundStyle(.secondary).opacity(n.ouvrable ? 1 : 0).accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint(n.ouvrable ? "Ouvre ce dossier" : "Montre dans le Finder")
            Button("Montrer \(nom) dans le Finder", systemImage: "magnifyingglass") { montrer(n.url) }
                .labelStyle(.iconOnly).buttonStyle(.borderless).font(.title3).help("Montrer dans le Finder")
        }
        .padding(12).carte(rayon: 16)
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Page.place.couleur.opacity(survol ? 0.6 : 0), lineWidth: 2) }
        .onHover { survol = $0 }
    }
}

private struct LigneFixe: View {
    let symbole: String, nom: String, texte: String
    let taille: Int64
    let part: Double
    var body: some View {
        HStack(spacing: 12) {
            Vignette(symbole: symbole, couleur: .gray, cote: 34)
            VStack(alignment: .leading, spacing: 5) {
                HStack { Text(nom).font(.headline); Spacer(); Text(octets(taille)).font(.title3).fontWeight(.medium).monospacedDigit() }
                Barre(part: part, couleur: .gray)
                Text(texte).font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(12).padding(.trailing, 46).carte(rayon: 16).accessibilityElement(children: .combine)
    }
}

private struct Barre: View {
    let part: Double
    var couleur = Page.place.couleur
    var body: some View {
        GeometryReader { g in
            Capsule().fill(.primary.opacity(0.08)).overlay(alignment: .leading) {
                Capsule().fill(couleur.gradient).frame(width: max(4, g.size.width * min(1, max(0, part))))
            }
        }
        .frame(height: 6).accessibilityHidden(true)
    }
}
