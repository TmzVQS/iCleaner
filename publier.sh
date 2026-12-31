#!/bin/bash
# Publie la version inscrite dans construire.sh : ./publier.sh notes.md
set -euo pipefail
cd "$(dirname "$0")"
NOTES="${1:?usage : ./publier.sh notes.md}"
VERSION="$(sed -n 's/^VERSION="\(.*\)"/\1/p' construire.sh)"
TAG="v$VERSION"
NOREPLY="309474935+TmzVQS@users.noreply.github.com"
APP="dist/iCleaner.app"

[ -z "$(git status --porcelain)" ] || { echo "✗ Des modifications ne sont pas committées."; exit 1; }
! git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || { echo "✗ $TAG existe déjà : change VERSION dans construire.sh."; exit 1; }
[ -z "$(git log --format='%ae%n%ce' | grep -vxF "$NOREPLY" || true)" ] || { echo "✗ Un commit n'utilise pas l'adresse noreply."; exit 1; }

swift test
./construire.sh
SIGNATURE="$(codesign -dvv "$APP" 2>&1)"
[[ "$SIGNATURE" == *"Authority="* ]] || { echo "✗ App signée ad hoc."; exit 1; }
! LC_ALL=C grep -qaE "/Users/|$USER" "$APP/Contents/MacOS/iCleaner" || { echo "✗ L'app contient des chemins de ce Mac."; exit 1; }

T="$(mktemp -d)"
ZIP="$T/iCleaner-$VERSION-macOS-arm64.zip"
ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIP"
git tag "$TAG"
git push -q origin main "$TAG"
gh release create "$TAG" -R TmzVQS/iCleaner --title "iCleaner $VERSION" --notes-file "$NOTES" --latest "$ZIP"
