# RICO-16 cheatsheet (v0.5)

Full docs: https://rico16.com/learn

## cart

```lua
function _init()   -- once
function _update() -- 60 times a second
function _draw()   -- after _update
```

```fennel
(fn _init [])      ; once
(fn _update [])    ; 60 times a second
(fn _draw [])      ; after _update
```

A cart is Lua or Fennel, not both. `new fennel` or a `.fnl` file makes a Fennel cart.

## graphics

| | |
|---|---|
| `cls([col=0])` | clear the screen |
| `pset(x, y, [col])` / `pget(x, y)` | set / read a pixel |
| `line(x0, y0, x1, y1, [col])` | line |
| `rect(...)` / `rectfill(x0, y0, x1, y1, [col])` | rectangle |
| `circ(...)` / `circfill(x, y, r, [col])` | circle |
| `print(s, [x], [y], [col]) -> x` | text, returns where it ended |
| `camera([x], [y])` | shift everything drawn after it |
| `clip(x, y, w, h)` / `clip()` | only draw inside a box / reset (`cls` resets it too) |

Colours are 0-15, default 7.

## sprites

| | |
|---|---|
| `spr(n, x, y, [flip_x], [flip_y])` | draw sprite 0-511 |
| `sprx(n, cx, cy, [angle], [sx], [sy])` | centred, rotated (turns, 0.25 = 90 deg) and scaled |
| `sset(x, y, [col])` / `sget(x, y)` | sprite sheet pixels (256x512) |
| `sprpal(n, [p]) -> p` | get / set the palette of a sprite |
| `fget(n, [f])` | flags of a sprite (0-255), or flag f (0-7) as true / false |
| `fset(n, [f,] v)` | set all flags, or flag f to true / false |

## palettes

| | |
|---|---|
| `pal(c0, c1)` / `pal()` | draw c0 as c1 / reset |
| `palt(col, transparent)` / `palt()` | transparency / reset (only 0) |
| `palset(p, col, 0xrrggbb)` | change a colour of palette p (snaps to 15-bit) |

Shapes and text use palette 0, sprites use their own.

## map

| | |
|---|---|
| `map(layer, [x], [y])` | draw a layer (0-3), it repeats |
| `mget(layer, cx, cy)` / `mset(layer, cx, cy, n)` | read / write a tile |
| `mapsize(layer, [w], [h]) -> w, h` | layer size, max 128x128 |
| `mode7(layer, x, y, [angle=0], [height=32], [horizon=64])` | Mode 7 floor |
| `mode7line(layer, y, wx, wy, dx, dy)` | one row, for your own effects |

## sound

| | |
|---|---|
| `sfx(n, [ch], [note], [vol=15]) -> ch` | play sfx 0-63 on a voice 0-7 (free one if left out) |
| `sfx(-1, [ch])` | stop one voice / all |
| `echo(delay, [fb], [vol], [fir]) -> delay` | delay 0-15 (16 ms each), fb / vol 0-127, fir 0-2 |
| `voice(v, slot, note, [vol=64], [pan=0]) -> v` | play a sample slot straight on the chip (slot 32 = noise) |
| `voice([v])` | release one voice / all |
| `sslot(n, start, loop, [root=57])` | set sample slot 0-31 (addresses in sound ram) |
| `spoke(addr, v)` / `speek(addr)` | write / read sound ram (64 KB) |

Notes are 0-95, 57 is a-4. Echo is on for sfx that have the echo switch on.

## input

`btn(b, [player])` held, `btnp(b, [player])` just pressed (repeats when held).

| id | button | keyboard |
|---|---|---|
| 0 1 2 3 | left right up down | arrows |
| 4 5 | A B | x z |
| 6 7 | X Y | s a |
| 8 9 | L R | q w |
| 10 | start | enter |
| 11 | select | right shift |

## system

| | |
|---|---|
| `t()` / `time()` | seconds since the cart started |
| `stat(n)` | 0 cpu used this frame (1 = full), 1 fps, 2 lua memory in KB |
| `dset(i, v)` / `dget(i)` | save data, 256 numbers (0-255), kept in `<cart>.sav` |

## shell

`new [lua|fennel]`, `load <cart>`, `run`, `resume`, `save [name]` (`name.png` saves a png cart),
`export [name]`, `import <file.wav|file.brr> [slot]`, `ls`, `cd [folder]`, `cls`, `help`.

## keys

| | |
|---|---|
| esc | shell / editors, stops a running cart |
| F1 F2 F3 F4 | code, sprite, map, sfx editor |
| ctrl+r / ctrl+s | run / save |
| ctrl+z / ctrl+y | undo / redo (code, sprite, map, sfx) |
| ctrl+f | code editor: find, enter = next, esc closes |
| F6 / F8 | screenshot / start-stop a gif |
| z s x d c... q 2 w 3 e... | sfx editor: play notes, shift+z / shift+x octave, space plays |
| tab (running) | try the next screen mode |

## sprite editor

| | |
|---|---|
| 1 2 3 4 | pen, fill, eraser, select |
| [ ] | brush size 1-4 |
| shift+click | line from the last point |
| ctrl+click (fill) | replace a colour |
| right click | pick colour |
| x y | mirror on x / y |
| g | grid |
| wheel, - = | canvas 16 / 32 / 64 |
| h v r | flip h, flip v, rotate (selection or canvas) |
| shift+arrows | wrap-shift 1 px |
| arrows | nudge selection / next sprite |
| ctrl+a c x v, delete | select all, copy, cut, paste, clear |
| r g b < > | edit the picked colour, 0-31 (shift: 4) |
| drag on the sheet | pick a 2x2 / 4x4 block |
