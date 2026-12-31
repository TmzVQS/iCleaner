import Foundation
import Testing
@testable import Moteur

/// Chaque test travaille dans son propre faux Mac, dans le dossier temporaire.
final class MoteurTests {
    let dossier: URL
    let l: Lieux
    init() throws {
        dossier = FileManager.default.temporaryDirectory.appending(path: "iCleanerTests-\(UUID().uuidString)")
        l = try FauxMac.creer(dans: dossier, octetsParKo: 10)
    }
    deinit { try? FileManager.default.removeItem(at: dossier) }

    var analyse: Analyse { Analyse(l, Inventaire.lire(l)) }
    func app(_ nom: String) throws -> AppInstallee { try #require(Inventaire.lire(l).apps.first { $0.nom == nom }) }
    func courts(_ e: [Element]) -> Set<String> { Set(e.map { l.cheminCourt($0.url) }) }
    func existe(_ base: URL, _ c: String) -> Bool { FileManager.default.fileExists(atPath: base.appending(path: c).path) }
    func empreinte() -> Set<String> {
        Set((FileManager.default.enumerator(atPath: dossier.path)?.allObjects as? [String]) ?? [])
    }

    @Test func listeLesAppsAvecLeurTaille() throws {
        let apps = Inventaire.lire(l).apps
        #expect(apps.count == 6)
        #expect(try app("Safran").apple)
        let t = Disque.taille(try app("Papillon Notes").url)
        #expect(t >= 480_000 && t < 520_000)
    }

    @Test func trouveLesFichiersDUneApp() throws {
        let f = analyse.fichiers(de: try app("Papillon Notes"))
        #expect(courts(f.filter { $0.certitude == .sure }) == [
            "/Applications/Papillon Notes.app",
            "~/Library/Application Support/com.papillon.notes", "~/Library/Caches/com.papillon.notes",
            "~/Library/Preferences/com.papillon.notes.plist", "~/Library/Containers/com.papillon.notes.widget",
            "~/Library/Saved Application State/com.papillon.notes.savedState",
            "~/Library/HTTPStorages/com.papillon.notes.binarycookies", "~/Library/LaunchAgents/com.papillon.notes.rappel.plist",
        ])
        // Le nom seul ne suffit pas : proposé, mais à vérifier.
        #expect(courts(f.filter { $0.certitude == .aVerifier }) == ["~/Library/Application Support/Papillon Notes"])
    }

    @Test func neMelangePasDeuxAppsAuNomProche() throws {
        let notes = courts(analyse.fichiers(de: try app("Papillon Notes")))
        #expect(!notes.contains("~/Library/Caches/com.papillon.notes.pro"))
        #expect(!notes.contains("~/Library/Preferences/com.papillon.notesque.plist"))
        #expect(courts(analyse.fichiers(de: try app("Papillon Notes Pro"))).contains("~/Library/Caches/com.papillon.notes.pro"))
    }

    @Test func trouveLeDossierChezLEditeur() throws {
        let f = analyse.fichiers(de: try app("Studio Corail"))
        #expect(courts(f).contains("~/Library/Application Support/Corail/Studio Corail"))
        #expect(!courts(f).contains("~/Library/Application Support/Corail"))
    }

    @Test func gardeLesSauvegardesDeJeux() throws {
        let f = analyse.fichiers(de: try app("Pixel Quête"))
        let s = try #require(f.first { $0.url.lastPathComponent == "io.pixelquete.jeu" && $0.categorie == .donnees })
        #expect(s.certitude == .protege)
        let b = Nettoyeur(l).mettreALaCorbeille(f)
        #expect(b.echecs.map(\.url) == [s.url])
        #expect(existe(l.biblio, "Application Support/io.pixelquete.jeu/saves/partie1.sav"))
        #expect(!existe(l.racine, "Applications/Pixel Quête.app"))
    }

    @Test func lesAppsAppleSontIntouchables() throws {
        let a = try app("Safran")
        #expect(analyse.fichiers(de: a).isEmpty)
        #expect(throws: Refus.apple) { try Gardien(l).verifier(a.url) }
    }

    @Test func trouveLesRestes() throws {
        let r = analyse.restes()
        let montage = try #require(r.first { $0.nom == "Montage" })
        #expect(courts(montage.elements) == [
            "~/Library/Application Support/com.vieuxstudio.Montage", "~/Library/Application Support/Montage",
            "~/Library/Caches/com.vieuxstudio.Montage", "~/Library/Preferences/com.vieuxstudio.Montage.plist",
            "/Library/LaunchDaemons/com.vieuxstudio.Montage.assistant.plist",
        ])
        #expect(montage.elements.first { $0.url.lastPathComponent == "Montage" }?.certitude == .aVerifier)
        let tous = courts(r.flatMap(\.elements))
        #expect(tous.contains("/Library/LaunchAgents/com.radiosilenceapp.agent.plist"))
        for interdit in ["Knowledge", "apple", "mysql", "pixelquete", "Documents", "Music"] {
            #expect(!tous.contains { $0.contains(interdit) }, "\(interdit) ne doit pas être un reste")
        }
        let jeu = try #require(r.flatMap(\.elements).first { $0.url.path.contains("vieuxjeu") })
        #expect(jeu.certitude == .protege)
    }

    @Test func memeEditeurRendLeResteIncertain() throws {
        let e = try #require(analyse.restes().flatMap(\.elements).first { $0.url.path.contains("AncienOutil") })
        #expect(e.certitude == .aVerifier)
    }

    @Test func unDossierIllisibleEstVerrouille() throws {
        let d = l.biblio.appending(path: "Caches/com.vieuxstudio.Montage")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: d.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: d.path) }
        let e = try #require(analyse.restes().flatMap(\.elements).first { $0.url == d })
        #expect(e.certitude == .protege)
        #expect(throws: Refus.illisible) { try Gardien(l).verifier(d) }
        #expect(Nettoyeur(l).mettreALaCorbeille([e]).deplaces.isEmpty)
    }

    @Test func uneAppQuiAChangeDIdentifiantEstIncertaine() throws {
        try FauxMac.fichier(l.biblio, "Preferences/net.ancien.Minuteur.plist", 1)
        try FauxMac.fichier(l.biblio, "Caches/com.onevcat.Kingfisher.ImageCache/x", 1)
        let e = analyse.restes().flatMap(\.elements)
        #expect(e.first { $0.url.path.contains("net.ancien") }?.certitude == .aVerifier)
        #expect(!e.contains { $0.url.path.contains("Kingfisher") })
    }

    @Test func regroupeLesFichiersDUneMemeApp() throws {
        let r = try #require(analyse.restes().first { $0.nom == "Radio Silence" })
        #expect(r.elements.count == 2)
        #expect(Identifiants.racineApp("org.nxnative.0100cc00102b4000") == "org.nxnative")
    }

    @Test func unIdentifiantConnuDeMacOSNEstPasUnReste() {
        #expect(!analyse.restes(connue: { $0.contains("vieuxstudio") }).contains { $0.nom == "Montage" })
    }

    @Test func expliqueLArrierePlan() throws {
        let t = analyse.taches()
        let radio = try #require(t.first { $0.nom == "Radio Silence" })
        #expect(radio.etat == .orpheline && radio.editeur == "Juuso Salonen" && radio.toutLeMac)
        #expect(radio.explication.contains("Pare-feu"))
        #expect(t.first { $0.nom == "MySQL" }?.etat == .inactive)
        #expect(t.first { $0.nom == "Papillon Notes" }?.quand == "À l'ouverture de session")
    }

    @Test func trouveSeulementLesInstallateurs() {
        let i = analyse.installateurs()
        #expect(Set(i.map { $0.element.url.lastPathComponent }) ==
            ["Studio Corail 12.dmg", "Montage-Installer.pkg", "Minuteur.dmg", "Pilote imprimante.pkg"])
        #expect(i.first { $0.element.url.lastPathComponent == "Minuteur.dmg" }?.jours() == 3)
    }

    @Test func lAnalyseNeModifieRien() throws {
        let avant = empreinte()
        let a = analyse
        for x in a.inventaire.apps { _ = a.fichiers(de: x) }
        _ = a.restes(); _ = a.taches(); _ = a.installateurs()
        #expect(empreinte() == avant)
    }

    @Test func metALaCorbeillePuisRemetEnPlace() throws {
        let avant = empreinte()
        let f = analyse.fichiers(de: try app("Papillon Notes")).filter { $0.certitude == .sure }
        let n = Nettoyeur(l)
        let b = n.mettreALaCorbeille(f)
        #expect(b.echecs.isEmpty && b.deplaces.count == f.count)
        for d in b.deplaces {
            #expect(!FileManager.default.fileExists(atPath: d.origine.path))
            #expect(try #require(d.corbeille).path.hasPrefix(l.corbeille.path + "/"))
        }
        #expect(existe(l.racine, "Applications/Papillon Notes Pro.app"))
        #expect(n.annuler(b).isEmpty)
        #expect(empreinte().subtracting(avant) == ["Maison/.Trash"])
        #expect(avant.isSubset(of: empreinte()))
    }

    @Test func annulerNEcraseRien() throws {
        let f = analyse.fichiers(de: try app("Minuteur"))
        let n = Nettoyeur(l)
        let b = n.mettreALaCorbeille(f)
        try FauxMac.fichier(l.maison, "Applications/Minuteur.app/nouveau", 1)
        #expect(n.annuler(b).count == 1)
        #expect(existe(l.maison, "Applications/Minuteur.app/nouveau"))
    }

    @Test func leGardienRefuseToutLeReste() throws {
        let g = Gardien(l)
        let interdits = [
            l.maison, l.biblio, l.racine, l.racine.appending(path: "Applications"), l.biblio.appending(path: "Caches"),
            l.biblio.appending(path: "Preferences/com.apple.dock.plist"), l.biblio.appending(path: "Group Containers/group.com.apple.notes"),
            l.biblio.appending(path: "Keychains/login.keychain-db"), l.biblio.appending(path: "Keychains"),
            l.maison.appending(path: "Documents"), l.maison.appending(path: "Documents/com.vieuxstudio.Montage"),
            l.maison.appending(path: "Music/Montage.m4a"), l.maison.appending(path: "Downloads/photo-vacances.jpg"),
            l.maison.appending(path: "Downloads/Projet/release.dmg"), l.maison.appending(path: "Downloads/Projet"),
            l.biblio.appending(path: "Caches/../Keychains"), l.biblio.appending(path: "Application Support/Knowledge"),
            l.racine.appending(path: "Applications/Papillon Notes.app/Contents"),
            URL(fileURLWithPath: "/System/Library"), URL(fileURLWithPath: "/usr/bin/true"),
        ]
        for u in interdits { #expect(throws: Refus.self, "\(u.path) aurait dû être refusé") { try g.verifier(u) } }
    }

    @Test func leGardienNeSuitPasLesLiens() throws {
        let fm = FileManager.default
        // Une zone autorisée remplacée par un lien vers Documents.
        try fm.removeItem(at: l.biblio.appending(path: "Logs"))
        try fm.createSymbolicLink(at: l.biblio.appending(path: "Logs"), withDestinationURL: l.maison.appending(path: "Documents"))
        #expect(throws: Refus.lien) { try Gardien(l).verifier(l.biblio.appending(path: "Logs/com.vieuxstudio.Montage")) }
        // Un lien posé dans une zone : seul le lien part, pas sa cible.
        let lien = l.biblio.appending(path: "Caches/com.vieuxstudio.lien")
        try fm.createSymbolicLink(at: lien, withDestinationURL: l.maison.appending(path: "Documents"))
        let e = Element(url: lien, categorie: .cache, certitude: .sure, raison: "", taille: 0, admin: false)
        #expect(Nettoyeur(l).mettreALaCorbeille([e]).echecs.isEmpty)
        #expect(existe(l.maison, "Documents/com.vieuxstudio.Montage/film.mov"))
    }

    @Test func fonctionneAussiDerriereUnLien() throws {
        let d = URL(fileURLWithPath: "/tmp/iCleanerTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: d) }
        let l = try FauxMac.creer(dans: d, octetsParKo: 10)
        #expect(Analyse(l, Inventaire.lire(l)).restes().count >= 3)
    }

    @Test func siLAppResisteSesReglagesRestent() throws {
        let f = analyse.fichiers(de: try app("Papillon Notes"))
        try FileManager.default.removeItem(at: try app("Papillon Notes").url)
        let b = Nettoyeur(l).mettreALaCorbeille(f)
        #expect(b.deplaces.isEmpty && b.echecs.count == 1)
        #expect(existe(l.biblio, "Preferences/com.papillon.notes.plist"))
    }

    @Test func unTemoinAbsentNeVeutPasDireRefuse() throws {
        let absent = dossier.appending(path: "absent").path, ferme = dossier.appending(path: "ferme"), ouvert = dossier.path
        try FileManager.default.createDirectory(at: ferme, withIntermediateDirectories: true, attributes: [.posixPermissions: 0])
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ferme.path) }
        #expect(Disque.accesComplet(temoins: [absent]))
        #expect(!Disque.accesComplet(temoins: [absent, ferme.path]))
        #expect(Disque.accesComplet(temoins: [absent, ferme.path, ouvert]))
    }

    @Test func nettoieLesIdentifiants() {
        #expect(Identifiants.nettoyer("ABCDE12345.group.com.x.y.plist") == "com.x.y")
        #expect(Identifiants.nettoyer("group.com.x.y") == "com.x.y")
        #expect(!Identifiants.correspond("com.foo.autre", "com.foo"))
        #expect(!Identifiants.ressembleAUnIdentifiant("default.store.shm"))
        #expect(Identifiants.editeur("io.github.moi.App") == "io.github.moi")
        #expect(Identifiants.estApple("243LU875E5.groups.com.apple.podcasts"))
    }
}
