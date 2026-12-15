#!/bin/bash
# Open the current local Mac build. If only the sources are present, use Godot.
set -eu
cd "$(dirname "$0")"
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' game/project.godot)
if [ "$#" -gt 1 ] || [[ "$#" -eq 1 && "${1:-}" != --verify ]]; then
  echo 'Usage: Play Tidewatch.command [--verify]' >&2
  exit 2
fi
# Verification must never open the editor or a different version of the game.
if [ "${1:-}" = --verify ] || [ -f "build/release/$version/Tidewatch-Atoll-$version-macOS.zip" ]; then
  exec /bin/bash tools/preview_mac.sh game "$@"
fi
app="$PWD/build/mac/Tidewatch Atoll.app"
if [ -x "$app/Contents/MacOS/Tidewatch Atoll" ] && \
   [ "$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = "$version" ] && \
   codesign --verify --deep --strict "$app"; then
  exec /usr/bin/open "$app"
fi
# A clean checkout has no imported audio, fonts or global class cache yet.
source tools/engine.sh
"$godot_bin" --headless --path "$PWD/game" --import
exec "$godot_bin" --path "$PWD/game"
