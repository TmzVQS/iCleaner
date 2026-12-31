<p align="center"><img src="docs/icone.png" width="128" alt="Icône d'iCleaner"></p>

<h1 align="center">iCleaner</h1>

<p align="center">Nettoie ton Mac et prends-en soin, simplement.<br>
Gratuit, en français, sans compte. Rien ne quitte ton Mac.</p>

<p align="center"><a href="https://github.com/TmzVQS/iCleaner/releases/latest"><b>Télécharger la dernière version</b></a></p>

<p align="center"><img src="docs/accueil.png" width="820" alt="Accueil d'iCleaner : la place à libérer et les six rubriques"></p>

## Ce que ça fait

**🔵 Désinstaller une app.** La place qu'elle prend vraiment, avec ses données, ses fichiers temporaires et ses réglages, et de quoi tout retirer d'un coup.

**🟠 Anciennes apps.** Les fichiers laissés par des apps que tu as déjà supprimées.

**🟢 Fichiers d'installation.** Les vieux `.dmg`, `.pkg` et `.xip` de Téléchargements et du Bureau.

**🔵 Ce qui prend de la place.** Tout ton disque, du plus gros au plus petit, avec un mot d'explication. iCleaner montre tes gros fichiers mais ne les supprime pas : la loupe les ouvre dans le Finder. Seuls les caches d'outils de développement (Xcode, Gradle, npm…) peuvent partir d'ici, car ils se recréent.

**🩷 Santé du Mac.** Sauvegarde, batterie, disque, place libre, mises à jour, FileVault et pare-feu : ce qui va, ce qui ne va pas, et le bouton pour régler ça.

**🟤 Historique.** Tes anciens nettoyages, à remettre en place tant que la Corbeille n'est pas vidée.

**🟣 Lancements automatiques.** Ce qui s'ouvre tout seul, qui l'a créé et à quoi ça sert, en mots simples.

<p align="center">
  <img src="docs/place.png" width="410" alt="Exploration du disque, du plus gros dossier au plus petit">
  <img src="docs/sante.png" width="410" alt="Santé du Mac, avec un point à regarder">
</p>

<p align="center">
  <img src="docs/app.png" width="410" alt="Détail d'une app et répartition de la place prise">
  <img src="docs/restes.png" width="410" alt="Restes d'anciennes apps, en mode sombre">
</p>

## Tu gardes la main

1. **Tu choisis** ce dont tu ne veux plus.
2. **Tu vérifies** : une liste montre tout ce qui va partir.
3. **Corbeille** : rien n'est supprimé définitivement, et un bouton permet de tout remettre.

<p align="center"><img src="docs/apercu.png" width="620" alt="Vérification avant la mise à la Corbeille"></p>

iCleaner refuse de toucher :

- aux fichiers de macOS et aux apps Apple ;
- à tout ce qui est hors des dossiers prévus : tes documents, ta musique et tes photos n'en font pas partie ;
- aux dossiers qui ressemblent à des sauvegardes de jeux ou à des documents, ou qu'il n'arrive pas à lire.

Chaque fichier est revérifié juste avant d'être déplacé.

Pour les navigateurs, les messageries, les gestionnaires de mots de passe et les apps de notes les plus connus, iCleaner te prévient et ne coche pas leurs données.

<p align="center"><img src="docs/navigateur.png" width="620" alt="Avertissement avant de désinstaller un navigateur"></p>

**À savoir :** iCleaner reconnaît les fichiers à leur identifiant et à leur nom. Il peut en manquer, ou mal en classer un. Lis la liste avant de valider, et attends un jour ou deux avant de vider la Corbeille. Les réglages d'une ancienne app peuvent encore servir si tu comptes la réinstaller.

## Installer

Il faut macOS 14 ou plus récent et un Mac Apple Silicon (M1 et suivants). L'apparence Liquid Glass demande macOS 26 ou plus récent.

1. Télécharge le fichier `.zip` de la [dernière version](https://github.com/TmzVQS/iCleaner/releases/latest) et ouvre-le.
2. Glisse **iCleaner** dans **Applications**.
3. L'app n'est pas notarisée par Apple, donc macOS la bloque la première fois. Va dans **Réglages Système → Confidentialité et sécurité** et clique sur **Ouvrir quand même**.
4. Dans iCleaner, clique sur **Autoriser…** et active l'**accès complet au disque**, puis ferme et rouvre l'app. Sans lui, macOS cache une partie des fichiers.

Pour certains fichiers protégés, le Finder demande ton mot de passe. iCleaner ne le voit jamais.

Les mises à jour sont proposées dans l'app. Une nouvelle version n'est installée que si elle porte la même signature que la tienne.

Si tu as la 1.1.0, télécharge la 2.0.0 à la main une dernière fois.

<p align="center"><img src="docs/lancements.png" width="620" alt="Lancements automatiques expliqués"></p>

## Vie privée

iCleaner ne collecte rien et n'envoie rien de tes fichiers. Sa seule connexion : demander à GitHub, une fois par jour au plus, s'il existe une nouvelle version. Tu peux la couper dans le menu **iCleaner**.

L'historique est un petit fichier gardé sur ton Mac.

## Pour les développeurs

SwiftUI, sans dépendance externe. Il faut Xcode 26 ou plus récent.

```bash
swift test                  # tests, sur un faux Mac temporaire
./construire.sh             # crée dist/iCleaner.app
./construire.sh installer   # crée l'app et la met dans Applications
dist/iCleaner.app/Contents/MacOS/iCleaner --demo /tmp/demo   # mode démo, avec de faux fichiers
```

- `Sources/Moteur` : l'analyse et les règles de sécurité. `Gardien.swift` décide de ce qui peut partir.
- `Sources/iCleaner` : l'interface.

Les captures de cette page viennent du mode démo.

## Licence

[GPL 3.0](LICENSE)
