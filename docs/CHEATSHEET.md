# RICO-16 cheatsheet (v0.2)

Full docs: https://rico16.com/learn

## cart

```lua
function _init()   -- once
function _update() -- 60 times a second
function _draw()   -- after _update
```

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

Colours are 0-15, default 7.

## sprites

| | |
|---|---|
| `spr(n, x, y, [flip_x], [flip_y])` | draw sprite 0-511 |
| `sprx(n, cx, cy, [angle], [sx], [sy])` | centred, rotated (turns, 0.25 = 90 deg) and scaled |
| `sset(x, y, [col])` / `sget(x, y)` | sprite sheet pixels (256x512) |
| `sprpal(n, [p]) -> p` | get / set the palette of a sprite |

## palettes

| | |
|---|---|
| `pal(c0, c1)` / `pal()` | draw c0 as c1 / reset |
| `palt(col, transparent)` / `palt()` | transparency / reset (only 0) |
| `palset(p, col, 0xrrggbb)` | change a colour of palette p |

Shapes and text use palette 0, sprites use their own.

## map

| | |
|---|---|
| `map(layer, [x], [y])` | draw a layer (0-3), it repeats |
| `mget(layer, cx, cy)` / `mset(layer, cx, cy, n)` | read / write a tile |
| `mapsize(layer, [w], [h]) -> w, h` | layer size, max 128x128 |
| `mode7(layer, x, y, [angle=0], [height=32], [horizon=64])` | Mode 7 floor |
| `mode7line(layer, y, wx, wy, dx, dy)` | one row, for your own effects |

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

## shell

`new`, `load <cart>`, `run`, `resume`, `save [name]` (`name.png` saves a png cart),
`export [name]`, `ls`, `cd [folder]`, `cls`, `help`.

## keys

| | |
|---|---|
| esc | shell / editors, stops a running cart |
| F1 F2 F3 | code, sprite, map editor |
| ctrl+r / ctrl+s | run / save |
| ctrl+z / ctrl+y | undo / redo (code, sprite, map) |
| tab (running) | try the next screen mode |
