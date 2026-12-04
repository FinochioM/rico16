# RICO-16

A fantasy console from a 16-bit world that never existed. Make tiny games in Lua.

Like PICO-8, but one generation later: SNES-era limits instead of 8-bit ones.
Code, sprites and maps are made in the built-in editors and a cart is one
file you can share (or a png).

Download: (itch link)

## What's in it

- 256x224 screen (also 320x180 and 512x448)
- 16 palettes of 16 colours
- 512 sprites of 16x16, with rotation and scaling
- 4 map layers with scroll, Mode 7 on one of them
- 8-channel synth (the sfx and music editors come back in the next version)
- SNES-style pad, keyboard or gamepad
- Lua 5.4, 16,384 tokens, 64 KB carts
- export a cart as a game for Linux, Windows or the web

## Building

Needs Odin dev-2026-11a.

```
bash scripts/build.sh            # debug, build/debug/rico16
bash scripts/build.sh release
bash scripts/test.sh
bash scripts/package.sh 0.1      # release zip in dist/
```

Linux and Windows (Git Bash). The web player needs emscripten,
see `scripts/build_web.sh`.

## Licence

MIT. The font is Everyday Slight by VEXED.
