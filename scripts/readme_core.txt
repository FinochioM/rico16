RICO-16 v{{version}} libretro core
plays RICO-16 carts in RetroArch and other libretro frontends
docs: https://rico16.com/learn

INSTALL
  copy the core for your system into RetroArch's cores folder:
    linux:   rico16_libretro.so
    windows: rico16_libretro.dll
    macos:   rico16_libretro.dylib
  copy rico16_libretro.info into RetroArch's core info folder.
  both folders are listed in RetroArch under Settings > Directory.

PLAY
  Load Core > RICO-16, then Load Content and pick a .r16 or .r16.png cart.
  from a terminal: retroarch -L rico16_libretro.so mygame.r16

.r16.png CARTS
  RetroArch opens every .png in its own image viewer. to play .r16.png
  carts turn off the Built-in Image Viewer in RetroArch's settings
  (builtin_imageviewer_enable = "false" in retroarch.cfg), or save the
  cart as .r16 from the console.

PAD
  the RetroPad is the RICO-16 pad: d-pad, A B X Y, L R, Start, Select.
  up to 4 players.

SAVES
  dset/dget data goes in RetroArch's .srm file for that cart.
  no save states yet.
