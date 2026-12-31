import Moteur
import SwiftUI

/// La vérification avant la Corbeille, puis le résultat.
struct FeuilleApercu: View {
    @Environment(Modele.self) private var m
    @Environment(\.dismiss) private var fermer
    let apercu: Apercu
    @State private var coches: Set<String>
    @State private var ouverts: Set<String> = []
    @State private var appOuverte = false
    @State private var detailsBilan = false

    init(apercu: Apercu) {
        self.apercu = apercu
        // Une désinstallation ne coche que le sûr. Ailleurs, la personne a déjà choisi.
        _coches = State(initialValue: Set(apercu.elements.filter { apercu.app == nil ? $0.certitude != .protege : $0.certitude == .sure }.map(\.id)))
    }

    private struct Paquet: Identifiable {
        let id: String, titre: String, texte: String, symbole: String, couleur: Color, elements: [Element]
        var taille: Int64 { elements.reduce(0) { $0 + $1.taille } }
        var protege: Bool { elements.allSatisfy { $0.certitude == .protege } }
    }

    private var paquets: [Paquet] {
        let e = apercu.elements
        var r: [Paquet] = []
        if apercu.app != nil {
            for f in Famille.allCases {
                let x = e.filter { Famille($0.categorie) == f && $0.certitude == .sure }
                if !x.isEmpty { r.append(Paquet(id: f.titre, titre: f.titre, texte: pluriel(x.count, "élément", "éléments"), symbole: f.symbole, couleur: f.couleur, elements: x)) }
            }
            let v = e.filter { $0.certitude == .aVerifier }
            if !v.isEmpty { r.append(Paquet(id: "v", titre: "À vérifier", texte: "Sans doute liés à l'app. Dans le doute, laisse-les décochés.", symbole: "questionmark", couleur: .orange, elements: v)) }
            let p = e.filter { $0.certitude == .protege }
            if !p.isEmpty { r.append(Paquet(id: "p", titre: "Gardés", texte: "Peut-être des sauvegardes ou des documents à toi.", symbole: "lock.fill", couleur: .blue, elements: p)) }
        } else if e.first?.categorie == .recreable {
            r = e.map { x in Paquet(id: x.id, titre: m.recreables.first { $0.id == x.id }?.nom ?? x.url.lastPathComponent, texte: x.raison, symbole: "arrow.triangle.2.circlepath", couleur: Page.place.couleur, elements: [x]) }
        } else if e.first?.categorie == .installateur {
            r = e.map { Paquet(id: $0.id, titre: $0.url.lastPathComponent, texte: "Fichier d'installation", symbole: "arrow.down.circle.fill", couleur: .green, elements: [$0]) }
        } else {
            for reste in m.restes {
                let x = reste.elements.filter { a in e.contains { $0.id == a.id } }
                if !x.isEmpty { r.append(Paquet(id: reste.id, titre: reste.nom, texte: pluriel(x.count, "élément", "éléments"), symbole: "shippingbox.fill", couleur: .orange, elements: x)) }
            }
            let vus = Set(r.flatMap(\.elements).map(\.id))
            r += e.filter { !vus.contains($0.id) }.map { Paquet(id: $0.id, titre: $0.url.deletingPathExtension().lastPathComponent, texte: $0.raison, symbole: "bolt.fill", couleur: .indigo, elements: [$0]) }
        }
        return r
    }

    private var choisis: [Element] { apercu.elements.filter { coches.contains($0.id) } }

