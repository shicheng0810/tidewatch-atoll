#!/bin/bash
# Generate local release artifacts. Never uploads, installs or contacts a store.
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/engine.sh
if [ ! -f .cache/templates/version.txt ] || [ ! -x .cache/templates/linux_release.arm64 ]; then tools/templates.sh; fi
root="$PWD"
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' game/project.godot)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
releases="$root/build/release/$version"
stem="Tidewatch-Atoll-$version"
for field in short_version version file_version product_version; do
    suffix=""
    if [[ "$field" = file_version || "$field" = product_version ]]; then suffix=".0"; fi
    grep -Fqx "application/$field=\"$version$suffix\"" game/export_presets.cfg || {
        echo "Version mismatch in game/export_presets.cfg ($field)"; exit 1
    }
done
mkdir -p "$releases"
# Finder metadata in a synced Documents folder invalidates strict bundle checks.
# Sign, archive and round-trip the package outside that folder.
stage="$(mktemp -d "${TMPDIR:-/tmp}/tidewatch-build.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT

check_errors() {
    if grep -E 'ERROR:|SCRIPT ERROR:|SHADER ERROR:|Failed to export' "$1"; then exit 1; fi
}
export_one() {
    local platform="$1" dir="$stage/$2" dest="$stage/$2/$3" log="$root/build/$1.log"
    mkdir -p "$dir"
    "$godot_bin" --headless --path game --export-release "$platform" "$dest" >"$log" 2>&1 || {
        tail -40 "$log"; exit 1
    }
    check_errors "$log"
    test -e "$dest"
    local extra="$dir"
    if [ "$platform" = Mac ]; then
        extra="$dest/Contents/Resources"
    fi
    mkdir -p "$extra/licenses"
    cp licenses/*.txt "$extra/licenses/"
    if [ -f docs/QUICKSTART.txt ]; then cp docs/QUICKSTART.txt "$extra/"; fi
    if [ -f docs/CLASSROOM.md ]; then cp docs/CLASSROOM.md "$extra/"; fi
}
pack() {
    local platform="$1" suffix="$2" out="$stage/$stem-$2.zip"
    local dir="$stage/$platform"
    if [ "$platform" = mac ]; then
        local app="Tidewatch Atoll.app"
        codesign --force --sign - --timestamp=none "$dir/$app"
        codesign --verify --deep --strict "$dir/$app"
        local archs
        archs=$(lipo -archs "$dir/$app/Contents/MacOS/Tidewatch Atoll")
        [[ "$archs" == *arm64* && "$archs" == *x86_64* ]]
        for guide in QUICKSTART.txt CLASSROOM.md; do
            if [ -s "docs/$guide" ]; then cp "docs/$guide" "$dir/"; fi
        done
        ditto -c -k --norsrc --noextattr "$dir" "$out"
        ditto -x -k "$out" "$stage/check"
        codesign --verify --deep --strict "$stage/check/$app"
    else
        (cd "$dir"; zip -qrX "$out" . -x '*.DS_Store' '*/._*')
    fi
    unzip -tq "$out"
    # Only replace known build output after the archive passed all checks.
    if [ -e "$root/build/$platform" ]; then mv "$root/build/$platform" "$stage/old-$platform"; fi
    mv "$dir" "$root/build/$platform"
    mv "$out" "$releases/"
    printf "Built %s for %s\n" "$stem" "$suffix"
}
"$godot_bin" --headless --path game --import >build/import.log 2>&1
check_errors build/import.log
if [ "$#" -eq 0 ]; then set -- mac windows linux linux-arm web; fi
for p in "$@"; do
  case "$p" in
    mac) export_one Mac mac "Tidewatch Atoll.app"; pack mac macOS ;;
    windows)
      export_one Windows windows TidewatchAtoll.exe
      file "$stage/windows/TidewatchAtoll.exe" | grep 'PE32+.*x86-64'
      test -s "$stage/windows/TidewatchAtoll.pck"
      pack windows Windows-x64 ;;
    linux)
      export_one Linux linux TidewatchAtoll.x86_64
      file "$stage/linux/TidewatchAtoll.x86_64" | grep 'ELF 64-bit.*x86-64'
      test -x "$stage/linux/TidewatchAtoll.x86_64"
      test -s "$stage/linux/TidewatchAtoll.pck"
      pack linux Linux-x64 ;;
    linux-arm)
      export_one LinuxArm linux-arm TidewatchAtoll.arm64
      file "$stage/linux-arm/TidewatchAtoll.arm64" | grep 'ELF 64-bit.*aarch64'
      test -x "$stage/linux-arm/TidewatchAtoll.arm64"
      test -s "$stage/linux-arm/TidewatchAtoll.pck"
      pack linux-arm Linux-ARM64 ;;
    web)
      export_one Web web index.html
      test -s "$stage/web/index.pck"
      test -s "$stage/web/index.wasm"
      node tools/web-handles.mjs "$stage/web/index.js"
      node tests/handles.mjs "$stage/web/index.js"
      pack web Web ;;
    *) echo "Unsupported platform $p"; exit 2 ;;
  esac
done
(cd "$releases"; shasum -a 256 "$stem"-*.zip > SHA256SUMS; shasum -a 256 -c SHA256SUMS)
