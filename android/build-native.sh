#!/bin/bash
# Builds libpurrsay.so (whisper.cpp + bridge) for Android into android/app/src/main/jniLibs/.
# arm64-v8a: libpurrsay.so (every 64-bit phone) + libpurrsay_fast.so (fp16 + dot product); x86_64: for the emulator.
# Needs ANDROID_NDK (or ANDROID_HOME with an ndk/ folder) and cmake 3.20+.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC=$(pwd)
. build/versions.env
NDK=${ANDROID_NDK:-$(ls -d "${ANDROID_HOME:-$HOME/Android/Sdk}"/ndk/* | sort -V | tail -1)}
WORK=${WORK:-/tmp/purrsay-android}
W="$WORK/whisper.cpp"
mkdir -p "$WORK"
if [ ! -d "$W/.git" ] || [ "$(git -C "$W" rev-parse HEAD)" != "$WHISPER_COMMIT" ]; then
  rm -rf "$W"; git init -q "$W"; git -C "$W" fetch -q --depth 1 "$WHISPER_REPO" "$WHISPER_COMMIT"; git -C "$W" checkout -q FETCH_HEAD
fi
OUT="$SRC/android/app/src/main/jniLibs"
build() {  # abi libname [arm arch]
  local B="$WORK/build-$1-$2"
  cmake -S android/native -B "$B" -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" -DANDROID_ABI="$1" \
    -DANDROID_PLATFORM=android-26 -DCMAKE_BUILD_TYPE=Release -DWHISPER_DIR="$W" -DPURRSAY_LIB="$2" ${3:+-DGGML_CPU_ARM_ARCH=$3} >/dev/null
  cmake --build "$B" -j"$(nproc)" --target "$2"
  mkdir -p "$OUT/$1"; cp "$B/lib$2.so" "$OUT/$1/"
  "$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-strip" --strip-unneeded "$OUT/$1/lib$2.so"
}
build arm64-v8a purrsay armv8-a
build arm64-v8a purrsay_fast armv8.2-a+fp16+dotprod
[ "${SKIP_X86:-}" = 1 ] || build x86_64 purrsay
ls -la "$OUT"/*
