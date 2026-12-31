import Moteur
import SwiftUI

// MARK: Anciennes apps

struct EcranRestes: View {
    @Environment(Modele.self) private var m
    @State private var petitsVisibles = false
    @State private var verifierVisibles = false
    private static let petit: Int64 = 1_000_000

    var body: some View {
        let surs = m.restes.filter { $0.certitude == .sure }
        let gros = surs.filter { $0.taille >= Self.petit }, petits = surs.filter { $0.taille < Self.petit }
        let verifier = m.restes.filter { $0.certitude == .aVerifier }, proteges = m.restes.filter { $0.certitude == .protege }
        let c = m.restesCoches
        PageCadre(page: .restes) {
            if m.restes.isEmpty {
                if m.enCours { Attente(texte: "Je cherche les restes…") }
                else { ToutVaBien(titre: "Rien à ranger ici", texte: "Je n'ai reconnu aucun reste d'ancienne app.") }
            } else {
                if !surs.isEmpty {
                    HStack(alignment: .bottom) {
                        TitreSection(titre: "Ces apps ne sont plus sur ton Mac", texte: "Si tu comptes en réinstaller une, garde ses fichiers : ils contiennent ses réglages.")
                        Spacer()
                        Button("Tout sélectionner") { withAnimation { m.cocherSurs() } }.controlSize(.large).boutonVerre()
                    }
                    ForEach(gros) { CarteReste(r: $0) }
                    if !petits.isEmpty {
                        Repli(titre: pluriel(petits.count, "petit reste", "petits restes"), texte: "Moins de 1 Mo chacun. Tu peux les ignorer.", ouvert: $petitsVisibles) {
                            ForEach(petits) { CarteReste(r: $0) }
                        }
                    }
                }
                if !verifier.isEmpty {
                    Repli(titre: "À vérifier (\(verifier.count))", texte: "Une app installée s'en sert peut-être encore. Dans le doute, laisse-les.", ouvert: $verifierVisibles) {
                        ForEach(verifier) { CarteReste(r: $0) }
                    }
                }
                if !proteges.isEmpty {
                    TitreSection(titre: "Protégés", texte: "Ces dossiers contiennent peut-être tes sauvegardes ou tes documents. iCleaner n'y touche pas.")
                    ForEach(proteges) { CarteReste(r: $0) }
                }
            }
        }
        .barreEnBas {
            BarreChoix(nombre: c.count, taille: c.reduce(0) { $0 + $1.taille }, couleur: .orange) { withAnimation { m.cochesRestes = [] } }
                continuer: { m.montrerApercu("Supprimer ces restes ?", c) }
        }
        .animation(.smooth, value: c.isEmpty)
    }
}

/// Une partie moins importante, fermée au départ.
private struct Repli<C: View>: View {
    let titre: String
    let texte: String
    @Binding var ouvert: Bool
    @ViewBuilder var contenu: C
    var body: some View {
        Button { withAnimation { ouvert.toggle() } } label: {
            HStack {
                TitreSection(titre: titre, texte: texte)
                Spacer()
                Image(systemName: "chevron.down").fontWeight(.semibold).foregroundStyle(.secondary).rotationEffect(.degrees(ouvert ? 180 : 0))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityHint(ouvert ? "Ouvert" : "Fermé")
        if ouvert { contenu }
    }
}

private struct CarteReste: View {
    @Environment(Modele.self) private var m
    let r: Reste
    @State private var ouvert = false

    /// La grande case ne prend que ce qui est sûr, sauf si tout est à vérifier.
    private var cibles: [String] {
        let n: Certitude = r.certitude == .sure ? .sure : .aVerifier
        return r.elements.filter { $0.certitude == n }.map(\.id)
    }

    private var detail: String {
        let n = r.elements.filter { m.cochesRestes.contains($0.id) }
        let tout = pluriel(r.elements.count, "fichier ou dossier", "fichiers et dossiers")
        return n.isEmpty || n.count == r.elements.count ? tout : "\(n.count) choisis sur \(r.elements.count), soit \(octets(n.reduce(0) { $0 + $1.taille }))"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if r.certitude == .protege { Image(systemName: "lock.fill").font(.title3).foregroundStyle(.blue).frame(width: 30).accessibilityLabel("Protégé") }
                else {
                    Coche(nom: r.nom, couleur: .orange, active: Binding(get: { cibles.allSatisfy(m.cochesRestes.contains) }, set: { v in
                        withAnimation { if v { m.cochesRestes.formUnion(cibles) } else { m.cochesRestes.subtract(r.elements.map(\.id)) } }
                    }))
                }
                Button { withAnimation { ouvert.toggle() } } label: {
                    HStack(spacing: 12) {
                        Initiale(nom: r.nom)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.nom.prefix(1).uppercased() + r.nom.dropFirst()).font(.headline)
                            Text(detail).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(octets(r.taille)).font(.title3).fontWeight(.medium).monospacedDigit()
                        Image(systemName: "chevron.down").foregroundStyle(.secondary).rotationEffect(.degrees(ouvert ? 180 : 0))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain).help("Voir les détails")
            }
            .padding(14)
            if ouvert {
                ForEach(r.elements) { e in
                    Divider()
                    LigneFichier(e: e, coche: Binding(get: { m.cochesRestes.contains(e.id) }, set: { v in
                        withAnimation { if v { m.cochesRestes.insert(e.id) } else { m.cochesRestes.remove(e.id) } }
                    }), couleur: .orange).padding(.horizontal, 14)
                }
            }
        }
        .carte()
    }
}

// MARK: Lancements automatiques

