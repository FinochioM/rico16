RICO-16 v{{version}}
the spiritual successor to PICO-8
docs: https://rico16.com/learn

START
  linux:   ./rico16   (bash install_linux.sh adds it to your app menu)
  windows: rico16.exe
  ./rico16 --version  prints the version

It boots into a small hello cart. Press esc to go between the
shell and the editors. Type help in the shell to see the commands.

  load carts/spin.r16   load a cart
  run                   run it (esc stops it, even if it's stuck)
  save mygame           save as mygame.r16
  save mygame.r16.png   save as a png with a label
  export mygame         make a standalone game for this computer

KEYS
  esc                   shell / editors
  F1 F2 F3              code, sprite, map editor
  ctrl+r                run
  ctrl+s                save
  ctrl+z / ctrl+y       undo / redo (code, sprite, map)

PAD (keyboard or a gamepad)
  arrows                d-pad
  x z                   A B
  s a                   X Y
  q w                   L R
  enter                 start

MIT licence, see LICENSE.txt.
Font: Everyday Slight by VEXED.
