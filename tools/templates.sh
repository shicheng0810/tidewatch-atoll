#!/bin/bash
# Keep the Godot installation unchanged. Only stage the requested official release templates.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .cache
cd .cache
file=Godot_v4.7.2-stable_export_templates.tpz
digest=ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079
if [ ! -f "$file" ]; then
  curl -fLsS --retry 3 -C - "https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/$file" -o "$file.part"
  mv "$file.part" "$file"
fi
echo "$digest  $file" | shasum -a 512 -c -
unzip -l "$file" | grep -E "macos|windows_release_x86_64|linux_release.x86_64|web_nothreads_release|version.txt"
unzip -qo "$file" templates/macos.zip templates/windows_release_x86_64.exe templates/linux_release.x86_64 templates/linux_release.arm64 templates/web_nothreads_release.zip templates/version.txt
