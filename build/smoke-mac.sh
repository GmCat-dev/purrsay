#!/bin/bash
# Checks a Purrsay Mac disk image really works: copy the app out of the image, signature valid, every program starts,
# the launcher starts the helper and opens the window, and (with "full") Purrsay downloads its listening files and
# really transcribes and reads back (macOS voice). Usage: build/smoke-mac.sh dist/Purrsay-Mac-X.dmg [full]
set -euo pipefail
DMG="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
FULL=${2:-}
O=http://127.0.0.1:4230
T=$(mktemp -d)
export HOME="$T/home"; mkdir -p "$HOME"
MNT=$(hdiutil attach -nobrowse -readonly "$DMG" | awk -F'\t' '/\/Volumes\// {print $NF}')
cp -R "$MNT/Purrsay.app" "$T/"
hdiutil detach "$MNT" -quiet
A="$T/Purrsay.app"; L="$A/Contents/MacOS/Purrsay"; R="$A/Contents/Resources"
codesign --verify --strict "$A" && echo "signature ok"
"$R/runtime/node/bin/node" --version
"$R/bin/whisper-cli" --help >/dev/null 2>&1 || { echo "whisper-cli does not start"; "$R/bin/whisper-cli" --help | tail -5; exit 1; }
"$R/bin/whisper-server" --help >/dev/null 2>&1 || { echo "whisper-server does not start"; exit 1; }
"$R/bin/llama-server" --version 2>&1 | tail -1
"$L"
up=""; for i in $(seq 1 60); do curl -sf "$O/api/ping" >/dev/null && { up=1; break; }; sleep 0.5; done
[ -n "$up" ] || { cat "$HOME/Library/Application Support/Purrsay/server.log" || true; echo "the launcher did not start the helper"; exit 1; }
S=$(curl -sf "$O/api/status"); echo "status: $S"
PAGE=$(curl -sf "$O/"); case "$PAGE" in *"<title>Purrsay"*) ;; *) echo "page missing"; exit 1;; esac
code=$(curl -s -o /dev/null -w "%{http_code}" -X POST -H "Origin: https://example.com" "$O/api/settings" -d '{}')
[ "$code" = "403" ] || { echo "other websites were not refused ($code)"; exit 1; }
sleep 4
if pgrep -f "Purrsay/window" >/dev/null; then echo "window open: browser app mode with Purrsay's own profile"; else echo "the Purrsay window did not open"; exit 1; fi
if [ "$FULL" = full ]; then
  curl -sf -H "Origin: $O" -H 'Content-Type: application/json' "$O/api/setup" -d '{"parts":["listen"]}' >/dev/null
  for i in $(seq 1 360); do ST=$(curl -sf "$O/api/setup"); case "$ST" in *'"running":false'*) break;; esac; sleep 5; done
  case "$ST" in *'"error":null'*) ;; *) echo "download failed: $ST"; exit 1;; esac
  TR=$(curl -sf -H "Origin: $O" --data-binary @build/fixtures/um.wav "$O/api/transcribe?level=clean&engine=local"); echo "transcribe: $TR"
  case "$TR" in *store*) ;; *) echo "transcription did not work"; exit 1;; esac
  curl -sf -H "Origin: $O" -H 'Content-Type: application/json' "$O/api/speak" -d '{"text":"Hello from Purrsay on a Mac."}' -o "$T/say.wav"
  SZ=$(wc -c < "$T/say.wav"); echo "read-back: $SZ bytes of audio"; [ "$SZ" -gt 20000 ] || { echo "read-back did not work"; exit 1; }
fi
"$L" --stop
sleep 1
if curl -sf "$O/api/ping" >/dev/null; then echo "helper still running after --stop"; exit 1; fi
pkill -f "Purrsay/window" || true
echo "MAC SMOKE TEST PASSED ($(basename "$DMG"))"
