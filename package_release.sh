#!/bin/zsh
# Builds Crazy Painter.app and packages it for release:
#   ~/Developer/Builds/CrazyPainter/dist/CrazyPainter-v<version>-macOS-arm64.dmg, .zip and SHA256SUMS-v<version>.txt
# Usage: ./package_release.sh 0.5
set -euo pipefail

cd "$(dirname "$0")"
VERSION="${1:-1.2}"
NAME="CrazyPainter-v${VERSION}-macOS-arm64"
BUILD_DIR="${CRAZY_PAINTER_BUILD_DIR:-$HOME/Developer/Builds/CrazyPainter}"
DIST="$BUILD_DIR/dist"
APP="$BUILD_DIR/Crazy Painter.app"

./bundle_app.sh
# Rebuild the guide where the shared builder is installed; GitHub uses the PDF in the repository
if [[ -f "$HOME/Developer/BBCGameKit/Tools/build_guide.py" ]]; then
    python3 docs/guide/build_guide.py
fi

mkdir -p "$DIST"
rm -f "$DIST/${NAME}.zip" "$DIST/${NAME}.dmg" "$DIST/SHA256SUMS-v${VERSION}.txt"

STAGE="$(mktemp -d)"
mkdir -p "$STAGE/$NAME"
ditto --norsrc --noextattr "$APP" "$STAGE/$NAME/Crazy Painter.app"
cp "README.md" "$STAGE/$NAME/"
if [[ -f "CrazyPainter_UserGuide.pdf" ]]; then
    cp "CrazyPainter_UserGuide.pdf" "$STAGE/$NAME/"
fi
(cd "$STAGE" && ditto -c -k --norsrc --noextattr --keepParent "$NAME" "$DIST/${NAME}.zip")
ln -s /Applications "$STAGE/$NAME/Applications"
hdiutil create -volname "Crazy Painter ${VERSION}" -srcfolder "$STAGE/$NAME" -ov -format UDZO -fs HFS+ "$DIST/${NAME}.dmg" >/dev/null
rm -rf "$STAGE"

(cd "$DIST" && shasum -a 256 "${NAME}.dmg" "${NAME}.zip" > "SHA256SUMS-v${VERSION}.txt")
ls -l "$DIST"
cat "$DIST/SHA256SUMS-v${VERSION}.txt"
