# What BBCGameKit/Web/web.sh needs to know about this game.
NAME='Crazy Painter'                      # the game's title; without the space, the start of its module names
KIND=painted                              # SpriteKit's place is taken by drawing on a 2D canvas
APP_FILES=(Art/BBCPalette UI/BBCFunctionStrip UI/CrazyPainterScene Input/InputManager Audio/SoundEngine)
FONTS=(Menlo-Bold:·)
PORT=8143                                 # where ./web.sh serve puts it on this Mac
# Export.swift draws every sprite and the title on this Mac, with these.
ART=(Art/BBCPalette Art/HiResSpriteAtlas Art/ClassicSpriteAtlas)
take_art() {
  { echo 'import BBCFrame'; echo 'import CoreGraphics'; echo 'func titleLogo() -> CGImage? {'
    sed -n -E -e '/let style = TitleLogo\.Style/p' -e 's/guard let image = (TitleLogo\.image\(.*\)) else .*/return \1/p' "$FROM/UI/CrazyPainterScene.swift"
    echo '}'; } > "$1/TitleLogo.swift"
}
# The two sets of sprites, by the names the scene knows them by, as Export.swift saved them.
take() {
  { echo 'import AppleShims'
    for set in Classic HiRes; do
      echo "final class ${set}SpriteAtlas {"
      sed -n -E -e "s/^    public let (.*): \[SKTexture\]$/    let \1 = sprites(\"$set\/\1\")/p" -e "s/^    public let (.*): SKTexture$/    let \1 = sprites(\"$set\/\1\")[0]/p" "$FROM/Art/${set}SpriteAtlas.swift"
      sed -n '/^    public static func size(for/,/^    }/p' "$FROM/Art/${set}SpriteAtlas.swift"
      echo '}'
    done; } > "$APP/Atlases.swift"
}
