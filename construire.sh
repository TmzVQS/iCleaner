#!/bin/bash
# Construit dist/iCleaner.app. Avec « installer », le copie aussi dans Applications.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="2.0.0"
IDENTITE="TmzVQS Local Signing"
APP="dist/iCleaner.app"

swift build -c release --product iCleaner
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/iCleaner" "$APP/Contents/MacOS/iCleaner"
# Retire les symboles de débogage, qui contiennent les chemins du Mac de développement.
strip -S -x "$APP/Contents/MacOS/iCleaner"
# SwiftPM déclare l'app construite avec le SDK 14, et macOS lui donne alors l'ancienne apparence.
# On inscrit le vrai SDK pour obtenir Liquid Glass.
vtool -set-build-version macos 14.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace \
    -output "$APP/Contents/MacOS/iCleaner" "$APP/Contents/MacOS/iCleaner" 2>/dev/null

if [ ! -f outils/iCleaner.icns ]; then
    T="$(mktemp -d)"; mkdir "$T/i.iconset"
    swift outils/icone.swift "$T/i.png"
    for n in 16 32 128 256 512; do
        sips -z $n $n "$T/i.png" --out "$T/i.iconset/icon_${n}x${n}.png" >/dev/null
        sips -z $((n * 2)) $((n * 2)) "$T/i.png" --out "$T/i.iconset/icon_${n}x${n}@2x.png" >/dev/null
    done
    iconutil -c icns "$T/i.iconset" -o outils/iCleaner.icns
fi
cp outils/iCleaner.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.tmzvqs.iCleaner</string>
<key>CFBundleName</key><string>iCleaner</string>
<key>CFBundleExecutable</key><string>iCleaner</string>
<key>CFBundleIconFile</key><string>iCleaner</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>CFBundleDevelopmentRegion</key><string>fr</string>
<key>CFBundleLocalizations</key><array><string>fr</string></array>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppleEventsUsageDescription</key><string>iCleaner demande au Finder de mettre à la Corbeille les fichiers protégés par ton mot de passe.</string>
</dict></plist>
P

if security find-identity -p codesigning | grep -q "$IDENTITE"; then
    codesign --force --timestamp=none -s "$IDENTITE" "$APP"
else
    codesign --force -s - "$APP"
fi
codesign --verify --strict "$APP"
echo "Prêt : $APP"
if [ "${1:-}" = "installer" ]; then
    ditto "$APP" /Applications/iCleaner.app
    # Une seule copie, sinon macOS peut ouvrir celle de dist.
    rm -rf "$APP"
    echo "Installé dans Applications"
fi
