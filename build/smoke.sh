#!/bin/bash
# Checks a built Purrsay-Linux.tar.gz really runs: unpack, install into a throwaway home, start the helper,
# check every program starts, and that the page and setup answers. Usage: build/smoke.sh path/to/Purrsay-Linux.tar.gz
set -euo pipefail
TAR=$(readlink -f "$1")
T=$(mktemp -d)
export HOME="$T/home" XDG_DATA_HOME="$T/home/.local/share" PURRSAY_IDLE_MIN=0 PURRSAY_PORT=4290
mkdir -p "$HOME"
tar -xzf "$TAR" -C "$T"
"$T/Purrsay/install.sh"
D="$HOME/.local/opt/purrsay"
test -f "$XDG_DATA_HOME/applications/purrsay.desktop"
"$D/runtime/node/bin/node" --version
"$D/bin/whisper-cli" --help >/dev/null 2>&1 || { echo "whisper-cli does not start"; "$D/bin/whisper-cli" --help; exit 1; }
"$D/bin/whisper-server" --help >/dev/null 2>&1 || { echo "whisper-server does not start"; exit 1; }
"$D/bin/llama-server" --version
echo "Hello from Purrsay." | "$D/bin/piper/piper" --help >/dev/null 2>&1 || { echo "piper does not start"; exit 1; }
"$D/purrsay" --server-only
S=$(curl -sf "http://127.0.0.1:4290/api/status"); echo "status: $S"
case "$S" in *'"version":"'*) ;; *) echo "no status"; exit 1;; esac
PAGE=$(curl -sf "http://127.0.0.1:4290/"); case "$PAGE" in *"<title>Purrsay"*) ;; *) echo "page missing"; exit 1;; esac
SETUP=$(curl -sf "http://127.0.0.1:4290/api/setup"); case "$SETUP" in *'"listen"'*) ;; *) echo "setup missing"; exit 1;; esac
# a request from another website must be refused
code=$(curl -s -o /dev/null -w "%{http_code}" -X POST -H "Origin: https://example.com" "http://127.0.0.1:4290/api/settings" -d '{}')
[ "$code" = "403" ] || { echo "other websites were not refused ($code)"; exit 1; }
"$D/stop.sh"
echo "SMOKE TEST PASSED"
