#!/bin/bash
# Source from the project root before import, playtesting or export.
# Use a deliberately installed project copy if a system editor updates.
godot_bin="$PWD/.cache/engine/4.7.2/bin/godot"
if [[ -n "${GODOT:-}" ]]; then
    godot_bin="$GODOT"
elif [[ ! -x "$godot_bin" ]]; then
    godot_bin=godot
    if ! command -v godot >/dev/null && [[ "$(uname -s)" == Darwin ]]; then
        for binary in /Applications/Godot.app/Contents/MacOS/Godot /opt/homebrew/bin/godot /usr/local/bin/godot; do
            if [[ -x "$binary" ]]; then godot_bin="$binary"; break; fi
        done
    fi
fi
if ! godot_bin=$(command -v "$godot_bin"); then
    echo "Godot 4.7.2 not found. Set GODOT to its executable." >&2
    return 2
fi
if [[ "$godot_bin" != /* ]]; then godot_bin="$PWD/$godot_bin"; fi
if [[ "$("$godot_bin" --version)" != 4.7.2.stable.* ]]; then
    echo "Need Godot 4.7.2. Check GODOT or $godot_bin." >&2
    return 2
fi
