#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=.cache/voice/whisper.cpp-1.9.6
build=.cache/voice/build
binary="$build/bin/pixel-listener"
out="$binary.new-$$"
trap 'rm -f "$out"' EXIT
libs="$build/ggml/src"
mkdir -p "$build/bin"
mkdir -p "$build/tidewatch"
python3 -B tools/recognizer.py "$sdk" "$build/tidewatch"
xcrun clang++ -std=c++17 -O3 -arch arm64 -mmacosx-version-min=13.0 \
  -DNDEBUG -DGGML_USE_BLAS -DGGML_USE_CPU -DGGML_USE_METAL -DTW_PAIRED \
  '-DWHISPER_VERSION="1.9.6"' -I"$sdk/src" "$build/tidewatch/whisper.cpp" \
  -I"$sdk/include" -I"$sdk/ggml/include" radio/listener.cpp \
  "$build/src/libwhisper.a" "$libs/libggml.a" "$libs/libggml-cpu.a" \
  "$libs/ggml-blas/libggml-blas.a" "$libs/ggml-metal/libggml-metal.a" "$libs/libggml-base.a" \
  -framework Accelerate -framework Foundation -framework Metal -framework MetalKit \
  -o "$out"
codesign --force -s - --timestamp=none "$out"
codesign --verify --strict "$out"
mv "$out" "$binary"
