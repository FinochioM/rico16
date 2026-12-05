set -euo pipefail
cd "$(dirname "$0")/.."
version="$(sed -n 's/^VERSION :: "\(.*\)"/\1/p' source/console/main.odin)"
mkdir -p dist

case "$(uname -s)" in
  Linux) os=linux ;;
  MINGW*|MSYS*|CYGWIN*) os=windows ;;
  *) echo "no release zip for $(uname -s) yet"; exit 1 ;;
esac

zip_here() {
  if [ "$os" = windows ]; then
    powershell.exe -NoProfile -Command "Compress-Archive -Path '*' -DestinationPath '$(cygpath -w "$1")' -Force"
  elif command -v zip >/dev/null; then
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
  (cd "$src" && zip_here "$out")
  echo "made dist/$(basename "$out")"
  exit 0
fi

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
sed "s/{{version}}/$version/" scripts/readme.txt > "$dir/README.txt"
cp LICENSE "$dir/LICENSE.txt"

if [ "$os" = windows ]; then
  (cd dist && powershell.exe -NoProfile -Command "Compress-Archive -Path '$name' -DestinationPath '$name.zip' -Force")
elif command -v zip >/dev/null; then
  (cd dist && zip -qry "$name.zip" "$name")
else
  (cd dist && python3 -m zipfile -c "$name.zip" "$name")
fi
echo "made dist/$name.zip"
