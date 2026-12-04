# RICO-16

The spiritual successor to PICO-8

RICO-16 is a fantasy console. It's like the SNES was for the NES: PICO-8's idea,
one generation later. You write games in Lua 5.4, make the sprites and maps in
the built-in editors and save everything as one cart file (or a png).

- Download: https://efematt.itch.io/rico16 (Linux and Windows)
- Docs: https://rico16.com/learn
- Cheatsheet: https://rico16.com/cheatsheet (or [docs/CHEATSHEET.md](docs/CHEATSHEET.md))

## Spec

| | |
|---|---|
| Display | 256x224, also 320x180 and 512x448 |
| Colours | 16 palettes of 16 colours, every sprite picks one |
| Sprites | 512 of 16x16, flip, rotate and scale |
| Map | 4 layers up to 128x128 tiles, scroll, Mode 7 |
| Input | 4 SNES-style pads: d-pad, A B X Y, L R, start |
| Code | Lua 5.4, 16,384 tokens |
| Cart | 64 KB, as text (`.r16`) or png (`.r16.png`) |
| Export | Linux, Windows, web |

_**NOTE**: The sfx and music editors are still W.I.P_

## Quick start

Run `rico16`. It boots into the shell with a hello cart loaded.

```
run            run it, arrows move the sprite, esc stops it
esc            open the editors (F1 code, F2 sprites, F3 map)
ctrl+r         run from the editors
save mygame    save as mygame.r16
export mygame  make a standalone game
```

A cart looks like this:

```lua
function _init()
  x = 120
  y = 100
end

function _update()
  if btn(0) then x = x - 1 end
  if btn(1) then x = x + 1 end
end

function _draw()
  cls(4)
  print("hello rico", 106, 80, 1)
  spr(0, x, y)
end
```

You can also write carts in your own editor: `load` a `.lua` or `.r16` file and
every time you save it there, RICO-16 reloads it. `rico16 mygame.r16` loads and
runs a cart straight away.

Keyboard pad: arrows, `x` `z` = A B, `s` `a` = X Y, `q` `w` = L R, `enter` = start.

## Building

Needs Odin dev-2026-11a (SDL3 and Lua 5.4 come with it).

```
bash scripts/build.sh            # debug, build/debug/rico16
bash scripts/build.sh release
bash scripts/test.sh
bash scripts/package.sh 0.1      # release zip in dist/
```

Linux and Windows. The web player needs emscripten 7.0.1, see
`scripts/build_web.sh`.

Code layout: `source/rico` is the console itself (memory, drawing, sprites,
maps, synth), `source/luabind` the Lua API, `source/editors` the editors,
`source/console` the shell and main loop, `source/backend_sdl3` the window,
input and audio.

## Licence

MIT. The font is Everyday Slight by VEXED.
