#!/bin/bash
# Recreate the trailer from the 60 Hz simulation. About 6 GB of temporary space.
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/engine.sh
test "$#" -eq 1 || { echo 'Usage: tools/record.sh "$(mktemp -d)"'; exit 2; }
stage=$(cd "$1" && pwd -P)
[[ -d "$stage" && ! -e "$stage/game" && ! -e "$stage/frames" ]] || exit 2
mkdir "$stage/frames" "$stage/game" "$stage/tools" "$stage/tests" "$stage/build" "$stage/build/qa"
cp -R game/ "$stage/game/"
cp tools/reel.gd "$stage/tools/"
cp tests/voyage_fixture.gd "$stage/tests/"
# In Movie Maker mode Godot uses the project window override before arguments.
# Set only the render target on this disposable copy.
sed -e 's#^window/size/window_width_override=.*#window/size/window_width_override=1920#' \
    -e 's#^window/size/window_height_override=.*#window/size/window_height_override=1080#' \
    game/project.godot >"$stage/game/project.godot"
cd "$stage"
"$godot_bin" --headless --path game --import >import.log 2>&1
"$godot_bin" --path game --resolution 1920x1080 --disable-vsync --disable-render-loop --fixed-fps 60 \
    --write-movie "$stage/frames/take.png" --script ../tools/reel.gd --quit-after 3200 >record.log 2>&1
if grep -E 'ERROR:|[Ff]ailed|leaked' record.log import.log; then exit 1; fi
grep -q '1920.1080 @ 60 FPS' record.log
grep -q 'END 3000' record.log
test -f frames/take00003074.png
test -s frames/take.wav
# Every shot has moving water, a moving boat or animated weather. Detect
# frozen recordings even when Movie Maker writes the right frame count.
python3 - <<'PY'
from pathlib import Path
from hashlib import sha256
seen = set()
for frame in range(75, 3075, 15):
    digest = sha256(Path(f"frames/take{frame:08}.png").read_bytes()).digest()
    if digest in seen:
        raise SystemExit(f"Frozen frames at {frame}")
    seen.add(digest)
PY
tail -7 record.log
