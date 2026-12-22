#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-debug}"
target="${2:-linux}"
LUA_VERSION=5.4.9
if [ "$mode" = release ]; then flags="-o:speed -vet"; else flags="-debug -vet"; fi

lua_src() {
  if [ ! -d "build/lua-src/lua-$LUA_VERSION" ]; then
    mkdir -p build/lua-src
    curl -sL "https://www.lua.org/ftp/lua-$LUA_VERSION.tar.gz" | tar xz -C build/lua-src
  fi
}

lua_lib() {
  dir="$1"; shift
  if [ ! -f "$dir/liblua.a" ]; then
    lua_src
    mkdir -p "$dir"
    for f in "build/lua-src/lua-$LUA_VERSION"/src/*.c; do
      case "$f" in */lua.c|*/luac.c) continue;; esac
      "$@" -c -O2 "$f" -o "$dir/$(basename "${f%.c}").o"
    done
    ar rcs "$dir/liblua.a" "$dir"/*.o
  fi
}

case "$target" in
  linux)
    out="build/$mode"
    mkdir -p "$out"
    lua_lib build/lua-pic cc -fPIC -DLUA_USE_LINUX
    odin build source/libretro -build-mode:obj -use-single-module -reloc-mode:pic -no-entry-point $flags \
      -collection:rico16=source -out:"$out/rico16_libretro.o"
    cc -shared -o "$out/rico16_libretro.so" "$out/rico16_libretro.o" build/lua-pic/liblua.a -lm -Wl,--exclude-libs,ALL
    rm "$out/rico16_libretro.o"
    echo "built $out/rico16_libretro.so"
    ;;
  windows)
    out="build/$mode-windows"
    mkdir -p "$out"
    zig="${ZIG:-$(command -v zig || echo "$HOME/zig/zig")}"
    if [ ! -x "$zig" ]; then echo "need zig in $zig"; exit 1; fi
    lua_lib build/lua-win "$zig" cc -target x86_64-windows-gnu
    printf 'int _fltused = 0;\n' > "$out/fltused.c"
    "$zig" cc -target x86_64-windows-gnu -c "$out/fltused.c" -o "$out/fltused.o"
    odin build source/libretro -target:windows_amd64 -build-mode:obj -use-single-module -no-entry-point $flags \
      -collection:rico16=source -out:"$out/rico16_libretro.o"
    "$zig" cc -target x86_64-windows-gnu -shared -o "$out/rico16_libretro.dll" \
      "$out/rico16_libretro.o" "$out/fltused.o" build/lua-win/liblua.a -lbcrypt
    rm -f "$out/rico16_libretro.o" "$out/fltused.c" "$out/fltused.o" "$out/rico16_libretro.lib" "$out/rico16_libretro.pdb"
    echo "built $out/rico16_libretro.dll"
    ;;
  macos)
    out="build/$mode-macos"
    mkdir -p "$out"
    deps="${MACDEPS:-$HOME/macdeps}"
    zig="${ZIG:-$(command -v zig || echo "$HOME/zig/zig")}"
    sign="${RCODESIGN:-$(command -v rcodesign || echo "$HOME/rcodesign/rcodesign")}"
    lipo="$(command -v llvm-lipo || ls /usr/lib/llvm-*/bin/llvm-lipo 2>/dev/null | tail -1)"
    if [ ! -x "$zig" ]; then echo "need zig in $zig"; exit 1; fi
    if [ ! -x "$sign" ]; then echo "need rcodesign in $sign"; exit 1; fi
    if [ -z "$lipo" ]; then echo "need llvm-lipo (sudo apt install llvm)"; exit 1; fi
    for pair in "aarch64 arm64" "x86_64 amd64"; do
      set -- $pair
      if [ ! -f "$deps/lua-$1/liblua54.a" ]; then echo "missing $deps/lua-$1/liblua54.a"; exit 1; fi
      odin build source/libretro -target:darwin_$2 -build-mode:obj -use-single-module -no-entry-point $flags \
        -collection:rico16=source -out:"$out/rico16_libretro-$2.o"
      "$zig" cc -target $1-macos.11.0 -shared "$out/rico16_libretro-$2.o" "$deps/lua-$1/liblua54.a" \
        -Wl,-headerpad_max_install_names -o "$out/rico16_libretro-$2.dylib"
    done
    "$lipo" -create "$out/rico16_libretro-arm64.dylib" "$out/rico16_libretro-amd64.dylib" -output "$out/rico16_libretro.dylib"
    rm "$out"/rico16_libretro-*.o "$out"/rico16_libretro-*.dylib
    "$sign" sign "$out/rico16_libretro.dylib" >/dev/null
    echo "built $out/rico16_libretro.dylib"
    ;;
  *)
    echo "usage: bash scripts/build_core.sh [debug|release] [linux|windows|macos]"; exit 1
    ;;
esac
