#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-debug}"
target="${2:-}"
out="build/$mode"
os="$(uname -s)"
ext=""; case "$os" in MINGW*|MSYS*|CYGWIN*) ext=".exe";; esac
if [ "$mode" = release ]; then flags="-o:speed -vet"
else flags="-debug -vet"; fi

if ! ls source/console/*.odin >/dev/null 2>&1; then echo "no code yet"; exit 0; fi

if [ "$target" = windows ] && [ "$os" = Linux ]; then
  out="build/$mode-windows"
  mkdir -p "$out"
  sdk="${WINSDK:-$HOME/xwin}"
  for tool in lld-link llvm-rc; do
    if ! command -v "$tool" >/dev/null; then echo "need $tool (sudo apt install lld llvm)"; exit 1; fi
  done
  if [ ! -d "$sdk/crt/lib/x86_64" ] || [ ! -d "$sdk/sdk/lib/um/x86_64" ]; then
    echo "no Windows SDK in $sdk (xwin --accept-license splat --output $sdk)"; exit 1
  fi
  libs="$PWD/build/winsdk"
  if [ ! -d "$libs" ]; then
    for d in crt/lib/x86_64 sdk/lib/um/x86_64 sdk/lib/ucrt/x86_64; do
      mkdir -p "$libs/$d"
      find "$sdk/$d" -maxdepth 1 -xtype f -exec ln -sf -t "$libs/$d" {} +
    done
  fi
  link="/LIBPATH:$libs/crt/lib/x86_64 /LIBPATH:$libs/sdk/lib/um/x86_64 /LIBPATH:$libs/sdk/lib/ucrt/x86_64"
  if [ "$mode" = release ]; then link="$link /subsystem:windows"; fi
  if [ -f assets/icon/icon.ico ]; then
    printf '1 ICON "%s"\n' "$PWD/assets/icon/icon.ico" > "$out/rico16.rc"
    llvm-rc -no-preprocess /fo "$out/rico16.res" "$out/rico16.rc"
    link="$link $PWD/$out/rico16.res"
  fi
  odin build source/console -target:windows_amd64 -linker:lld -windows-sdk-root:"$libs" \
    -extra-linker-flags:"$link" -out:"$out/rico16.exe" $flags -collection:rico16=source
  root="$(odin root)"
  cp "$root/vendor/sdl3/SDL3.dll" "$root/vendor/lua/5.4/windows/lua54.dll" "$out/"
  echo "built $out/rico16.exe"
  exit 0
fi

if [ "$target" = macos ] && [ "$os" = Linux ]; then
  out="build/$mode-macos"
  mkdir -p "$out"
  deps="${MACDEPS:-$HOME/macdeps}"
  zig="${ZIG:-$(command -v zig || echo "$HOME/zig/zig")}"
  sign="${RCODESIGN:-$(command -v rcodesign || echo "$HOME/rcodesign/rcodesign")}"
  if [ ! -x "$zig" ]; then echo "need zig in $zig"; exit 1; fi
  if [ ! -x "$sign" ]; then echo "need rcodesign in $sign"; exit 1; fi
  lipo="$(command -v llvm-lipo || ls /usr/lib/llvm-*/bin/llvm-lipo 2>/dev/null | tail -1)"
  if [ -z "$lipo" ]; then echo "need llvm-lipo (sudo apt install llvm)"; exit 1; fi
  for f in SDL3.framework/Versions/A/SDL3 lua-aarch64/liblua54.a lua-x86_64/liblua54.a; do
    if [ ! -f "$deps/$f" ]; then echo "missing $deps/$f"; exit 1; fi
  done
  for pair in "aarch64 arm64" "x86_64 amd64"; do
    set -- $pair
    odin build source/console -target:darwin_$2 -build-mode:obj $flags -collection:rico16=source -out:"$out/rico16-$2.o"
    "$zig" cc -target $1-macos.11.0 "$out/rico16-$2.o" "$deps/lua-$1/liblua54.a" -F"$deps" -framework SDL3 \
      -Wl,-rpath,@executable_path/../Frameworks -Wl,-headerpad_max_install_names -o "$out/rico16-$2"
  done
  "$lipo" -create "$out/rico16-arm64" "$out/rico16-amd64" -output "$out/rico16"
  "$sign" sign "$out/rico16" >/dev/null
  cp "$deps/SDL3.framework/Versions/A/SDL3" "$out/"
  rm -rf "$out/SDL3.framework"
  cp -a "$deps/SDL3.framework" "$out/"
  rm -rf "$out/SDL3.framework/Headers" "$out/SDL3.framework/Versions/A/Headers"
  if [ -f assets/icon/icon_256.png ] && command -v png2icns >/dev/null; then
    png2icns "$out/rico16.icns" assets/icon/icon_256.png >/dev/null
  fi
  echo "built $out/rico16"
  exit 0
fi

mkdir -p "$out"
case "$os" in
  Linux)
    odin build source/console -out:"$out/rico16" $flags -collection:rico16=source
    lib="$(ldd "$out/rico16" | awk '/libSDL3/ {print $3}')"
    if [ -f "$lib" ] && [ "$(realpath "$lib")" != "$(realpath "$out")/$(basename "$lib")" ]; then
      cp -L "$lib" "$out/"
    fi
    ;;
  MINGW*|MSYS*|CYGWIN*)
    if [ "$mode" = release ]; then flags="$flags -subsystem:windows"; fi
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
