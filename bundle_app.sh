#!/bin/zsh
# Builds "Crazy Painter.app" (release) outside iCloud Drive, in
#   ~/Developer/Builds/CrazyPainter/Crazy Painter.app   (CRAZY_PAINTER_BUILD_DIR=<dir> to change it)
# with SwiftPM's build folder beside it.
set -euo pipefail

cd "$(dirname "$0")"
BUILD_DIR="${CRAZY_PAINTER_BUILD_DIR:-$HOME/Developer/Builds/CrazyPainter}"
mkdir -p "$BUILD_DIR"

BUILD_FLAGS=(${=SWIFT_BUILD_FLAGS:-} --scratch-path "$BUILD_DIR/.build")
swift build -c release "${BUILD_FLAGS[@]}"

BIN_DIR="$(swift build -c release --show-bin-path "${BUILD_FLAGS[@]}")"
BIN_PATH="$BIN_DIR/CrazyPainterApp"

if [[ ! -x "$BIN_PATH" ]]; then
    echo "Release binary not found at $BIN_PATH" >&2
    exit 1
fi

APP_NAME="Crazy Painter.app"
VERSION="1.2.0"
BUILD_NUM="4"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cp_bundle.XXXXXX")"
APP="$WORK/$APP_NAME"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN_PATH" "$APP/Contents/MacOS/CrazyPainterApp"
chmod +x "$APP/Contents/MacOS/CrazyPainterApp"

mkdir -p assets
if [[ -d "assets/sprites" ]]; then
    ditto --norsrc --noextattr "assets/sprites" "$APP/Contents/Resources/sprites"
    rm -f "$APP/Contents/Resources/sprites/classic/Monkey.png" \
          "$APP/Contents/Resources/sprites/classic/Native_Set.png" \
          "$APP/Contents/Resources/sprites/Monkey_Hi.png" \
          "$APP/Contents/Resources/sprites/Native_Set_Hi.png"
fi

if [[ -f "assets/AppIcon_artwork.png" && "assets/AppIcon_artwork.png" -nt "assets/AppIcon.png" ]]; then
    swift "$HOME/Developer/BBCGameKit/Tools/reframe_icon.swift" "assets/AppIcon_artwork.png" "assets/AppIcon.png"
elif [[ ! -f "assets/AppIcon.png" || "Sources/CrazyPainterApp/UI/AppIconGenerator.swift" -nt "assets/AppIcon.png" || ( -f "assets/sprites/hires/monkey_front_1.png" && "assets/sprites/hires/monkey_front_1.png" -nt "assets/AppIcon.png" ) ]]; then
    "$BIN_PATH" --icon "assets/AppIcon.png"
fi

if [[ ! -f "assets/AppIcon.icns" || "assets/AppIcon.png" -nt "assets/AppIcon.icns" ]]; then
    ICONSET="$WORK/AppIcon.iconset"
    mkdir -p "$ICONSET"
    for sz in 16 32 128 256 512; do
        sips -s format png -z "$sz" "$sz" "assets/AppIcon.png" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
        sz2=$((sz * 2))
        sips -s format png -z "$sz2" "$sz2" "assets/AppIcon.png" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "assets/AppIcon.icns"
fi
cp "assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>CrazyPainterApp</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>uk.co.redbreva.crazypainter</string>
    <key>CFBundleDisplayName</key>
    <string>Crazy Painter</string>
    <key>CFBundleName</key>
    <string>Crazy Painter</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUM}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.arcade-games</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>BBC Micro classic arcade remake with 2027 Hi-Res &amp; Classic modes.</string>
    <key>GCSupportedGameControllers</key>
    <array>
        <dict>
            <key>ProfileName</key>
            <string>ExtendedGamepad</string>
        </dict>
    </array>
    <key>GCSupportsControllerUserInteraction</key>
    <true/>
</dict>
</plist>
PLIST

printf 'APPL????' > "$APP/Contents/PkgInfo"
xattr -cr "$APP"
codesign --force --deep -s - "$APP"
codesign --verify --deep --strict "$APP"

rm -rf "$BUILD_DIR/$APP_NAME"
ditto --norsrc --noextattr "$APP" "$BUILD_DIR/$APP_NAME"
xattr -dr com.apple.FinderInfo "$BUILD_DIR/$APP_NAME" 2>/dev/null || true
rm -rf "$WORK"

echo "Built $BUILD_DIR/$APP_NAME"
