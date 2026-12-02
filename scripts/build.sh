#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-debug}"
out="build/$mode"
mkdir -p "$out"
os="$(uname -s)"
ext=""; case "$os" in MINGW*|MSYS*|CYGWIN*) ext=".exe";; esac
if [ "$mode" = release ]; then flags="-o:speed -vet"
else flags="-debug -vet"; fi

if ! ls source/console/*.odin >/dev/null 2>&1; then echo "no code yet"; exit 0; fi

case "$os" in
  Linux)
    odin build source/console -out:"$out/rico16" $flags -collection:rico16=source
    # odin links with rpath $ORIGIN, so a libSDL3 next to the binary wins.
    # keep a copy there so exported games can carry it.
    lib="$(ldd "$out/rico16" | awk '/libSDL3/ {print $3}')"
    # (after the first build ldd already finds that copy, so skip it then)
    if [ -f "$lib" ] && [ "$(realpath "$lib")" != "$(realpath "$out")/$(basename "$lib")" ]; then
      cp -L "$lib" "$out/"
    fi
    ;;
  MINGW*|MSYS*|CYGWIN*)
    # no terminal window behind a release build (or an exported game)
    if [ "$mode" = release ]; then flags="$flags -subsystem:windows"; fi
    # the exe's own icon (explorer, shortcuts, pinned taskbar), if there's an icon.ico
    if [ -f assets/icon/icon.ico ]; then
      printf '1 ICON "%s"\n' "$(cygpath -m "$PWD/assets/icon/icon.ico")" > "$out/rico16.rc"
      flags="$flags -resource:$out/rico16.rc"
    fi
    odin build source/console -out:"$out/rico16$ext" $flags -collection:rico16=source
    root="$(odin root)"
    cp "$root/vendor/sdl3/SDL3.dll" "$root/vendor/lua/5.4/windows/lua54.dll" "$out/"
    ;;
  *)
    odin build source/console -out:"$out/rico16$ext" $flags -collection:rico16=source
    ;;
esac
echo "built $out/rico16$ext"
