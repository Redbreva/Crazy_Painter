# Crazy Painter (for macOS and the web) — A Clean-Room Remake

A clean-room remake of the classic BBC Micro arcade game **Crazy Painter**, written in **Swift**. There are two versions, made from the same source:

- **macOS:** a native Mac app, ready to [download](https://github.com/Redbreva/Crazy_Painter/releases/latest). It is built with **SpriteKit**, **AVAudioEngine**, and **`BBCGameKit`** (`BBCController` + `BBCIconMask`).
- **Web:** the same game in a browser, on a Mac, Windows or Linux computer. You build it yourself: see [Web/README.md](Web/README.md).

> **Clean-Room Notice:** No copyrighted ROM binaries, graphics dumps, or audio samples are used. All game logic, classic pixel art sprites, procedural Hi-Res placeholders, and dual-mode stereo audio are 100% original implementations modeled from observed gameplay behaviour.

---

## Background & How to Play

*Crazy Painter* was originally written for the BBC Micro by **Adrian Stephens** and published by **Superior Software**:

- **Stage 1 (Monkey vs. Tribesmen):** Paint round every rectangle on the staggered grid by collecting the glowing beads on the rails while avoiding the patrolling tribesmen.
- **Stage 2 (Paint Roller vs. Teddy Bears):** Each rectangle displays its bonus (`100`–`700` points). Starting a rectangle highlights it in yellow — finish it to fill it red and claim the bonus before starting another.
- **Power Mode & Jumps:** Completing all **four corner squares** turns the enemies vulnerable so you can chase and catch them. Each life grants **3 Jump charges**: a jump leaps clear over an enemy, and nothing can catch you until you land.
- **Amidakuji Bonus Stage:** Between stages, drop down the 5-lane bamboo ladder to land on the bananas for **1,000 bonus points**.
- **User Guide:** See [`CrazyPainter_UserGuide.pdf`](CrazyPainter_UserGuide.pdf) for the full illustrated player guide.

---

## What's New in v1.4

- **Controller rumble**, with `F8` on `JOYSTICK`: when you fill a rectangle, when power mode starts, when you catch an enemy, when you clear a stage and when you lose a life.

The game plays exactly as before.

## What Was New in v1.3

- **Start with the controller**: `A` / `Cross` or `Menu` / `Options` starts a game from the title page and chooses the controller, whatever `F8` says. Before, only a key could start one.
- **Enter your name with the controller**: up and down change the letter, `A` / `Cross` goes on to the next, `B` / `Circle` goes back and `Menu` / `Options` finishes.

## What Was New in v1.2

- **The jump is a real jump**: the monkey now leaps clear over an enemy and lands on the other side. Nothing can catch him until he is down, and he stays up a little longer if there is an enemy beneath him.
- **Matched music**: the Hi-Res and BBC Micro music now play at about the same loudness, so `F12` no longer makes a sudden jump in volume.
- **A new title page**, like the other games in the series: the title, how to start and the best three scores, over a game that plays itself.

## What Was New in v1.1

- **The game starts in the BBC Micro picture the first time** you play, in place of Hi-Res. After that it starts in whichever you last chose with `F12`, as before; a choice you have already saved is kept.

The game is unchanged.

## Milestone Status

| Milestone | Scope | Status |
|---|---|---|
| **`v0.5`** | Period-accurate BBC Micro MODE 2 baseline: 8-colour primary palette, 16×16 nearest-neighbour sprites, staggered 5-column graph playfield, Stage 1 & Stage 2 rules, Amidakuji Bonus Stage, SN76489-style synth, 8-slot persistent high scores, BBC 12-key strip, 18 core tests | **Complete** |
| **`v1.0`** | **Live `F12` 2027 Hi-Res / 1983 BBC Micro Edition:** 16 extracted transparent Hi-Res Stage 1 sprites (`Monkey_Hi.png` & `Native_Set_Hi.png`), shaded CoreGraphics procedural Stage 2/Bonus placeholders (disk-first for drop-in replacement), glossy beveled tiles & glowing rails, paint-burst VFX, lock-free stereo dual-mode audio (warm marimba/bass/conga with zero square waves in Hi-Res), full-bleed `BBCIconMask` AppIcon, `--snapshot` capture, illustrated A4 PDF User Guide | **Complete (Ready for Review)** |

---

## Architecture

The codebase separates deterministic simulation (`CrazyPainterCore`) from macOS presentation (`CrazyPainterApp`) so all graph mechanics, AI decisions, and stage rules are testable headlessly at 60 Hz.

```text
Crazy Painter/
├── Package.swift                      # BBCGameKit 1.4.0 (BBCController + BBCIconMask)
├── run_tests.sh                       # Builds & tests outside iCloud Drive
├── bundle_app.sh                      # Builds signed Crazy Painter.app bundle
├── package_release.sh                 # Packages .dmg, .zip, PDF guide, and SHA256SUMS
├── CrazyPainter_UserGuide.pdf         # Illustrated A4 player guide
├── tools/
│   └── extract_hires_sheets.py        # Extracts 16 RGBA Stage 1 sprites from sheets
├── docs/
│   ├── 01_title_hires.png ... 07_paused.png
│   └── guide/CrazyPainter_UserGuide.md
├── Sources/
│   ├── CrazyPainterCore/              # BoardGraph, RailMovement, StageRules, AmidakujiLadder, EnemyAI, GameEngine
│   └── CrazyPainterApp/
│       ├── Art/                       # BBCPalette, ClassicSpriteAtlas, HiResSpriteAtlas
│       ├── Audio/                     # SoundEngine (lock-free dual-mode stereo AVAudioEngine)
│       ├── Input/                     # InputManager (BBC keys, WASD/Arrows, BBCController)
│       └── UI/                        # BBCFunctionStrip, CrazyPainterScene, AppIconGenerator
├── assets/
│   └── sprites/
│       ├── classic/                   # 17 16x16 BBC MODE 2 RGBA PNG sprites
│       └── hires/                     # 16 extracted Stage 1 Hi-Res PNGs (+ drop-in slots for roller/teddy/bananas)
├── Tests/CrazyPainterCoreTests/       # 20 headless unit tests
└── Web/                               # The web version
```

---

## Controls

| Action | BBC Micro Default | Modern Keyboard | GameController |
|---|---|---|---|
| Move Left / Right | `Z` / `X` | `←` / `→` or `A` / `D` | D-Pad / Left Stick |
| Move Up / Down | `*` / `?` (or `'` / `/`) | `↑` / `↓` or `W` / `S` | D-Pad / Left Stick |
| Jump / Bonus Drop | `Shift` (tap) / `Return` | `Space` / `Return` | `A` / `B` / `X` / `Y` |
| Start a game | `Return` | `Space` / `Return` / `F1` | `A` / `Menu` |
| Pause / Resume | `F2` / `F1` | `F2` / `F1` / `Esc` | `Menu` |
| Name for the high scores | — | Type it, `Return` to finish | Up / Down, `A` next, `B` back, `Menu` to finish |
| Switch Hi-Res / BBC | `F12` | `F12` | — |

The controller rumbles, if it can, when you fill a rectangle, when power mode starts, when you catch an enemy, when you clear a stage and when you lose a life. It does so only while `F8` is on `JOYSTICK`.

### BBC Function-Key Strip (`F1`–`F12`)

- **F1:** Play / Resume &nbsp;·&nbsp; **F2:** Pause &nbsp;·&nbsp; **F3:** Sound FX On/Off &nbsp;·&nbsp; **F4:** Music On/Off
- **F5:** High Scores (Top 8) &nbsp;·&nbsp; **F6:** Controls &nbsp;·&nbsp; **F7:** Rules &nbsp;·&nbsp; **F8:** Input Mode (`KEYS` / `JOYSTICK`)
- **F9:** Restart &nbsp;·&nbsp; **F10:** Full Screen &nbsp;·&nbsp; **F11:** End Game / Title &nbsp;·&nbsp; **F12:** Hi-Res (`ON` / `BBC`)

---

## Build, Test & Snapshot Instructions

Builds default to `~/Developer/Builds/CrazyPainter/` to avoid iCloud Drive sync conflicts. Override with `CRAZY_PAINTER_BUILD_DIR=<path>`.

```bash
# Run unit tests
./run_tests.sh

# Build signed macOS application bundle (Crazy Painter.app)
./bundle_app.sh

# Run deterministic headless 60 Hz simulation check
"$HOME/Developer/Builds/CrazyPainter/Crazy Painter.app/Contents/MacOS/CrazyPainterApp" --trace

# Capture automated 1024x832 verification screenshots
"$HOME/Developer/Builds/CrazyPainter/Crazy Painter.app/Contents/MacOS/CrazyPainterApp" --snapshot docs

# Rebuild the illustrated A4 PDF User Guide
python3 "$HOME/Developer/BBCGameKit/Tools/build_guide.py" docs/guide
```

### The web version

`Web` builds the same game for a web browser, from the same source: see [Web/README.md](Web/README.md). It is not part of the Mac downloads, and the Mac app doesn't need it.
