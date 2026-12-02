#!/usr/bin/env bash
# the web player: needs emscripten's emcc on the PATH (source emsdk_env.sh)
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-debug}"
out="build/$mode/web"
lua="build/lua-web"
LUA_VERSION=5.4.9
mkdir -p "$out" "$lua"

if ! command -v emcc >/dev/null; then
  echo "emcc not found, run: source ~/emsdk/emsdk_env.sh"; exit 1
fi

# lua for wasm, built once. three calls get new names so
# source/luabind/numbers.odin can use them with 64-bit numbers.
if [ ! -f "$lua/liblua.a" ]; then
  curl -sL "https://www.lua.org/ftp/lua-$LUA_VERSION.tar.gz" | tar xz -C "$lua"
  for f in "$lua/lua-$LUA_VERSION"/src/*.c; do
    case "$f" in */lua.c|*/luac.c) continue;; esac
    emcc -c -O2 -DluaL_checknumber=rico_checknumber -DluaL_optnumber=rico_optnumber \
      -Dlua_pushinteger=rico_pushinteger "$f" -o "$lua/$(basename "${f%.c}").o"
  done
  emar rcs "$lua/liblua.a" "$lua"/*.o
fi

if [ "$mode" = release ]; then flags="-o:speed -vet"; else flags="-debug -vet"; fi

odin build source/web -target:js_wasm32 -build-mode:obj $flags \
  -collection:rico16=source -out:"$out/rico16.wasm.o"

# odin's runtime imports sin, cos, pow, write and rand_bytes from "odin_env";
# index.html hands those in, so they are allowed to be missing here.
emcc -o "$out/rico16.js" "$out/rico16.wasm.o" "$lua/liblua.a" -O2 \
  --use-port=sdl3 --no-entry -sALLOW_MEMORY_GROWTH -sERROR_ON_UNDEFINED_SYMBOLS=0 \
  -sEXPORTED_FUNCTIONS=_web_start,_malloc,_free -sEXPORTED_RUNTIME_METHODS=HEAPU8

rm "$out/rico16.wasm.o"
cp web/index.html "$out/"
if [ -f assets/icon/icon.png ]; then cp assets/icon/icon.png "$out/"; fi
echo "built $out"
