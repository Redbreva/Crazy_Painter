# Crazy Painter — Native macOS Clean-Room Remake

A clean-room native macOS remake of the classic BBC Micro arcade game **Crazy Painter**, built with **Swift**, **SpriteKit**, **AVAudioEngine**, and **GameController**.

> **Clean-Room Notice:** No copyrighted ROM binaries, graphics dumps, or audio samples are used. All game logic, pixel art sprites, and SN76489-style synthesized audio are 100% original implementations modeled from observed gameplay behaviour.

---

## Background & How to Play

*Crazy Painter* was originally written for the BBC Micro by **Adrian Stephens** and published by **Superior Software**. The loading screen sets out the core rules:

- **Objective:** Paint round all the squares on the grid while avoiding the pursuing **tribesmen** (Stage 1) or **teddy-bears** (Stage 2).
- **Power Mode:** Completing all **four corner squares** turns the tables, allowing you to chase and catch the tribesmen or teddy-bears for a limited period of time.
- **Bonus Screen:** Between stages, wait until the monkey aligns above the right path and press `Return` (or `Space` / controller button) to drop down the Amidakuji ladder and collect his bananas.
- **Lives & Jumps:** Each new game begins with **3 lives** (plus **3 Jump charges** per life for brief invulnerability).
- **Original Utility Keys vs. macOS Strip:** On the original BBC Micro, `Escape` quit the game, `P` / `@` paused and resumed, and `S` / `Q` toggled sound on and off. In this macOS remake, those controls live on the clickable BBC function-key strip (`F11` Title / `Cmd+Q` Quit, `F2` Pause, `F3` Sound, `F4` Music) alongside `Esc` to pause/close pages.

---

## Milestone Status

| Milestone | Scope | Status |
|---|---|---|
| **`v0.5`** | Period-accurate BBC Micro MODE 2 baseline: 8-colour primary palette, 16×16 nearest-neighbour sprites, staggered 5-column graph playfield, Stage 1 & Stage 2 rules, Amidakuji Bonus Stage, SN76489-style `AVAudioEngine` synth, 8-slot persistent high scores, BBC 12-key function strip, unit test suite | **Complete (Ready for Review)** |
| **`v1.0`** | Live-toggleable Makeover: multi-voice musical synth arrangement, stereo SFX, Music/SFX volume sliders, high-DPI vector/redraw sprites, paint-trail glow, optional CRT scanlines | Planned (Pending `v0.5` review) |

---

## Architecture

The codebase separates deterministic simulation (`CrazyPainterCore`) from macOS presentation (`CrazyPainterApp`) so all graph mechanics, AI decisions, and stage rules are testable headlessly at 60 Hz.

```text
Crazy Painter/
├── Package.swift
├── run_tests.sh                      # Builds & tests outside iCloud Drive
├── bundle_app.sh                     # Builds signed Crazy Painter.app bundle
├── package_release.sh                # Packages .dmg, .zip, and SHA256SUMS
├── .github/workflows/
│   ├── ci.yml                        # Automated macOS build, tests & --trace check
│   └── release.yml                   # Tag-driven (`v*`) macOS release workflow
├── Sources/
│   ├── CrazyPainterCore/
│   │   ├── Model/                    # BoardGraph, RailMovement, StageRules, AmidakujiLadder, HighScoreStore
│   │   ├── AI/                       # EnemyAI intersection state machine
│   │   └── Engine/                   # GameEngine, GameConfig, GameEvents
│   └── CrazyPainterApp/
│       ├── Art/                      # BBCPalette (8-colour), ClassicSpriteAtlas (PNG loader + 16x16 fallback)
│       ├── Audio/                    # SoundEngine (procedural AVAudioEngine SN76489-style)
│       ├── Input/                    # InputManager (BBC keys, WASD/Arrows, GameController)
│       └── UI/                       # BBCFunctionStrip, CrazyPainterScene, AppIconGenerator
├── assets/
│   └── sprites/
│       └── classic/                  # 17 editable 16x16 RGBA PNG sprites (bundled into Resources/sprites)
└── Tests/
    └── CrazyPainterCoreTests/        # Graph, Stage 2 commitment, Power Mode/Jump, Amidakuji, AI & HighScore tests
```

### Node–Edge–Cell Graph Model

- **Playfield (`800 × 576` world units):** Represented as an explicit planar graph (`GridNode`, `GridEdge`, `GridCell`) supporting staggered 5-column horizontal rungs (`T-junctions`) and uniform horizontal/vertical traversal speed.
- **Stage 1 (Monkey vs. Tribesmen):** All rails are drawn solid magenta and covered with collectible cyan objects (beads). Passing over objects collects them; clearing all objects around a cell fills it solid blue.
- **Stage 2 (Paint Roller vs. Teddy Bears):** Every cell displays a bonus value (`100`–`700`). Collecting an object on an unfilled rectangle commits the player (`committedCandidates`) to that rectangle (highlighted in yellow) until all its objects are collected and it fills solid red.
- **Power Mode & Jump:** Filling all **four corner cells** turns enemies vulnerable (flashing white/red) for a limited timer. Each life grants **3 Jump charges (`***`)** for brief cyan invulnerability.
- **Bonus Stage:** 5-lane vertical **Amidakuji** ladder with randomized non-overlapping rungs; dropping into the banana lane awards **1,000 points**.

---

## Controls

| Action | BBC Micro Default | Modern Keyboard | GameController |
|---|---|---|---|
| Move Left / Right | `Z` / `X` | `←` / `→` or `A` / `D` | D-Pad / Left Stick |
| Move Up / Down | `*` / `?` (or `'` / `/`) | `↑` / `↓` or `W` / `S` | D-Pad / Left Stick |
| Jump / Bonus Drop | `Shift` (tap) / `Return` | `Space` / `Return` | `A` / `B` / `X` / `Y` |
| Pause / Resume | `F2` / `F1` | `F2` / `F1` / `Esc` | `Menu` |

### BBC Function-Key Strip (`F1`–`F12`)

- **F1:** Play / Resume &nbsp;·&nbsp; **F2:** Pause &nbsp;·&nbsp; **F3:** SFX On/Off &nbsp;·&nbsp; **F4:** Music On/Off
- **F5:** High Scores (Top 8) &nbsp;·&nbsp; **F6:** Controls &nbsp;·&nbsp; **F7:** Rules &nbsp;·&nbsp; **F8:** Input Mode (`KEYS+PAD` / `KEYS`)
- **F9:** Restart &nbsp;·&nbsp; **F10:** Full Screen &nbsp;·&nbsp; **F11:** Return to Title &nbsp;·&nbsp; **F12:** Display (`BBC v0.5` — live toggle in `v1.0`)

---

## Build & Test Instructions

Builds default to `~/Developer/Builds/CrazyPainter/` to avoid iCloud Drive extended attributes (`xattr`) and sync conflicts. Override with `CRAZY_PAINTER_BUILD_DIR=<path>`.

```bash
# Run unit tests
./run_tests.sh

# Build signed macOS application bundle (Crazy Painter.app)
./bundle_app.sh

# Run deterministic headless 60 Hz simulation check
"$HOME/Developer/Builds/CrazyPainter/Crazy Painter.app/Contents/MacOS/CrazyPainterApp" --trace
```
