#!/bin/bash
# Builds a Purrsay Mac disk image on a GitHub Mac (Apple Silicon) machine.
# Usage: build/package-mac.sh arm64   -> dist/Purrsay-Mac-AppleSilicon.dmg  (listening + tidy-up use the Mac's GPU)
#        build/package-mac.sh x86_64  -> dist/Purrsay-Mac-Intel.dmg         (built for Intel Macs with AVX2, 2013 on)
# Read-back uses the voices built into macOS, so there is no Piper on Mac. The app is ad-hoc signed (not notarized).
set -euo pipefail
ARCH=${1:?arm64 or x86_64}
cd "$(dirname "$0")/.."
SRC=$(pwd)
. build/versions.env
VER=$(grep -o "const VERSION = '[^']*'" app/server.mjs | cut -d"'" -f2)
WORK=${WORK:-$RUNNER_TEMP/pm-$ARCH}
OUT="$SRC/dist"
mkdir -p "$WORK" "$OUT"
if [ "$ARCH" = arm64 ]; then NAME=AppleSilicon; NODE_ARCH=arm64; GG=(-DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON)
else NAME=Intel; NODE_ARCH=x64; GG=(-DGGML_METAL=OFF -DGGML_NATIVE=OFF -DGGML_AVX=ON -DGGML_AVX2=ON -DGGML_FMA=ON -DGGML_F16C=ON); fi

fetch_commit() {  # repo commit dir
  rm -rf "$3"; git init -q "$3"; git -C "$3" fetch -q --depth 1 "$1" "$2"; git -C "$3" checkout -q FETCH_HEAD
  [ "$(git -C "$3" rev-parse HEAD)" = "$2" ] || { echo "wrong commit in $3"; exit 1; }
}
COMMON=(-DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES="$ARCH" -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0 -DBUILD_SHARED_LIBS=OFF
        -DGGML_OPENMP=OFF "${GG[@]}")

echo "== whisper.cpp $WHISPER_COMMIT ($ARCH)"
fetch_commit "$WHISPER_REPO" "$WHISPER_COMMIT" "$WORK/whisper.cpp"
cmake -S "$WORK/whisper.cpp" -B "$WORK/whisper.cpp/build" "${COMMON[@]}" -DWHISPER_BUILD_TESTS=OFF >/dev/null
cmake --build "$WORK/whisper.cpp/build" -j"$(sysctl -n hw.ncpu)" --target whisper-cli whisper-server

echo "== llama.cpp $LLAMA_COMMIT ($ARCH)"
fetch_commit "$LLAMA_REPO" "$LLAMA_COMMIT" "$WORK/llama.cpp"
cmake -S "$WORK/llama.cpp" -B "$WORK/llama.cpp/build" "${COMMON[@]}" -DLLAMA_CURL=OFF -DLLAMA_OPENSSL=OFF \
  -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_HTML=OFF -DLLAMA_USE_PREBUILT_UI=OFF >/dev/null
cmake --build "$WORK/llama.cpp/build" -j"$(sysctl -n hw.ncpu)" --target llama-server

echo "== Node.js $NODE_VERSION ($NODE_ARCH)"
NODE_TAR="node-$NODE_VERSION-darwin-$NODE_ARCH.tar.gz"
curl -fsSL -o "$WORK/$NODE_TAR" "https://nodejs.org/dist/$NODE_VERSION/$NODE_TAR"
curl -fsSL -o "$WORK/SHASUMS256.txt" "https://nodejs.org/dist/$NODE_VERSION/SHASUMS256.txt"
(cd "$WORK" && grep " $NODE_TAR\$" SHASUMS256.txt | shasum -a 256 -c -)
tar -xzf "$WORK/$NODE_TAR" -C "$WORK"

echo "== app bundle"
APPD="$WORK/dmg/Purrsay.app"
rm -rf "$WORK/dmg"; mkdir -p "$APPD/Contents/MacOS" "$APPD/Contents/Resources/bin" "$APPD/Contents/Resources/runtime/node/bin" "$APPD/Contents/Resources/art"
R="$APPD/Contents/Resources"
clang -O2 -Wall -arch "$ARCH" -mmacosx-version-min=11.0 -o "$APPD/Contents/MacOS/Purrsay" build/mac/launcher.c
sed "s/__VERSION__/$VER/g" build/mac/Info.plist > "$APPD/Contents/Info.plist"
iconutil -c icns -o "$R/purrsay.icns" build/mac/purrsay.iconset
cp -R app LICENSE COMMERCIAL.md NOTICE.md "$R/"
cp -R art/icons "$R/art/"
cp "$WORK/whisper.cpp/build/bin/whisper-cli" "$WORK/whisper.cpp/build/bin/whisper-server" "$WORK/llama.cpp/build/bin/llama-server" "$R/bin/"
cp "$WORK/node-$NODE_VERSION-darwin-$NODE_ARCH/bin/node" "$R/runtime/node/bin/"
cp "$WORK/node-$NODE_VERSION-darwin-$NODE_ARCH/LICENSE" "$R/runtime/node/LICENSE"
for f in "$APPD/Contents/MacOS/Purrsay" "$R/bin/"* "$R/runtime/node/bin/node"; do lipo -archs "$f" | grep -qw "$ARCH" || { echo "wrong arch: $f"; exit 1; }; done
otool -L "$R/bin/whisper-cli" "$R/bin/llama-server" | grep -v "/System/\|/usr/lib/" | grep -v ":$" && { echo "unexpected library dependency"; exit 1; } || true
# ad-hoc signature (Apple Silicon only runs signed code); no Apple Developer ID yet, so it isn't notarized
codesign --force --sign - "$R/bin/"* "$R/runtime/node/bin/node"
codesign --force --sign - "$APPD"
codesign --verify --strict --verbose=1 "$APPD"

echo "== disk image"
ln -s /Applications "$WORK/dmg/Applications"
DMG="$OUT/Purrsay-Mac-$NAME.dmg"
rm -f "$DMG"
hdiutil create -volname "Purrsay" -srcfolder "$WORK/dmg" -ov -format UDZO "$DMG" >/dev/null
ls -la "$OUT"
