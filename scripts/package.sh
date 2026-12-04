#!/usr/bin/env bash
# release zip for the OS you're on: dist/rico16-<version>-<os>.zip
# usage: bash scripts/package.sh [version]
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:-0.1}"

case "$(uname -s)" in
  Linux) os=linux ;;
  MINGW*|MSYS*|CYGWIN*) os=windows ;;
  *) echo "no release zip for $(uname -s) yet"; exit 1 ;;
esac

bash scripts/build.sh release

name="rico16-$version-$os"
dir="dist/$name"
rm -rf "$dir" "dist/$name.zip"
mkdir -p "$dir/carts"

if [ "$os" = linux ]; then
  cp build/release/rico16 build/release/libSDL3.so* scripts/install_linux.sh "$dir/"
  if [ -f assets/icon/icon_256.png ]; then cp assets/icon/icon_256.png "$dir/"; fi
else
  cp build/release/rico16.exe build/release/SDL3.dll build/release/lua54.dll "$dir/"
fi

cp carts/*.r16 "$dir/carts/"
cp scripts/readme.txt "$dir/README.txt"
cp LICENSE "$dir/LICENSE.txt"

cd dist
if [ "$os" = linux ]; then
  if command -v zip >/dev/null; then zip -qry "$name.zip" "$name"
  else python3 -m zipfile -c "$name.zip" "$name"; fi
else
  powershell.exe -NoProfile -Command "Compress-Archive -Path '$name' -DestinationPath '$name.zip' -Force"
fi
echo "made dist/$name.zip"
