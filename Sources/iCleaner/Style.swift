import AppKit
import Moteur
import SwiftUI

// MARK: Liquid Glass, avec un équivalent pour les macOS plus anciens

extension View {
    @ViewBuilder func verre(_ teinte: Color? = nil, rayon: CGFloat = 22, interactif: Bool = false) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(teinte?.opacity(0.22)).interactive(interactif), in: .rect(cornerRadius: rayon))
        } else {
            background(.regularMaterial, in: .rect(cornerRadius: rayon))
                .background((teinte ?? .clear).opacity(0.12), in: .rect(cornerRadius: rayon))
        }
    }

    @ViewBuilder func boutonVerre() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glass) } else { buttonStyle(.bordered) }
    }

    @ViewBuilder func boutonPrincipal(_ couleur: Color) -> some View {
        if #available(macOS 26, *) { buttonStyle(.glassProminent).tint(couleur) } else { buttonStyle(.borderedProminent).tint(couleur) }
    }

    /// Une carte de contenu : opaque et calme, pour que le verre reste réservé aux commandes.
    func carte(rayon: CGFloat = 18) -> some View {
        background(Color(nsColor: .controlBackgroundColor).opacity(0.75), in: .rect(cornerRadius: rayon))
            .overlay { RoundedRectangle(cornerRadius: rayon).strokeBorder(.primary.opacity(0.07)) }
    }

    @ViewBuilder func barreEnBas<B: View>(@ViewBuilder _ barre: () -> B) -> some View {
        if #available(macOS 26, *) { safeAreaBar(edge: .bottom, content: barre) } else { safeAreaInset(edge: .bottom, content: barre) }
    }

    /// Le fond coloré passe sous la barre d'outils, sans bande visible.
    @ViewBuilder func bordHautDoux() -> some View {
        if #available(macOS 26, *) { scrollEdgeEffectStyle(.soft, for: .top) } else { self }
    }

    @ViewBuilder func barreTransparente() -> some View {
        if #available(macOS 15, *) { toolbarBackgroundVisibility(.hidden, for: .windowToolbar) } else { self }
    }

    /// Une grande carte colorée et cliquable de l'accueil.
    func carteColoree(_ c: Color, survol: Bool) -> some View {
        background {
            RoundedRectangle(cornerRadius: 24)
                .fill(LinearGradient(colors: [c.opacity(survol ? 0.42 : 0.30), c.opacity(survol ? 0.22 : 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: .rect(cornerRadius: 24))
        }
        .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(LinearGradient(colors: [.white.opacity(0.55), c.opacity(0.25)], startPoint: .top, endPoint: .bottom)) }
        .shadow(color: c.opacity(survol ? 0.30 : 0.14), radius: survol ? 16 : 9, y: survol ? 7 : 4)
    }

    @ViewBuilder func sansTitreDeBarre() -> some View {
        if #available(macOS 15, *) { toolbar(removing: .title) } else { self }
    }
}

/// Icône blanche sur un carré de couleur, comme dans les Réglages de macOS.
struct Vignette: View {
    let symbole: String
    let couleur: Color
    var cote: CGFloat = 24
    var body: some View {
        Image(systemName: symbole).font(.system(size: cote * 0.5, weight: .semibold)).foregroundStyle(.white)
            .frame(width: cote, height: cote).background(couleur.gradient, in: .rect(cornerRadius: cote * 0.27)).accessibilityHidden(true)
    }
}

/// Une initiale colorée, pour les apps dont l'icône n'existe plus.
struct Initiale: View {
    let nom: String
    var cote: CGFloat = 40
    private static let couleurs: [Color] = [.blue, .orange, .pink, .purple, .green, .teal, .indigo, .red, .mint, .brown]
    var body: some View {
        let n = nom.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 9973 }
        Text(nom.first.map { String($0).uppercased() } ?? "?").font(.system(size: cote * 0.48, weight: .bold, design: .rounded)).foregroundStyle(.white)
            .frame(width: cote, height: cote)
            .background(Self.couleurs[n % Self.couleurs.count].gradient, in: .rect(cornerRadius: cote * 0.24)).accessibilityHidden(true)
    }
}

