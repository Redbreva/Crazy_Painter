# Crazy Painter on the web

The Mac game, running in a browser: both pictures and sound sets, both stages, the bonus ladder, and keys or controller. The rules,
screens, drawing and sound are the Mac game's own source, compiled to WebAssembly and drawn on a 2D canvas. The Mac draws with
SpriteKit, whose place is taken by a small stand-in. The download is about 3.4 MB, most of it the program and the Hi-Res sprites.

```zsh
./web.sh build                      # puts the site in ~/Developer/Builds/Crazy-Painter-Web/site
./web.sh serve                      # plays it on this Mac
./web.sh test <pictures folder>     # plays it in a hidden, silent copy of Chrome
```

The tools and the page are shared by all the games and are in [BBCGameKit](https://github.com/Redbreva/BBCGameKit/tree/main/Web),
which must be cloned to `~/Developer/BBCGameKit` first. Its README says what else is needed, how to put the site on a web server, and
how the web version differs from the Mac's.

| File | What |
|---|---|
| `game.sh` | The game's name, files, lettering and port, for the shared tools |
| `Export.swift` | Saves the title and every sprite on this Mac, as the game makes them |
| `look.js` | How the sound is played |
| `Join.swift` | Joins the game to the page: what `main.swift`'s window does on the Mac, and what the tests ask |
| `test.mjs` | What the shared test needs to know about the game |

Two things are different here. The game pauses when the page loses the keyboard. And `1` to `0`, `-` and `=` do the same as `F1` to
`F12`, for keyboards and browsers that keep those for themselves, except while you type your initials. `Shift` and `8` still climbs, as `*` did on the BBC.

`Join.swift` can also draw the pictures that the Mac's `--snapshot` saves, and run its `--trace`, in the browser (`test_picture` and
`test_trace`). The trace is the same as the Mac's. The pictures are the same but for the smoothing of edges and lettering.
