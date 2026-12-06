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
  if [ "$host" = windows ]; then
    powershell.exe -NoProfile -Command "Compress-Archive -Path '$2' -DestinationPath '$(cygpath -w "$1")' -Force"
  elif command -v zip >/dev/null; then
    zip -qry "$1" "$2"
  else
    python3 -m zipfile -c "$1" "$2"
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
  elif command -v zip >/dev/null; then
    (cd "$src" && zip -qry "$out" .)
  else
    (cd "$src" && python3 -m zipfile -c "$out" *)
  fi
  echo "made dist/$(basename "$out")"
  exit 0
fi

package() {
  os="$1"
  if [ "$os" = "$host" ]; then
    bash scripts/build.sh release
    bin=build/release
  elif [ "$os" = windows ]; then
    bash scripts/build.sh release windows
    bin=build/release-windows
  else
    echo "can't build for $os on $host"; exit 1
  fi

  name="rico16-$version-$os"
  dir="dist/$name"
  rm -rf "$dir" "dist/$name.zip"
  mkdir -p "$dir/carts"

  if [ "$os" = linux ]; then
    cp "$bin/rico16" "$bin"/libSDL3.so* scripts/install_linux.sh "$dir/"
    if [ -f assets/icon/icon_256.png ]; then cp assets/icon/icon_256.png "$dir/"; fi
  else
    cp "$bin/rico16.exe" "$bin/SDL3.dll" "$bin/lua54.dll" "$dir/"
  fi

  cp carts/*.r16 "$dir/carts/"
  sed "s/{{version}}/$version/" scripts/readme.txt > "$dir/README.txt"
  cp LICENSE "$dir/LICENSE.txt"

  (cd dist && zip_dir "$name.zip" "$name")
  echo "made dist/$name.zip"
}

case "${1:-}" in
  "") if [ "$host" = linux ]; then package linux; package windows; else package windows; fi ;;
  linux|windows) package "$1" ;;
  *) echo "usage: bash scripts/package.sh [linux|windows|web <name>_export/web]"; exit 1 ;;
esac
