#!/bin/sh
# Stops Purrsay's local helper (it also stops by itself 15 minutes after its window closes).
DATA="${PURRSAY_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/purrsay}"
if [ -f "$DATA/server.pid" ] && kill "$(cat "$DATA/server.pid")" 2>/dev/null; then
  rm -f "$DATA/server.pid"; echo "Purrsay stopped."
else
  echo "Purrsay was not running."
fi
