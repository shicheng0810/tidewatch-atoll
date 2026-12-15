#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/engine.sh
mkdir -p build
"$godot_bin" --path game --audio-driver Dummy --resolution "${2:-1280x720}" --position 60,80 --quit-after 300 --script ../tests/capture.gd -- "$1" >"build/$1.log" 2>&1
head -45 "build/$1.log"
