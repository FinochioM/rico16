# Changelog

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