    var body: some View {
        Group { if let b = m.bilan { bilan(b) } else { choix } }
            .frame(width: 620, height: 600)
            .interactiveDismissDisabled(m.suppression)
            .task {
                guard let a = apercu.app else { return }
                while !Task.isCancelled {
                    appOuverte = !m.ouverte(a).isEmpty
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }

    // MARK: Vérifier

    private var choix: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 16) {
                    if let a = apercu.app { IconeApp(a: a, cote: 64) } else { Vignette(symbole: "trash.fill", couleur: .red, cote: 54) }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(apercu.titre).font(.title).fontWeight(.bold).accessibilityAddTraits(.isHeader)
                        Text("Voici ce qui ira à la Corbeille. Décoche ce que tu veux garder.").foregroundStyle(.secondary)
                    }
                }
                .padding(.bottom, 6)
                if appOuverte, let a = apercu.app {
                    Encart(symbole: "exclamationmark.triangle.fill", couleur: .orange, titre: "\(a.nom) est ouverte", texte: "Ferme-la d'abord, en pensant à enregistrer ton travail.") {
                        Button("Fermer l'app") { m.ouverte(a).forEach { $0.terminate() } }.controlSize(.large).boutonPrincipal(.orange)
                    }
                }
                if let p = apercu.app?.precieux {
                    Encart(symbole: "key.fill", couleur: .orange, titre: "Attention, cette app garde \(p)", texte: "Les données concernées ne sont pas cochées. Elles restent sur ton Mac, sauf si tu les coches.") { EmptyView() }
                }
                ForEach(paquets) { carte($0) }
            }
            .padding(24)
        }
        .barreEnBas {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(octets(choisis.reduce(0) { $0 + $1.taille })).font(.title3).fontWeight(.semibold).monospacedDigit()
                    Text(note).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                if m.suppression { ProgressView().controlSize(.small) }
                Button("Annuler") { fermer() }.controlSize(.large).boutonVerre().keyboardShortcut(.cancelAction)
                Button { Task { await m.supprimer(choisis) } } label: { Label("Mettre à la Corbeille", systemImage: "trash.fill").padding(.horizontal, 4) }
                    .controlSize(.large).boutonPrincipal(.red).disabled(choisis.isEmpty || appOuverte)
            }
            .disabled(m.suppression)
            .padding(.leading, 20).padding(.trailing, 12).padding(.vertical, 11).verre(rayon: 28).padding(.horizontal, 18).padding(.bottom, 16)
        }
    }

    private var note: String {
        if let a = apercu.app, !coches.contains(a.id) { return "L'app sera gardée" }
        if choisis.contains(where: \.admin) { return "Mot de passe demandé" }
        return pluriel(choisis.count, "élément", "éléments")
    }

    private func carte(_ p: Paquet) -> some View {
        let ouvert = ouverts.contains(p.id)
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                if p.protege { Image(systemName: "lock.fill").foregroundStyle(.blue).frame(width: 30).accessibilityLabel("Protégé") } else {
                    Coche(nom: p.titre, couleur: .red, active: Binding(
                        get: { p.elements.allSatisfy { coches.contains($0.id) } },
                        set: { v in p.elements.filter { $0.certitude != .protege }.forEach { if v { coches.insert($0.id) } else { coches.remove($0.id) } } }))
                }
                Button { withAnimation { if ouvert { ouverts.remove(p.id) } else { ouverts.insert(p.id) } } } label: {
                    HStack(spacing: 12) {
                        Vignette(symbole: p.symbole, couleur: p.couleur, cote: 32)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.titre).font(.headline).lineLimit(1).truncationMode(.middle)
                            Text(p.texte).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Text(octets(p.taille)).monospacedDigit().foregroundStyle(.secondary)
                        Image(systemName: "chevron.down").foregroundStyle(.secondary).rotationEffect(.degrees(ouvert ? 180 : 0))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain).help("Voir les fichiers exacts")
            }
            .padding(12)
            if ouvert {
                ForEach(p.elements) { e in
                    Divider()
                    LigneFichier(e: e, coche: Binding(get: { coches.contains(e.id) }, set: { if $0 { coches.insert(e.id) } else { coches.remove(e.id) } }), couleur: .red)
                        .padding(.horizontal, 12)
                }
            }
        }
        .carte()
    }

    // MARK: Résultat

    private func bilan(_ b: Bilan) -> some View {
        let annule = m.echecsAnnulation != nil
        let echecs = m.echecsAnnulation ?? b.echecs
        let rate = b.deplaces.isEmpty
        return ScrollView {
            VStack(spacing: 14) {
                Image(systemName: annule ? "arrow.uturn.backward.circle.fill" : (rate ? "exclamationmark.circle.fill" : "checkmark.circle.fill"))
                    .font(.system(size: 84)).foregroundStyle((annule ? Color.blue : (rate ? .orange : .green)).gradient)
                    .symbolEffect(.bounce, value: annule).padding(.top, 34).accessibilityHidden(true)
                Text(annule ? (echecs.isEmpty ? "Tout est revenu à sa place" : "Presque tout est revenu") : (rate ? "Rien n'a bougé" : "C'est fait !"))
                    .font(.largeTitle).fontWeight(.bold)
                if !annule, !rate {
                    Text("\(octets(b.taille)) dans la Corbeille. Vide-la quand tu es sûr de toi, pour récupérer la place.")
                        .font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
                }
                if !echecs.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(annule ? "À remettre à la main" : "Ce qui n'a pas pu partir").font(.headline)
                        ForEach(echecs) { e in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(e.url.lastPathComponent).fontWeight(.medium).lineLimit(1).truncationMode(.middle).help(e.url.path)
                                Text(e.message).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(.orange.opacity(0.12), in: .rect(cornerRadius: 18))
                }
                if !rate {
                    VStack(spacing: 0) {
                        Button { withAnimation { detailsBilan.toggle() } } label: {
                            HStack {
                                Text(pluriel(b.deplaces.count, "élément concerné", "éléments concernés")).fontWeight(.medium)
                                Spacer()
                                Image(systemName: "chevron.down").foregroundStyle(.secondary).rotationEffect(.degrees(detailsBilan ? 180 : 0))
                            }
                            .padding(14).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        if detailsBilan {
                            ForEach(b.deplaces) { d in
                                Divider()
                                HStack {
                                    Text(m.lieux.cheminCourt(d.origine)).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    Text(octets(d.taille)).monospacedDigit().foregroundStyle(.secondary)
                                }
                                .font(.callout).padding(.horizontal, 14).padding(.vertical, 8)
                            }
                        }
                    }
                    .carte()
                }
            }
            .padding(24)
        }
        .background { FondColore(couleur: annule ? .blue : (rate ? .orange : .green)) }
        .barreEnBas {
            HStack(spacing: 12) {
                if b.annulable, !annule {
                    Button { Task { await m.annuler() } } label: { Label("Tout remettre", systemImage: "arrow.uturn.backward") }
                        .controlSize(.large).boutonVerre().disabled(m.enCours)
                }
                Spacer()
                if !annule, !rate { Button("Ouvrir la Corbeille") { NSWorkspace.shared.open(m.lieux.corbeille) }.controlSize(.large).boutonVerre() }
                Button { fermer() } label: { Text("Terminé").padding(.horizontal, 10) }.controlSize(.large).boutonPrincipal(.blue).keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 24).padding(.vertical, 18)
        }
    }
}