struct IconeApp: View {
    @Environment(Modele.self) private var m
    let a: AppInstallee
    var cote: CGFloat = 40
    var body: some View {
        if m.lieux.fictif { Initiale(nom: a.nom, cote: cote * 0.84).padding(cote * 0.08) } else {
            Image(nsImage: NSWorkspace.shared.icon(forFile: a.url.path)).resizable().frame(width: cote, height: cote).accessibilityHidden(true)
        }
    }
}

struct Pastille: View {
    let texte: String
    let couleur: Color
    var body: some View {
        Text(texte).font(.caption).fontWeight(.semibold).foregroundStyle(couleur)
            .padding(.horizontal, 8).padding(.vertical, 3).background(couleur.opacity(0.15), in: .capsule).fixedSize()
    }
}

struct Encart<Fin: View>: View {
    let symbole: String
    let couleur: Color
    let titre: String
    let texte: String
    @ViewBuilder var fin: Fin
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbole).font(.title2).foregroundStyle(couleur).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(titre).font(.headline)
                Text(texte).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            fin
        }
        .padding(16).background(couleur.opacity(0.12), in: .rect(cornerRadius: 18))
    }
}

/// Grande case ronde, facile à viser.
struct Coche: View {
    let nom: String
    let couleur: Color
    @Binding var active: Bool
    var body: some View {
        Button { active.toggle() } label: {
            Image(systemName: active ? "checkmark.circle.fill" : "circle").font(.title2)
                .foregroundStyle(active ? AnyShapeStyle(couleur) : AnyShapeStyle(.tertiary)).contentTransition(.symbolEffect(.replace))
                .frame(width: 30, height: 30).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel("Choisir \(nom)").accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Cadre commun à toutes les rubriques : fond coloré, titre, phrase simple, contenu qui défile.
struct PageCadre<C: View>: View {
    @Environment(Modele.self) private var m
    let page: Page
    var titreVisible = true
    @ViewBuilder var contenu: C
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if titreVisible {
                    HStack(spacing: 14) {
                        Vignette(symbole: page.symbole, couleur: page.couleur, cote: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(page.titre).font(.largeTitle).fontWeight(.bold).accessibilityAddTraits(.isHeader)
                            Text(page.phrase).font(.title3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if !m.accesComplet { DemandeAcces() }
                contenu
            }
            .padding(.horizontal, 28).padding(.top, 10).padding(.bottom, 28)
            .frame(maxWidth: 940).frame(maxWidth: .infinity)
        }
        .bordHautDoux()
        .background { FondColore(couleur: page.couleur) }
    }
}

struct FondColore: View {
    let couleur: Color
    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            RadialGradient(colors: [couleur.opacity(0.30), .clear], center: .topLeading, startRadius: 0, endRadius: 620)
            RadialGradient(colors: [couleur.opacity(0.14), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 560)
        }
        .ignoresSafeArea()
    }
}

func ouvrirReglages(_ lien: String) { if let u = URL(string: lien) { NSWorkspace.shared.open(u) } }
func montrer(_ u: URL) { NSWorkspace.shared.activateFileViewerSelecting([u]) }

struct DemandeAcces: View {
    var body: some View {
        Encart(symbole: "hand.raised.fill", couleur: .orange, titre: "Une dernière étape : autoriser iCleaner",
               texte: "macOS lui cache une partie des fichiers. Clique sur Autoriser, active iCleaner dans la liste, puis ferme et rouvre l'app.") {
            Button("Autoriser…") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles")!)
            }
            .controlSize(.large).boutonPrincipal(.orange)
        }
    }
}

struct TitreSection: View {
    let titre: String
    var texte: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titre).font(.title3).fontWeight(.semibold).accessibilityAddTraits(.isHeader)
            if let texte { Text(texte).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.top, 8)
    }
}

