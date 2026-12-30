#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(sed -n 's/^VERSION :: "\(.*\)"/\1/p' source/console/main.odin)"
mkdir -p dist

case "$(uname -s)" in
  Linux) host=linux ;;
  MINGW*|MSYS*|CYGWIN*) host=windows ;;
  *) echo "no release zip for $(uname -s) yet"; exit 1 ;;
esac

zip_dir() {
  if command -v zip >/dev/null; then
    zip -qry "$1.zip" "$1"
  else
    python3 -m zipfile -c "$1.zip" "$1"
  fi
}

zip_here() {
  if command -v zip >/dev/null; then
    zip -qry "$1" .
  else
    python3 -m zipfile -c "$1" *
  fi
}

if [ "${1:-}" = web ]; then
  src="${2:?usage: bash scripts/package.sh web <name>_export/web}"
  if [ ! -f "$src/index.html" ]; then echo "no index.html in $src"; exit 1; fi
  name="$(basename "$(dirname "$(realpath "$src")")")"
  out="$PWD/dist/${name%_export}-web.zip"
  rm -f "$out"
  if [ "$host" = windows ]; then
    (cd "$src" && powershell.exe -NoProfile -Command "Compress-Archive -Path '*' -DestinationPath '$(cygpath -w "$out")' -Force")
  else
    (cd "$src" && zip_here "$out")
  fi
  echo "made dist/$(basename "$out")"
  exit 0
fi

if [ "$host" != linux ]; then echo "make release zips on Linux"; exit 1; fi
if [ "${1:-}" != core ]; then
  if ! command -v emcc >/dev/null; then
    echo "emcc not found, run: source ~/emsdk/emsdk_env.sh"; exit 1
  fi

  bash scripts/build.sh release
  bash scripts/build.sh release windows
  bash scripts/build.sh release macos
  bash scripts/build_web.sh release
fi

app() {
  c="$1/Contents"
  mkdir -p "$c/MacOS" "$c/Resources" "$c/Frameworks"
  cp build/release-macos/rico16 "$c/MacOS/"
  cp -a build/release-macos/SDL3.framework "$c/Frameworks/"
  if [ -f build/release-macos/rico16.icns ]; then cp build/release-macos/rico16.icns "$c/Resources/"; fi
  sed "s/{{version}}/$version/" scripts/Info.plist > "$c/Info.plist"
}

players() {
  mkdir -p "$1/export/web" "$1/export/linux" "$1/export/windows" "$1/export/macos"
  cp build/release-macos/rico16 build/release-macos/SDL3 "$1/export/macos/"
  if [ -f build/release-macos/rico16.icns ]; then cp build/release-macos/rico16.icns "$1/export/macos/"; fi
  cp build/release/web/* "$1/export/web/"
  cp build/release/rico16 build/release/libSDL3.so* "$1/export/linux/"
  cp build/release-windows/rico16.exe build/release-windows/SDL3.dll build/release-windows/lua54.dll "$1/export/windows/"
}

check() {
  for f in export/web/rico16.wasm export/web/index.html export/linux/rico16 export/windows/rico16.exe export/windows/SDL3.dll export/macos/rico16 export/macos/SDL3; do
    if [ ! -f "$1/$f" ]; then echo "missing $f in $1"; exit 1; fi
  done
}

itch() {
  bash scripts/build_web.sh release console
  name="rico16-$version-web"
  dir="dist/$name"
  rm -rf "$dir" "dist/$name.zip"
  mkdir -p "$dir"
  cp build/release/web_console/* "$dir/"
  players "$dir"
  check "$dir"
  (cd "$dir" && zip_here "../$name.zip")
  echo "made dist/$name.zip"
}

core() {
  bash scripts/build_core.sh release linux
  bash scripts/build_core.sh release windows
  bash scripts/build_core.sh release macos
  name="rico16-$version-libretro"
  dir="dist/$name"
  rm -rf "$dir" "dist/$name.zip"
  mkdir -p "$dir"
  cp build/release/rico16_libretro.so build/release-windows/rico16_libretro.dll build/release-macos/rico16_libretro.dylib "$dir/"
  sed "s/{{version}}/$version/" scripts/rico16_libretro.info > "$dir/rico16_libretro.info"
  sed "s/{{version}}/$version/" scripts/readme_core.txt > "$dir/README.txt"
  cp LICENSE "$dir/LICENSE.txt"
  (cd dist && zip_dir "$name")
  echo "made dist/$name.zip"
}

package() {
  os="$1"
  name="rico16-$version-$os"
  dir="dist/$name"
  rm -rf "$dir" "dist/$name.zip"
  mkdir -p "$dir/carts"

  if [ "$os" = macos ]; then
    res="$dir/RICO-16.app/Contents/Resources"
    app "$dir/RICO-16.app"
    mkdir -p "$res/carts"
    players "$res"
    check "$res"
    cp $(git ls-files 'carts/*.r16') "$res/carts/"
    rmdir "$dir/carts"
    "${RCODESIGN:-$(command -v rcodesign || echo "$HOME/rcodesign/rcodesign")}" sign "$dir/RICO-16.app" >/dev/null
  elif [ "$os" = linux ]; then
    cp build/release/rico16 build/release/libSDL3.so* scripts/install_linux.sh "$dir/"
    if [ -f assets/icon/icon_256.png ]; then cp assets/icon/icon_256.png "$dir/"; fi
  else
    cp build/release-windows/rico16.exe build/release-windows/SDL3.dll build/release-windows/lua54.dll "$dir/"
  fi

  if [ "$os" != macos ]; then
    players "$dir"
    check "$dir"
    cp $(git ls-files 'carts/*.r16') "$dir/carts/"
  fi
  sed "s/{{version}}/$version/" scripts/readme.txt > "$dir/README.txt"
  cp LICENSE "$dir/LICENSE.txt"

  (cd dist && zip_dir "$name")
  echo "made dist/$name.zip"
}

case "${1:-}" in
  "") package linux; package windows; package macos; itch; core ;;
  linux|windows|macos) package "$1" ;;
  itch) itch ;;
  core) core ;;
  *) echo "usage: bash scripts/package.sh [linux|windows|macos|itch|core|web <name>_export/web]"; exit 1 ;;
esac
