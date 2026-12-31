import Foundation

/// Fabrique un faux Mac avec de fausses apps, pour les tests et le mode démo.
public enum FauxMac {
    /// - Parameter octetsParKo: 1000 pour des tailles réalistes, moins pour des tests rapides.
    @discardableResult
    public static func creer(dans dossier: URL, octetsParKo: Int = 1000) throws -> Lieux {
        try $echelle.withValue(octetsParKo) { try remplir(dossier) }
    }

    @TaskLocal private static var echelle = 1000

    private static func remplir(_ dossier: URL) throws -> Lieux {
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let l = Lieux.faux(dans: dossier)
        let apps = l.racine.appending(path: "Applications")
        try app(apps, "Papillon Notes", "com.papillon.notes", "3.2", 48_000, incluses: ["com.papillon.notes.widget"])
        try app(apps, "Papillon Notes Pro", "com.papillon.notes.pro", "1.0", 30_000)
        try app(apps, "Studio Corail", "org.corail.studio", "12.1", 210_000)
        try app(apps, "Pixel Quête", "io.pixelquete.jeu", "0.9", 96_000)
        try app(apps, "Safran", "com.apple.Safran", "26.0", 12_000)
        try app(l.maison.appending(path: "Applications"), "Minuteur", "fr.minuteur.app", "2.0", 6_000)

        let b = l.biblio, s = l.biblioSysteme
        // Papillon Notes
        try fichier(b, "Application Support/com.papillon.notes/base.db", 9_000)
        try fichier(b, "Application Support/Papillon Notes/modeles.json", 700)
        try fichier(b, "Caches/com.papillon.notes/cache.bin", 22_000)
        try fichier(b, "Caches/com.papillon.notes.pro/cache.bin", 3_000)
        try fichier(b, "Preferences/com.papillon.notes.plist", 8)
        try fichier(b, "Preferences/com.papillon.notesque.plist", 8)
        try fichier(b, "Containers/com.papillon.notes.widget/Data/etat.bin", 400)
        try fichier(b, "Saved Application State/com.papillon.notes.savedState/data", 40)
        try fichier(b, "HTTPStorages/com.papillon.notes.binarycookies", 12)
        try tache(b, "LaunchAgents/com.papillon.notes.rappel.plist", "com.papillon.notes.rappel",
                  "/Applications/Papillon Notes.app/Contents/MacOS/Papillon Notes", ["RunAtLoad": true])
        // Studio Corail
        try fichier(b, "Application Support/Corail/Studio Corail/presets.bin", 14_000)
        try fichier(b, "Caches/org.corail.studio/apercus.bin", 65_000)
        try fichier(b, "Logs/Studio Corail/journal.log", 900)
        // Un jeu avec des sauvegardes, à ne jamais toucher
        try fichier(b, "Application Support/io.pixelquete.jeu/saves/partie1.sav", 2_000)
        try fichier(b, "Caches/io.pixelquete.jeu/textures.bin", 18_000)
        // Restes d'apps disparues
        try fichier(b, "Application Support/com.vieuxstudio.Montage/projet.bin", 120_000)
        try fichier(b, "Application Support/Montage/effets.bin", 34_000)
        try fichier(b, "Caches/com.vieuxstudio.Montage/rendu.bin", 80_000)
        try fichier(b, "Preferences/com.vieuxstudio.Montage.plist", 8)
        try tache(s, "LaunchDaemons/com.vieuxstudio.Montage.assistant.plist", "com.vieuxstudio.Montage.assistant",
                  "/Applications/Montage.app/Contents/MacOS/assistant", ["KeepAlive": true])
        try tache(s, "LaunchAgents/com.radiosilenceapp.agent.plist", "com.radiosilenceapp.agent",
                  "/Applications/Radio Silence.app/Contents/MacOS/Radio Silence", ["RunAtLoad": true])
        try fichier(b, "Preferences/com.radiosilenceapp.client.plist", 8)
        try fichier(b, "Preferences/org.corail.AncienOutil.plist", 8)
        try fichier(b, "Application Support/com.vieuxjeu.Aventure/Saves/heros.sav", 5_000)
        try tache(b, "LaunchAgents/homebrew.mxcl.mysql.plist", "homebrew.mxcl.mysql", "/opt/homebrew/bin/mysqld_safe", ["RunAtLoad": true])
        try fichier(l.racine, "opt/homebrew/bin/mysqld_safe", 10)
        // Fichiers de macOS et fichiers perso
        try fichier(b, "Preferences/com.apple.dock.plist", 8)
        try fichier(b, "Application Support/Knowledge/base.db", 500)
        try fichier(b, "Group Containers/group.com.apple.notes/notes.db", 500)
        try fichier(b, "Keychains/login.keychain-db", 100)
        try fichier(l.maison, "Documents/com.vieuxstudio.Montage/film.mov", 9_000)
        try fichier(l.maison, "Music/Montage.m4a", 4_000)
        // Navigateur, dossiers partagés, caches de développement, gros fichiers
        try app(apps, "Boussole", "net.boussole.navigateur", "7.0", 150_000, schemas: ["http", "https"])
        try fichier(b, "Application Support/net.boussole.navigateur/Favoris.db", 6_000)
        try fichier(b, "Caches/net.boussole.navigateur/pages.bin", 40_000)
        try fichier(l.partage, "Studio Corail/licence.bin", 20)
        try fichier(l.partage, "Papillon Notes_assistant/x.bin", 20)
        try fichier(l.maison, ".gradle/caches/jars.bin", 60_000)
        try fichier(b, "Developer/Xcode/DerivedData/Projet/build.bin", 90_000)
        try fichier(l.maison, "Movies/Vacances à la mer.mov", 140_000, jours: 300)
        try fichier(l.maison, "Movies/Anniversaire.mov", 104_000, jours: 700)
        try fichier(l.maison, "Pictures/Photos 2025/album.zip", 70_000, jours: 400)
        // Installateurs
        try fichier(l.maison, "Downloads/Studio Corail 12.dmg", 180_000, jours: 210)
        try fichier(l.maison, "Downloads/Montage-Installer.pkg", 95_000, jours: 400)
        try fichier(l.maison, "Downloads/Minuteur.dmg", 5_000, jours: 3)
        try fichier(l.maison, "Downloads/photo-vacances.jpg", 3_000, jours: 500)
        try fichier(l.maison, "Downloads/Projet/release.dmg", 3_000, jours: 500)
        try fichier(l.maison, "Desktop/Pilote imprimante.pkg", 41_000, jours: 95)
        return l
    }