struct Attente: View {
    let texte: String
    var body: some View {
        VStack(spacing: 14) { ProgressView().controlSize(.large); Text(texte).foregroundStyle(.secondary) }
            .frame(maxWidth: .infinity).padding(.vertical, 80)
    }
}

struct ToutVaBien: View {
    let titre: String
    let texte: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 52)).foregroundStyle(.green.gradient).accessibilityHidden(true)
            Text(titre).font(.title2).fontWeight(.semibold)
            Text(texte).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 70)
    }
}

/// Barre flottante en bas : ce qui est choisi, et une seule grande action.
struct BarreChoix: View {
    let nombre: Int
    let taille: Int64
    let couleur: Color
    let vider: () -> Void
    let continuer: () -> Void
    var body: some View {
        if nombre > 0 {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(octets(taille)).font(.title3).fontWeight(.semibold).monospacedDigit()
                    Text(pluriel(nombre, "fichier choisi", "fichiers choisis")).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Tout désélectionner", action: vider).controlSize(.large).boutonVerre()
                Button(action: continuer) { Text("Vérifier et supprimer…").padding(.horizontal, 6) }
                    .controlSize(.large).boutonPrincipal(couleur).keyboardShortcut(.defaultAction)
            }
            .padding(.leading, 22).padding(.trailing, 14).padding(.vertical, 12)
            .verre(rayon: 28).frame(maxWidth: 720).padding(.horizontal, 28).padding(.bottom, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: Mots simples pour les fichiers

enum Famille: Int, CaseIterable, Identifiable {
    case app, donnees, temporaires, reglages
    var id: Self { self }
    init(_ c: Categorie) {
        switch c {
        case .application, .installateur: self = .app
        case .donnees, .conteneur, .groupe: self = .donnees
        case .cache, .journaux, .etat, .web, .recreable: self = .temporaires
        case .reglages, .arrierePlan, .outil: self = .reglages
        }
    }
    var titre: String {
        switch self {
        case .app: "L'application"
        case .donnees: "Ses données"
        case .temporaires: "Fichiers temporaires"
        case .reglages: "Réglages et lancements"
        }
    }
    var symbole: String {
        switch self {
        case .app: "app.fill"
        case .donnees: "tray.full.fill"
        case .temporaires: "clock.fill"
        case .reglages: "slider.horizontal.3"
        }
    }
    var couleur: Color {
        switch self {
        case .app: .blue
        case .donnees: .indigo
        case .temporaires: .orange
        case .reglages: .gray
        }
    }
}

/// Le détail technique d'un fichier. Un fichier protégé ne peut pas être coché.
struct LigneFichier: View {
    @Environment(Modele.self) private var m
    let e: Element
    var coche: Binding<Bool>?
    var couleur: Color = .blue
    var body: some View {
        HStack(spacing: 10) {
            if let coche {
                if e.certitude == .protege {
                    Image(systemName: "lock.fill").foregroundStyle(.blue).frame(width: 30).accessibilityLabel("Protégé")
                } else { Coche(nom: e.url.lastPathComponent, couleur: couleur, active: coche) }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(e.categorie.rawValue).fontWeight(.medium)
                    if e.certitude == .aVerifier { Pastille(texte: "À vérifier", couleur: .orange) }
                    if e.certitude == .protege { Pastille(texte: "Protégé", couleur: .blue) }
                    if e.admin {
                        Image(systemName: "key.fill").font(.caption).foregroundStyle(.secondary)
                            .help("macOS demandera ton mot de passe").accessibilityLabel("Mot de passe demandé")
                    }
                }
                Text(m.lieux.cheminCourt(e.url)).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(e.url.path)
                Text(e.raison).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 10)
            Text(octets(e.taille)).monospacedDigit().foregroundStyle(.secondary)
            Button("Afficher dans le Finder", systemImage: "magnifyingglass") { NSWorkspace.shared.activateFileViewerSelecting([e.url]) }
                .labelStyle(.iconOnly).buttonStyle(.borderless).help("Afficher dans le Finder")
        }
        .padding(.vertical, 5)
    }
}
