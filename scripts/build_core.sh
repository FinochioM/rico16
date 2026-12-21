#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-debug}"
out="build/$mode"
lua="build/lua-pic"
LUA_VERSION=5.4.9
mkdir -p "$out" "$lua"

if [ ! -f "$lua/liblua.a" ]; then
  curl -sL "https://www.lua.org/ftp/lua-$LUA_VERSION.tar.gz" | tar xz -C "$lua"
  for f in "$lua/lua-$LUA_VERSION"/src/*.c; do
    case "$f" in */lua.c|*/luac.c) continue;; esac
    cc -c -O2 -fPIC -DLUA_USE_LINUX "$f" -o "$lua/$(basename "${f%.c}").o"
  done
  ar rcs "$lua/liblua.a" "$lua"/*.o
fi

if [ "$mode" = release ]; then flags="-o:speed -vet"; else flags="-debug -vet"; fi

odin build source/libretro -build-mode:obj -use-single-module -reloc-mode:pic -no-entry-point $flags \
  -collection:rico16=source -out:"$out/rico16_libretro.o"

cc -shared -o "$out/rico16_libretro.so" "$out/rico16_libretro.o" "$lua/liblua.a" -lm -Wl,--exclude-libs,ALL
rm "$out/rico16_libretro.o"
echo "built $out/rico16_libretro.so"
