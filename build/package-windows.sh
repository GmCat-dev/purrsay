#!/bin/bash
# Builds the Purrsay Windows installer (dist/Purrsay-Windows-setup.exe) on a GitHub Windows machine (Git Bash +
# Visual Studio + Inno Setup). Programs are built for 64-bit PCs with AVX2, with the C runtime built in, so nothing
# extra has to be installed.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC=$(pwd)
. build/versions.env
VER=$(grep -o "const VERSION = '[^']*'" app/server.mjs | cut -d"'" -f2)
WORK=${WORK:-/c/pw}
OUT="$SRC/dist"
P="$OUT/windows/Purrsay"
mkdir -p "$WORK" "$OUT"

fetch_commit() {  # repo commit dir
  rm -rf "$3"; git init -q "$3"; git -C "$3" fetch -q --depth 1 "$1" "$2"; git -C "$3" checkout -q FETCH_HEAD
  [ "$(git -C "$3" rev-parse HEAD)" = "$2" ] || { echo "wrong commit in $3"; exit 1; }
}
COMMON=(-A x64 -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DGGML_AVX=ON
        -DGGML_AVX2=ON -DGGML_FMA=ON -DGGML_F16C=ON -DGGML_OPENMP=OFF)

echo "== whisper.cpp $WHISPER_COMMIT"
fetch_commit "$WHISPER_REPO" "$WHISPER_COMMIT" "$WORK/whisper.cpp"
cmake -S "$WORK/whisper.cpp" -B "$WORK/whisper.cpp/build" "${COMMON[@]}" -DWHISPER_BUILD_TESTS=OFF >/dev/null
cmake --build "$WORK/whisper.cpp/build" --config Release -j 4 --target whisper-cli whisper-server

echo "== llama.cpp $LLAMA_COMMIT"
fetch_commit "$LLAMA_REPO" "$LLAMA_COMMIT" "$WORK/llama.cpp"
cmake -S "$WORK/llama.cpp" -B "$WORK/llama.cpp/build" "${COMMON[@]}" -DLLAMA_CURL=OFF -DLLAMA_OPENSSL=OFF \
  -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_HTML=OFF -DLLAMA_USE_PREBUILT_UI=OFF >/dev/null
cmake --build "$WORK/llama.cpp/build" --config Release -j 4 --target llama-server

echo "== launcher"
cmake -S build/windows -B "$WORK/launcher" -A x64 >/dev/null
cmake --build "$WORK/launcher" --config Release

echo "== Piper"
curl -fsSL -o "$WORK/piper.zip" "$PIPER_WIN_URL"
echo "$PIPER_WIN_SHA256  $WORK/piper.zip" | sha256sum -c -

echo "== Node.js $NODE_VERSION"
NODE_ZIP="node-$NODE_VERSION-win-x64.zip"
curl -fsSL -o "$WORK/$NODE_ZIP" "https://nodejs.org/dist/$NODE_VERSION/$NODE_ZIP"
curl -fsSL -o "$WORK/SHASUMS256.txt" "https://nodejs.org/dist/$NODE_VERSION/SHASUMS256.txt"
(cd "$WORK" && grep " $NODE_ZIP\$" SHASUMS256.txt | sha256sum -c -)

echo "== assemble"
rm -rf "$OUT/windows"; mkdir -p "$P/bin" "$P/runtime/node" "$P/art"
cp -r app LICENSE COMMERCIAL.md NOTICE.md "$P/"
cp -r art/icons "$P/art/"
find_exe() { find "$1" -name "$2" -path "*Release*" | head -1; }
cp "$(find_exe "$WORK/whisper.cpp/build" whisper-cli.exe)" "$(find_exe "$WORK/whisper.cpp/build" whisper-server.exe)" "$P/bin/"
cp "$(find_exe "$WORK/llama.cpp/build" llama-server.exe)" "$P/bin/"
cp "$(find_exe "$WORK/launcher" Purrsay.exe)" "$P/Purrsay.exe"
powershell -NoProfile -Command "Expand-Archive -Force '$(cygpath -w "$WORK/piper.zip")' '$(cygpath -w "$P/bin")'"
powershell -NoProfile -Command "Expand-Archive -Force '$(cygpath -w "$WORK/$NODE_ZIP")' '$(cygpath -w "$WORK/node")'"
cp "$WORK/node/node-$NODE_VERSION-win-x64/node.exe" "$WORK/node/node-$NODE_VERSION-win-x64/LICENSE" "$P/runtime/node/"
ls -la "$P" "$P/bin" "$P/bin/piper" | head -40

echo "== installer"
ISCC="/c/Program Files (x86)/Inno Setup 6/ISCC.exe"
if [ ! -x "$ISCC" ]; then choco install innosetup -y --no-progress >/dev/null; fi
ISS=$(cygpath -w build/windows/purrsay.iss)
MSYS2_ARG_CONV_EXCL="*" "$ISCC" "/DAppVersion=$VER" "$ISS"   # stop Git Bash turning /D... into a path
ls -la "$OUT"
