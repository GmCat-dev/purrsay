#!/bin/bash
# Builds the Purrsay Linux download (Purrsay-Linux.tar.gz) from this source tree.
# Runs on GitHub in an Ubuntu 20.04 container, so the programs work on Linux systems from 2020 on.
# Programs are built for 64-bit PCs with AVX2 (most PCs from 2013 on), without OpenMP and with
# static C++ libraries, so nothing extra has to be installed.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC=$(pwd)
. build/versions.env
WORK=${WORK:-/tmp/purrsay-build}
OUT="$SRC/dist"
mkdir -p "$WORK" "$OUT"

fetch_commit() {  # repo commit dir
  rm -rf "$3"; git init -q "$3"; git -C "$3" fetch -q --depth 1 "$1" "$2"; git -C "$3" checkout -q FETCH_HEAD
  [ "$(git -C "$3" rev-parse HEAD)" = "$2" ] || { echo "wrong commit in $3"; exit 1; }
}
COMMON=(-DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DGGML_AVX=ON -DGGML_AVX2=ON
        -DGGML_FMA=ON -DGGML_F16C=ON -DGGML_OPENMP=OFF "-DCMAKE_EXE_LINKER_FLAGS=-static-libstdc++ -static-libgcc")

echo "== whisper.cpp $WHISPER_COMMIT"
fetch_commit "$WHISPER_REPO" "$WHISPER_COMMIT" "$WORK/whisper.cpp"
cmake -S "$WORK/whisper.cpp" -B "$WORK/whisper.cpp/build" "${COMMON[@]}" -DWHISPER_BUILD_TESTS=OFF >/dev/null
cmake --build "$WORK/whisper.cpp/build" -j"$(nproc)" --target whisper-cli whisper-server

echo "== llama.cpp $LLAMA_COMMIT"
fetch_commit "$LLAMA_REPO" "$LLAMA_COMMIT" "$WORK/llama.cpp"
cmake -S "$WORK/llama.cpp" -B "$WORK/llama.cpp/build" "${COMMON[@]}" -DLLAMA_CURL=OFF -DLLAMA_OPENSSL=OFF \
  -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_HTML=OFF -DLLAMA_USE_PREBUILT_UI=OFF >/dev/null
cmake --build "$WORK/llama.cpp/build" -j"$(nproc)" --target llama-server

echo "== Piper"
curl -fsSL -o "$WORK/piper.tgz" "$PIPER_URL"
echo "$PIPER_SHA256  $WORK/piper.tgz" | sha256sum -c -

echo "== Node.js $NODE_VERSION"
NODE_TAR="node-$NODE_VERSION-linux-x64.tar.xz"
curl -fsSL -o "$WORK/$NODE_TAR" "https://nodejs.org/dist/$NODE_VERSION/$NODE_TAR"
curl -fsSL -o "$WORK/SHASUMS256.txt" "https://nodejs.org/dist/$NODE_VERSION/SHASUMS256.txt"
(cd "$WORK" && grep " $NODE_TAR\$" SHASUMS256.txt | sha256sum -c -)

echo "== assemble"
P="$WORK/Purrsay"
rm -rf "$P"; mkdir -p "$P/bin" "$P/runtime/node/bin" "$P/art"
cp -a app purrsay install.sh uninstall.sh stop.sh LICENSE COMMERCIAL.md NOTICE.md "$P/"
cp -a art/icons "$P/art/"
cp "$WORK/whisper.cpp/build/bin/whisper-cli" "$WORK/whisper.cpp/build/bin/whisper-server" "$WORK/llama.cpp/build/bin/llama-server" "$P/bin/"
tar -xzf "$WORK/piper.tgz" -C "$P/bin"
tar -xJf "$WORK/$NODE_TAR" -C "$WORK"
cp "$WORK/node-$NODE_VERSION-linux-x64/bin/node" "$P/runtime/node/bin/"
cp "$WORK/node-$NODE_VERSION-linux-x64/LICENSE" "$P/runtime/node/LICENSE"
strip "$P/bin/whisper-cli" "$P/bin/whisper-server" "$P/bin/llama-server" || true
cat > "$P/README.txt" <<'EOF'
Purrsay by GmCat: talk and it types. https://purrsay.gmcat.io

Install:   ./install.sh      (puts Purrsay in your app menu, no password needed)
Or run it: ./purrsay         (without installing)
Remove:    ~/.local/opt/purrsay/uninstall.sh

The first time it opens, Purrsay downloads its listening and voice files once (about 1.9 GB, or
0.8 GB without the optional tidy-up model). After that it works without the internet.
For the best window, have Brave, Chrome, Chromium, Edge or Vivaldi installed (any browser works).
Free and open source: https://github.com/GmCat-dev/purrsay
EOF
chmod +x "$P/purrsay" "$P/install.sh" "$P/uninstall.sh" "$P/stop.sh"
tar -czf "$OUT/Purrsay-Linux.tar.gz" -C "$WORK" Purrsay
ls -la "$OUT"
