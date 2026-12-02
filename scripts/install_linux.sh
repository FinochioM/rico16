#!/usr/bin/env bash
# puts rico16 in your app menu and on the desktop, with its icon.
# usage: bash install_linux.sh [folder with the rico16 binary]
# (no folder = the folder this script is in)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
dir="$(cd "${1:-$here}" && pwd)"

if [ ! -x "$dir/rico16" ]; then
  echo "no rico16 binary in $dir"; exit 1
fi

icon="$dir/icon_256.png"
[ -f "$icon" ] || icon="$here/../assets/icon/icon_256.png"

apps="$HOME/.local/share/applications"
icons="$HOME/.local/share/icons/hicolor/256x256/apps"
mkdir -p "$apps" "$icons"

if [ -f "$icon" ]; then
  cp "$icon" "$icons/rico16.png"
else
  echo "no icon_256.png found, the menu entry gets a generic icon"
fi

cat > "$apps/rico16.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=RICO-16
Comment=a tiny fantasy console
Exec="$dir/rico16"
Path=$dir
Icon=rico16
Terminal=false
Categories=Game;Development;
StartupWMClass=rico16
EOF

update-desktop-database "$apps" 2>/dev/null || true
echo "added RICO-16 to the app menu"

desk="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"
if [ -d "$desk" ]; then
  cp "$apps/rico16.desktop" "$desk/"
  chmod +x "$desk/rico16.desktop"
  gio set "$desk/rico16.desktop" metadata::trusted true 2>/dev/null || true
  echo "and to the desktop"
fi
