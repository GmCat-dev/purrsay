#!/bin/sh
# Removes Purrsay (program, app menu entry, icon, window profile).
# Asks before deleting your notes, settings and downloaded voice files (~/.local/share/purrsay).
DEST="$HOME/.local/opt/purrsay"
SHARE="${XDG_DATA_HOME:-$HOME/.local/share}"
[ -x "$DEST/stop.sh" ] && "$DEST/stop.sh" >/dev/null 2>&1
rm -rf "$DEST" "$HOME/.config/purrsay-window"
rm -f "$SHARE/applications/purrsay.desktop" "$SHARE/icons/purrsay.png"
printf "Also delete your Purrsay notes, settings and downloaded files (about 1.9 GB) in %s/purrsay? [y/N] " "$SHARE"
read -r answer
case "$answer" in y|Y|yes|YES) rm -rf "$SHARE/purrsay"; echo "Deleted.";; *) echo "Kept.";; esac
echo "Purrsay was removed."