struct EcranFond: View {
    @Environment(Modele.self) private var m
    var body: some View {
        let inutiles = m.taches.filter { $0.etat == .orpheline }, autres = m.taches.filter { $0.etat != .orpheline }
        PageCadre(page: .fond) {
            if m.taches.isEmpty {
                if m.enCours { Attente(texte: "Je regarde ce qui se lance tout seul…") }
                else { ToutVaBien(titre: "Rien ne se lance tout seul", texte: "Aucun programme ajouté ne démarre sans toi.") }
            } else {
                if !inutiles.isEmpty {
                    TitreSection(titre: "Ne servent plus à rien", texte: "Leur app n'est plus là. Tu peux les supprimer.")
                    ForEach(inutiles) { CarteTache(t: $0) }
                }
                if !autres.isEmpty {
                    HStack(alignment: .bottom) {
                        TitreSection(titre: "Les autres", texte: "C'est normal d'en avoir. Tu peux en désactiver dans les réglages du Mac.")
                        Spacer()
                        Button("Ouvrir les réglages") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
                        }
                        .controlSize(.large).boutonVerre()
                    }
                    ForEach(autres) { CarteTache(t: $0) }
                }
            }
        }
    }
}

private struct CarteTache: View {
    @Environment(Modele.self) private var m
    let t: TacheFond
    @State private var infos = false
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Initiale(nom: t.nom, cote: 44)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(t.nom).font(.headline)
                    if t.etat == .active { Pastille(texte: "Ouvert en ce moment", couleur: .green) }
                }
                Text(t.explication).fixedSize(horizontal: false, vertical: true)
                Text([t.editeur.map { "Créé par \($0)" }, t.quand].compactMap { $0 }.joined(separator: " · ")).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button("Détails", systemImage: "info.circle") { infos = true }.labelStyle(.iconOnly).buttonStyle(.borderless).font(.title3).help("Détails techniques")
                .popover(isPresented: $infos, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Nom technique").font(.caption).foregroundStyle(.secondary); Text(t.label)
                        if let p = t.programme { Text("Programme").font(.caption).foregroundStyle(.secondary); Text(p) }
                        Text("Fichier").font(.caption).foregroundStyle(.secondary); Text(m.lieux.cheminCourt(t.url))
                        Text(t.toutLeMac ? "Concerne tous les comptes de ce Mac." : "Concerne seulement ton compte.").foregroundStyle(.secondary)
                    }
                    .textSelection(.enabled).frame(width: 380, alignment: .leading).padding(16)
                }
            if t.etat == .orpheline {
                Button("Supprimer…") { m.montrerApercu("Supprimer ce lancement ?", [t.element]) }.controlSize(.large).boutonPrincipal(.indigo)
            }
        }
        .padding(16).carte()
    }
}

// MARK: Fichiers d'installation

struct EcranInstallateurs: View {
    @Environment(Modele.self) private var m
    var body: some View {
        let anciens = m.installateurs.filter(\.ancien), recents = m.installateurs.filter { !$0.ancien }
        let c = m.installateursCoches
        PageCadre(page: .installateurs) {
            if m.installateurs.isEmpty {
                if m.enCours { Attente(texte: "Je regarde dans Téléchargements et sur le Bureau…") }
                else { ToutVaBien(titre: "Rien à ranger ici", texte: "Aucun fichier d'installation dans Téléchargements ni sur le Bureau.") }
            } else {
                if !anciens.isEmpty {
                    HStack(alignment: .bottom) {
                        TitreSection(titre: "Là depuis plus d'un mois", texte: "Tu n'en as sans doute plus besoin.")
                        Spacer()
                        Button("Tout sélectionner") { withAnimation { m.cochesInstallateurs.formUnion(anciens.map(\.id)) } }.controlSize(.large).boutonVerre()
                    }
                    ForEach(anciens) { CarteInstallateur(i: $0) }
                }
                if !recents.isEmpty {
                    TitreSection(titre: "Récents", texte: "Vérifie que l'app est bien installée avant.")
                    ForEach(recents) { CarteInstallateur(i: $0) }
                }
            }
        }
        .barreEnBas {
            BarreChoix(nombre: c.count, taille: c.reduce(0) { $0 + $1.taille }, couleur: .green) { withAnimation { m.cochesInstallateurs = [] } }
                continuer: { m.montrerApercu("Supprimer ces fichiers ?", c) }
        }
        .animation(.smooth, value: c.isEmpty)
    }
}

private struct CarteInstallateur: View {
    @Environment(Modele.self) private var m
    let i: Installateur
    var body: some View {
        let actif = Binding(get: { m.cochesInstallateurs.contains(i.id) }, set: { v in
            withAnimation { if v { m.cochesInstallateurs.insert(i.id) } else { m.cochesInstallateurs.remove(i.id) } }
        })
        HStack(spacing: 12) {
            Coche(nom: i.element.url.lastPathComponent, couleur: .green, active: actif)
            Image(nsImage: NSWorkspace.shared.icon(forFile: i.element.url.path)).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(i.element.url.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                Text("\(i.element.url.path.contains("/Desktop/") ? "Sur le Bureau" : "Dans Téléchargements") · \(age)").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Text(octets(i.element.taille)).font(.title3).fontWeight(.medium).monospacedDigit()
        }
        .padding(14).carte().contentShape(.rect).onTapGesture { actif.wrappedValue.toggle() }
    }
    private var age: String {
        let j = i.jours()
        if j == 0 { return "aujourd'hui" }
        if j < 60 { return "il y a \(pluriel(j, "jour", "jours"))" }
        return j < 730 ? "il y a \(j / 30) mois" : "il y a \(j / 365) ans"
    }
}
