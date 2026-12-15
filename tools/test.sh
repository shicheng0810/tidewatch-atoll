#!/bin/bash
# Repeatable local acceptance checks. The simulation never touches real saves.
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/engine.sh
mkdir -p build/qa
log="$PWD/build/qa"
mode="${1:-all}"
case "$mode" in
  fast|all|extended|desktop|package|endurance) ;;
  *) echo 'Usage: tools/test.sh [fast|desktop|all|extended|package|endurance]'; exit 2 ;;
esac
fail() {
    printf '\nFAILED %s\n' "$1" >&2
    tail -c 2400 "$1" >&2
    exit 1
}
run() {
    local id="$1" want="$2"
    local output="$log/$id.log"
    shift 2
    printf '%-32s' "$id"
    if ! "$@" >"$output" 2>&1; then fail "$output"; fi
    if grep -Eq 'ERROR:|SCRIPT ERROR|SHADER ERROR|^FAIL|\[Fatal|ObjectDB instances leaked|Orphan StringName|WARNING:.*(leak|invalid)' "$output"; then fail "$output"; fi
    if [ -n "$want" ] && ! grep -Eq "$want" "$output"; then fail "$output"; fi
    grep -E '^Playthrough|^Survey playthrough| checks,|^PASS:|^Verified against' "$output" |head -1 |cut -c1-101 || true
    if ! grep -Eq '^Playthrough|^Survey playthrough| checks,|^PASS:|^Verified against' "$output"; then echo OK; fi
}
game() {
    local n="$1" route="$2" resolution="$3" tag="${4:-}"
    run "$route-x$n-$resolution$tag" '^PASS$' "$godot_bin" --path game --audio-driver Dummy \
        --resolution "$resolution" --script ../tests/playthrough.gd --quit-after 3800 -- "$n" "$route" "${SHOTS:-}" "$tag"
}
if [ "$mode" = package ]; then
    version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' game/project.godot)
    run archives ': OK$' bash -c 'cd "$1" && shasum -a 256 -c SHA256SUMS' _ "build/release/$version"
    run resources 'PASS: 5 verified' python3 tests/packages.py
    run handles 'PASS: .*GL allocations' node tests/handles.mjs build/web/index.js
    run chromium 'PASS: restored' node tests/web.mjs
    exit
fi
run launcher '^PASS:' python3 -B tests/launcher.py
run import '' "$godot_bin" --headless --path game --import
run compile '' "$godot_bin" --headless --path game --check-only --script app/main.gd
if [ "$mode" != desktop ]; then
    if [ -f ../lean-lab/game-ep03.nosync/src/ep03/engine/season.js ]; then
        run episode3 'Verified against' node tools/compare-season.mjs
    fi
    run recordings '' python3 -B tests/voices.py
    run intent '^OK$' python3 -B tests/test_radio.py
    for test in forecast voyage safety survey lab inquiry lessons; do
        run "$test" '0 failures' "$godot_bin" --headless --path game --script "../tests/$test.gd" --quit-after 1500
    done
    for bridge in helm school; do
        run "$bridge" '^PASS: .*0 errors' "$godot_bin" --headless --path game --script "../tests/$bridge.gd" --quit-after 3800
    done
fi
if [ "$mode" = endurance ]; then
    run endurance 'PASS: 24 consecutive voyages' "$godot_bin" --path game --audio-driver Dummy \
        --resolution 1280x720 --script ../tests/endurance.gd --quit-after 18000 -- 24
    exit
fi
if [ "$mode" != fast ]; then
    run fireworks '^PASS: 36' "$godot_bin" --path game --audio-driver Dummy --resolution 1280x720 \
        --script ../tests/ending.gd --quit-after 200
    run classrooms '^PASS: .*0 errors' "$godot_bin" --path game --audio-driver Dummy --resolution 1366x768 \
        --script ../tests/lobby.gd --quit-after 420
    run controller '^PASS: .*0 errors' "$godot_bin" --path game --audio-driver Dummy --resolution 1366x768 \
        --script ../tests/pad.gd --quit-after 3800
    run workshop '^PASS: .*0 errors' "$godot_bin" --path game --audio-driver Dummy --resolution 1366x768 \
        --script ../tests/workshop.gd --quit-after 2800
    run radio '^PASS: .*0 errors' "$godot_bin" --path game --audio-driver Dummy --resolution 1366x768 \
        --script ../tests/radio.gd --quit-after 2000
    run island-scenes '^PASS: .*0 errors' "$godot_bin" --path game --audio-driver Dummy --resolution 1366x768 \
        --script ../tests/school.gd --quit-after 2200
    run boatyard '^PASS: .*0 errors' "$godot_bin" --path game --audio-driver Dummy --resolution 1366x768 \
        --script ../tests/yard.gd --quit-after 1000
    for n in 1 5 10; do
        for route in voyage survey challenge; do
            game "$n" "$route" 1366x768
        done
    done
fi
if [ "$mode" = extended ]; then
    for n in 2 3 4 6 7 8 9; do game "$n" voyage 1280x720; done
    for size in 800x450 1024x768 1920x1080 1680x720; do
        game 1 voyage "$size"
        game 10 survey "$size"
    done
fi
echo "Passed the $mode suite."
