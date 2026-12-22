# RICO-16

the spiritual successor to PICO-8

![RICO-16: boot, code editor, sprite editor and a cart running](docs/rico16.gif)

**Join the official discord server https://discord.gg/gXxVcwq9xd**

RICO-16 is a 16bit fantasy console that aims to be the spiritual successor to PICO-8.

- Download: https://efematt.itch.io/rico16 (Linux, Windows and macOS)
- RetroArch: https://github.com/FinochioM/rico16/releases
- Docs: https://rico16.com/learn
- Cheatsheet: https://rico16.com/cheatsheet (or [docs/CHEATSHEET.md](docs/CHEATSHEET.md))

## Spec

| | |
|---|---|
| Display | 256x224, also 320x180 and 512x448 |
| Colours | 16 palettes of 16 colours from 15-bit RGB, every sprite picks one |
| Sprites | 512 of 16x16, flip, rotate and scale, 8 flags each |
| Map | 4 layers up to 128x128 tiles, scroll, Mode 7 |
| Sound | SNES-style chip: 8 voices, 64 KB sound RAM, BRR samples, ADSR, echo |
| Input | 4 SNES-style pads: d-pad, A B X Y, L R, start, select |
| Code | Lua 5.4 or Fennel, 16,384 tokens |
| Cart | 128 KB (64 KB + 64 KB sound), as text (`.r16`) or png (`.r16.png`) |
| Save data | 256 numbers per cart |
| Export | Linux, Windows, macOS, web |
| RetroArch | libretro core for Linux, Windows and macOS |

## Quick start

Run `rico16`. It boots into the shell with a hello cart loaded.

```
run            run it, arrows move the sprite, esc stops it
new lua|fennel     start a new cart with a selected language
esc            open the editors (F1 code, F2 sprites, F3 map, F4 sfx)
ctrl+r         run from the editors
save mygame    save as mygame.r16
export mygame  make a standalone game

F6             take a screenshot
F8             start and stop a GIF
```

Example cart:

Lua:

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

Fennel:

```fennel
(var x 120)
(var y 100)

(fn _update []
  (when (btn 0) (set x (- x 1)))
  (when (btn 1) (set x (+ x 1))))

(fn _draw []
  (cls 4)
  (print "hello rico" 106 80 1)
  (spr 0 x y))
```

You can also write carts in your own editor: `load` a `.lua`, `.fnl` or `.r16` file and
every time you save it there, RICO-16 reloads it. `rico16 mygame.r16` loads and
runs a cart straight away.

Keyboard pad: arrows, `x` `z` = A B, `s` `a` = X Y, `q` `w` = L R, `enter` = start, `right shift` = select.

## Building

Needs Odin dev-2026-11a (SDL3 and Lua 5.4 come with it).

```
bash scripts/build.sh
bash scripts/build.sh release
bash scripts/test.sh
bash scripts/build.sh release windows
bash scripts/build.sh release macos
bash scripts/build_core.sh release
bash scripts/package.sh
```

Code layout: `source/rico` is the console itself (memory, drawing, sprites,
maps, sound chip), `source/luabind` the Lua API, `source/editors` the editors,
`source/console` the shell and main loop, `source/backend_sdl3` the window
and input, `source/libretro` the RetroArch core.

## Licence

GPLv3 with a game exception, see LICENSE. Your carts and the games you
export are yours.