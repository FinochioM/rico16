# Changelog
## 0.8.0
most of this update comes from users feedback, thanks a lot for using rico

new syntax for lua carts, things like `+=` or `-=`.
`if` can be used as a value. it can also be a one line statement.
`continue` added
`add`, `del` and `all` functionalities for lists.
new timers with `after`, `every` and `cancel`
`blend` callback for transparency and lights. `tint` for modifying the whole screen.
`_scan(y)` callback. it runs for every line of the screen, it can be used for gradients or reflections.
`mosaic(n)` callback. it can be used to pixelate the screen
`spr` and `sprx` take new parameters. you can draw bigger blocks of sprites up to 4x4
map tiles have their own flip and palette.
`map` got flags, so you can draw things in front of the player directly from the map
code tabs added, its an early implementation, ctrl+f searches in all tabs
tab key in the console completes the commands
F6 and F8 show a message when they save. F7 saves the screen as the cart label.
fixed a bug on `print` when used without a color
fixed a bug on gifs where it tried using every color in the palette

## 0.7.0
added libretro core to rico.
carts can be played in retroarch (linux, windows and mac)
core opens .r16 and .r16.png carts.

## 0.6.0
macos build for both intel and silicon.
export command now makes games for all 4 platforms
t, time, clip, stat, dset and dget get the right api color


## 0.5.0
added fennel as the second language for RICO.
`new` command now takes an argument for the language.
.fnl files can be loaded as carts.
better colors in the code editor.
`t()`/`time()`, seconds since the cart started.
`clip(x, y, w, h)` to only draw inside a box, calling it without params resets it.
`stat(n)` cpu used, fps and memory in kb.
save data with `dset(i,v)`/`dget(i)` 256 numbers per cart, kept in a .sav file.
F6 takes a screenshot, F8 starts and stop a GIF.
ctrl+f search command in the code editor.
labels on the sfx editor.
fixed rico_is_you error.

## 0.4.3
new layout for sfx editor with sprites, following style of sprite and map editors.

## 0.4.2
export now makes linux, windows and web games from every zip.
the linux and windows zips only exported for their own os before.

## 0.4.1
new look for the sprite editor, buttons and background are sprites now.
preview window is draggable.
flags open in a small window from a button.
rgb sliders instead of clicking each value.
map editor with pen, fill and eraser tools.
tile grid and zoom with the mouse wheel (16, 8 and 4 px tiles).
all map layers show at once, solo button to see only the one you edit.

## 0.4.0
rewrote sprite editor, new layout and features.
canvas shows 16x16 or x2 and x4 (32, 64).
brush sizes from 1 to 4, lines with shift.
mirror drawing.
select tool to move, copy, cut or paste.
flip, rotate and wrap-shift.
8flags per sprite, `fget` and `fset` api functions.
colour editor for changing palettes (basic implementation, will change in the future)

## 0.3.0
sound chip similar to the one on the SNES (8voices, 32khz stereo, 64kb ram)
samples are real brr, 32 sample slots.
echo in sound  ram like the snes
brought back sfx editor, completely rewrote and redesigned.
cart size upgraded from 64KB to 128KB
png carts upgraded to 512x512

## 0.2.0
version number in the window title, shell and command `rico16 --version`
boot screen with a poorly made animation and logo.
escape key stops any cart that's stuck in a loop.
undo & redo on sprite and map editors.
`package.sh web` zips for itch.
select button (full snes pad)

## 0.1
shell.
code, sprite and map editors.
Lua 5.4 support.
.r16 and .r16.png carts.
export to linux, windows and web.