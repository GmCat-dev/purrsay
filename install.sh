#!/bin/sh
# Installs Purrsay for this user only (no admin password needed):
#   program -> ~/.local/opt/purrsay, app menu entry + icon -> ~/.local/share/...
# Your notes, settings and downloaded voice files live in ~/.local/share/purrsay and are kept on updates.
set -e
HERE=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
DEST="$HOME/.local/opt/purrsay"
APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ICONS="${XDG_DATA_HOME:-$HOME/.local/share}/icons"

if [ "$HERE" != "$DEST" ]; then
  # stop a running copy so it can be replaced
  [ -x "$DEST/stop.sh" ] && "$DEST/stop.sh" >/dev/null 2>&1 || true
  mkdir -p "$HOME/.local/opt"
  if [ -d "$DEST" ]; then rm -rf "$DEST.previous"; mv "$DEST" "$DEST.previous"; fi
  cp -a "$HERE" "$DEST"
fi
mkdir -p "$APPS" "$ICONS"
[ -f "$ICONS/purrsay.png" ] || cp "$DEST/art/icons/B-512.png" "$ICONS/purrsay.png"
cat > "$APPS/purrsay.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Purrsay
GenericName=Voice to text
Comment=Talk and it types. By GmCat.
Exec="$DEST/purrsay"
Icon=$ICONS/purrsay.png
Terminal=false
Categories=Utility;Office;Accessibility;
Keywords=dictation;speech;voice;transcribe;GmCat;
StartupWMClass=Purrsay
EOF
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS" >/dev/null 2>&1 || true
rm -rf "$DEST.previous"
echo "Purrsay is installed. Open it from your app menu, or run: $DEST/purrsay"