    static func fichier(_ base: URL, _ chemin: String, _ ko: Int, jours: Int = 0) throws {
        let u = base.appending(path: chemin)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 7, count: ko * echelle).write(to: u)
        if jours > 0 {
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -Double(jours) * 86_400)], ofItemAtPath: u.path)
        }
    }

    static func app(_ dossier: URL, _ nom: String, _ id: String, _ version: String, _ ko: Int, incluses: [String] = [], schemas: [String] = []) throws {
        let c = dossier.appending(path: "\(nom).app/Contents")
        try fichier(c, "MacOS/\(nom)", ko)
        try plist(["CFBundleIdentifier": id, "CFBundleShortVersionString": version, "CFBundleName": nom, "CFBundleURLTypes": [["CFBundleURLSchemes": schemas]],
                   "CFBundleDocumentTypes": schemas.isEmpty ? [] : [["LSItemContentTypes": ["public.html"]]]], c.appending(path: "Info.plist"))
        for i in incluses { try plist(["CFBundleIdentifier": i], c.appending(path: "PlugIns/\(i).appex/Contents/Info.plist")) }
    }

    static func tache(_ base: URL, _ chemin: String, _ label: String, _ prog: String, _ plus: [String: Any]) throws {
        try plist(plus.merging(["Label": label, "ProgramArguments": [prog]]) { a, _ in a }, base.appending(path: chemin))
    }

    static func plist(_ d: [String: Any], _ u: URL) throws {
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: d, format: .xml, options: 0).write(to: u)
    }
}
