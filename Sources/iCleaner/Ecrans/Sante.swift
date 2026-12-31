import AppKit
import Moteur
import SwiftUI

struct EcranSante: View {
    @Environment(Modele.self) private var m
    var body: some View {
        let soucis = m.sante.filter { $0.etat == .probleme || $0.etat == .attention }
        let reste = m.sante.filter { $0.etat == .bien || $0.etat == .inconnu }
        PageCadre(page: .sante) {
            if m.sante.isEmpty { Attente(texte: "J'examine ton Mac…") } else {
                HStack(spacing: 18) {
                    Image(systemName: soucis.isEmpty ? "checkmark.seal.fill" : "exclamationmark.triangle.fill").font(.system(size: 46))
                        .foregroundStyle((soucis.isEmpty ? Color.green : (soucis.contains { $0.etat == .probleme } ? .red : .orange)).gradient).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(soucis.isEmpty ? "Ton Mac va bien" : pluriel(soucis.count, "point à regarder", "points à regarder")).font(.title).fontWeight(.bold)
                        Text(soucis.isEmpty ? "Rien à faire pour l'instant." : "Tout le reste va bien.").font(.title3).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(20).carte()
                if !soucis.isEmpty { TitreSection(titre: "À regarder"); ForEach(soucis) { CarteControle(c: $0) } }
                if !reste.isEmpty { TitreSection(titre: "Le reste"); ForEach(reste) { CarteControle(c: $0) } }
            }
        }
    }
}

private struct CarteControle: View {
    @Environment(Modele.self) private var m
    let c: Controle
    private var symbole: String {
        switch c.id {
        case "sauvegarde": "externaldrive.fill.badge.timemachine"
        case "place": "internaldrive.fill"
        case "maj": "arrow.down.app.fill"
        case "batterie": "battery.75percent"
        case "disque": "stethoscope"
        case "filevault": "lock.fill"
        case "parefeu": "flame.fill"
        case "redemarrage": "power"
        default: "shield.fill"
        }
    }
    private var couleur: Color {
        switch c.etat {
        case .bien: .green
        case .attention: .orange
        case .probleme: .red
        case .inconnu: .gray
        }
    }
    private var mot: String {
        switch c.etat {
        case .bien: "Bien"
        case .attention: "À regarder"
        case .probleme: "Important"
        case .inconnu: "Inconnu"
        }
    }
    var body: some View {
        HStack(spacing: 14) {
            Vignette(symbole: symbole, couleur: couleur, cote: 40)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) { Text(c.titre).font(.headline); Pastille(texte: mot, couleur: couleur) }
                Text(c.texte).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if c.id == "place", c.etat != .bien {
                Button("Faire de la place") { m.page = .place }.controlSize(.large).boutonPrincipal(.pink)
            } else if let b = c.bouton, let l = c.lien {
                if c.etat == .bien || c.etat == .inconnu { Button(b) { ouvrirReglages(l) }.controlSize(.large).boutonVerre() }
                else { Button(b) { ouvrirReglages(l) }.controlSize(.large).boutonPrincipal(.pink) }
            }
        }
        .padding(16).carte()
    }
}

struct EcranHistorique: View {
    @Environment(Modele.self) private var m
    var body: some View {
        PageCadre(page: .historique) {
            if m.corbeille > 1_000_000 {
                Encart(symbole: "trash.fill", couleur: .brown, titre: "\(octets(m.corbeille)) dans la Corbeille", texte: "La place sera libérée quand tu la videras. Attends d'être sûr que tout marche.") {
                    Button("Ouvrir la Corbeille") { NSWorkspace.shared.open(m.lieux.corbeille) }.controlSize(.large).boutonVerre()
                }
            }
            if m.passages.isEmpty { ToutVaBien(titre: "Rien pour l'instant", texte: "Tes prochains nettoyages apparaîtront ici.") }
            else { ForEach(m.passages) { CartePassage(p: $0) } }
        }
    }
}

private struct CartePassage: View {
    @Environment(Modele.self) private var m
    let p: Passage
    @State private var ouvert = false
    @State private var occupe = false
    @State private var echecs: [Bilan.Echec] = []

    var body: some View {
        let n = p.recuperables.count
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Button { withAnimation { ouvert.toggle() } } label: {
                    HStack(spacing: 12) {
                        if let a = p.nomApp { Initiale(nom: a) } else { Vignette(symbole: "trash.fill", couleur: .brown, cote: 40) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.titre).font(.headline)
                            Text("\(p.date.formatted(.dateTime.day().month(.wide).hour().minute().locale(Locale(identifier: "fr_FR")))) · \(octets(p.taille))")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.down").foregroundStyle(.secondary).rotationEffect(.degrees(ouvert ? 180 : 0))
                        Spacer()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if occupe { ProgressView().controlSize(.small) } else if n > 0 {
                    Button { occupe = true; Task { echecs = await m.remettre(p); occupe = false } } label: { Label("Remettre", systemImage: "arrow.uturn.backward") }
                        .controlSize(.large).boutonVerre().disabled(m.enCours)
                } else { Text("Plus dans la Corbeille").font(.callout).foregroundStyle(.secondary) }
            }
            .padding(14)
            if !echecs.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Pas remis en place").font(.headline)
                    ForEach(echecs) { e in Text("\(e.url.lastPathComponent) : \(e.message)").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(.orange.opacity(0.12))
            }
            if ouvert {
                ForEach(p.fichiers, id: \.origine) { f in
                    Divider()
                    HStack {
                        Text(m.lieux.cheminCourt(URL(fileURLWithPath: f.origine))).lineLimit(1).truncationMode(.middle).help(f.origine)
                        Spacer()
                        Text(octets(f.taille)).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .font(.callout).padding(.horizontal, 14).padding(.vertical, 7)
                }
            }
        }
        .carte()
    }
}
