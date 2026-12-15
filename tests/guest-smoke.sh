#!/bin/bash
# Runs inside an isolated Linux test guest only. Input is scoped to our own
# disposable Xvfb display and the game window there.
set -eu
if [ "${1:-}" != inside-xvfb ]; then
    test "$(uname -s)" = Linux
    work=$(mktemp -d /var/tmp/tidewatch-qa.XXXXXXXX)
    echo "$work"
    mkdir "$work/unpacked"
    unzip -q "$1" -d "$work/unpacked"
    export TW_QA_TMP="$work"
    exec xvfb-run -a -s "-screen 0 1200x760x24 -nolisten tcp" bash "$0" inside-xvfb
fi
cd "$TW_QA_TMP/unpacked"
export HOME="$TW_QA_TMP/profile"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_CACHE_HOME="$HOME/.cache"
export XDG_RUNTIME_DIR="$HOME/run"
export LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=3
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
openbox --config-file /etc/xdg/openbox/rc.xml >../wm.log 2>&1 &
wm=$!
trap 'kill "$wm" 2>/dev/null || true' EXIT
if [ -e TidewatchAtoll.exe ]; then
    export WINEDEBUG=-all
    export WINEPREFIX="${QA_PREFIX:-$HOME/wine64}"
    export WINEDLLOVERRIDES="mscoree,mshtml="
    /usr/lib/wine/wine64 cmd /c ver >../wineversion.txt 2>../wineboot.log
    engine=(/usr/lib/wine/wine64 "$PWD/TidewatchAtoll.exe")
elif [ -e TidewatchAtoll.arm64 ]; then
    engine=(./TidewatchAtoll.arm64)
elif [ "${QA_QEMU:-0}" = 1 ]; then
    engine=(qemu-x86_64 ./TidewatchAtoll.x86_64)
else
    engine=(./TidewatchAtoll.x86_64)
fi
if [ "${QA_OPENGL:-0}" = 1 ]; then engine+=(--rendering-driver opengl3); fi
"${engine[@]}" --audio-driver Dummy --resolution 960x540 --position 45,60 --max-fps 30 >../game.log 2>&1 &
game=$!
target=""
for _ in {1..110}; do
  if ! kill -0 "$game" 2>/dev/null; then tail -c 480 ../game.log;exit 1;fi
  target=$(xdotool search --onlyvisible --name '^Tidewatch Atoll$' 2>/dev/null |tail -1)
  if [ -n "$target" ]; then break; fi
  sleep .6
done
[ -n "$target" ]
echo "window $target"
xdotool windowactivate --sync "$target"
xdotool getwindowgeometry "$target"
# Warm up the software shader compiler on first launch.
sleep "${WARMUP:-8}"
shot() {
    sleep "${STEP:-1.5}"
    # Wait for actual frames. On translated CPUs the window sometimes appears
    # many seconds before Mesa finishes its first shader compilation.
    for _ in {1..230}; do
        if ! kill -0 "$game" 2>/dev/null; then return 1; fi
        xwd -silent -id "$target" -out "../$1.xwd"
        if python3 - "$1" <<'PY_FRAME'
import pathlib, struct, sys
stage = sys.argv[1]
data = pathlib.Path("../" + stage + ".xwd").read_bytes()
h = struct.unpack(">25I", data[:100])
assert (h[4], h[5], h[7], h[11]) == (960, 540, 0, 32)
def sample(x, y, expected):
    offset = h[0] + h[19] * 12 + h[12] * y + 4 * x
    value = data[offset:offset+3][::-1]
    return max(abs(a-b) for a, b in zip(value, bytes.fromhex(expected))) < 8
# Sample the flat fill of each distinct button, away from changing captions.
states = {
    "title": [(126, 291, "ffbf3b")],
    "continue": [(310, 330, "ffbf3b"), (410, 411, "fff6d9")],
    "choice": [(45, 180, "fffbee"), (298, 334, "fff6d9")],
    "picked": [(45, 180, "fffbee"), (298, 334, "ffbf3b")],
    "rain": [(92, 334, "087d83"), (128, 392, "ffbf3b")],
    "pause": [(320, 211, "ffbf3b"), (507, 333, "fff6d9")],
    "leave": [(320, 211, "fffbee"), (507, 333, "ff7659")],
}
states.update(back=states["title"], quit=states["leave"])
sys.exit(0 if all(sample(*pixel) for pixel in states[stage]) else 1)
PY_FRAME
        then
            echo "rendered $1"
            # Allow the screen's input guard to elapse, including under emulation.
            if [ "${QA_QEMU:-0}" = 1 ]; then
                case "$1" in
                    choice) sleep 28 ;;
                    quit) sleep 22 ;;
                    *) sleep 8 ;;
                esac
            elif [ -e TidewatchAtoll.exe ]; then
                if [ "$1" = choice ]; then sleep 10; else sleep 3; fi
            else
                sleep .75
            fi
            return 0
        fi
        sleep .65
    done
    echo "FAIL missing $1 screen" >&2
    return 1
}
click() {
    xdotool mousemove --sync --window "$target" "$1" "$2"
    if [ "${QA_QEMU:-0}" = 1 ] || [ -e TidewatchAtoll.exe ]; then
        xdotool mousedown 1
        sleep .45
        xdotool mouseup 1
    else
        xdotool click --delay 130 1
    fi
}
shot title
click 216 294
if [ "${QA_RESUME:-0}" = 1 ]; then
    # This check reopens the first run's profile and its confirmed result.
    # A second invitation to cast the same vote would lose prior progress.
    if [ ! -e ../saved-rain.xwd ]; then cp ../rain.xwd ../saved-rain.xwd; fi
    shot continue
    click 473 333
else
    shot choice
    click 339 326
    shot picked
    click 247 389
fi
shot rain
if [ "${QA_RESUME:-0}" = 1 ]; then
    python3 - <<'PY_RESTORE'
import pathlib, struct
def feedback(name):
    data = pathlib.Path("../" + name + ".xwd").read_bytes()
    h = struct.unpack(">25I", data[:100])
    assert (h[4], h[5], h[7], h[11]) == (960, 540, 0, 32)
    # Compare all the text and the outcome on the opaque part of the card.
    start = h[0] + h[19] * 12 + 54 * 4
    return b"".join(data[start+y*h[12]:start+y*h[12]+380*4] for y in range(124, 364))
before = feedback("saved-rain")
after = feedback("rain")
assert len(before) == len(after) == 380 * 240 * 4
# Text anti-aliasing may round a channel by one level. Keep a hard limit
# on both the largest change and the fraction of different pixels.
changes = [abs(a - b) for a, b in zip(before, after)]
pixels = sum(any(changes[i:i+4]) for i in range(0, len(changes), 4))
print("Feedback pixels differing:", pixels, "of", len(before)//4, "max channel delta:", max(changes))
assert max(changes) <= 1 and pixels <= 0.001 * len(before) / 4
print("Restored the same confirmed result and explanation.")
PY_RESTORE
fi
xdotool key Escape
shot pause
click 362 399
shot leave
click 582 345
shot back
xdotool key Escape
shot quit
click 583 343
# A translated renderer can take several seconds to draw a single frame.
# Keep a final frame if the game never processes the click. A forced close
# must not satisfy the exit check.
for _ in {1..90}; do
    if ! kill -0 "$game" 2>/dev/null; then break; fi
    sleep 1
done
if kill -0 "$game" 2>/dev/null; then
    xwd -silent -id "$target" -out ../stalled.xwd || true
    echo "FAIL still running after Quit game" >&2
    exit 1
fi
wait "$game"
echo "PASS game exited normally."
