RICO-16 v{{version}}
the spiritual successor to PICO-8
docs: https://rico16.com/learn

START
  linux:   ./rico16   (bash install_linux.sh adds it to your app menu)
  windows: rico16.exe
  macos:   open RICO-16.app. the first time macos says it can't check
           it: go to System Settings > Privacy & Security, scroll down
           and click Open Anyway. your carts live in
           ~/Library/Application Support/RICO-16
  ./rico16 --version  prints the version

It boots into a small hello cart. Press esc to go between the
shell and the editors. Type help in the shell to see the commands.

  load carts/spin.r16   load a cart
  run                   run it (esc stops it, even if it's stuck)
  save mygame           save as mygame.r16
  save mygame.r16.png   save as a png with a label
  export mygame         make the game for linux, windows, macos and web

KEYS
  esc                   shell / editors
  F1 F2 F3              code, sprite, map editor
  ctrl+r                run (cmd works too on macos)
  ctrl+s                save
  ctrl+z / ctrl+y       undo / redo (code, sprite, map)

PAD (keyboard or a gamepad)
  arrows                d-pad
  x z                   A B
  s a                   X Y
  q w                   L R
  enter                 start

GPLv3 with a game exception, see LICENSE.txt. games you make
and export are yours, they don't have to be GPL.
Font: Everyday Slight by VEXED.

MACOS GAMES
  a game made with export runs on Intel and Apple Silicon macs. if
  macos says it's damaged, run this once in Terminal:
  xattr -cr mygame.app
