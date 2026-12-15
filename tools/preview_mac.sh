#!/bin/bash
# Preview the exact signed package outside a file-provider managed folder.
# The children of this directory are cache entries and contain no classroom data.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
fail_preview() {
    printf '%s\n' "$1" >&2
    exit 1
}
[ "$(uname -s)" = Darwin ] || fail_preview 'Use this launcher on a Mac.'
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' game/project.godot)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail_preview 'Cannot determine the local build version.'
case "${1:-}" in
    game)
        dir=build/release/$version
        zip="Tidewatch-Atoll-$version-macOS.zip"
        name="Tidewatch Atoll"
        ;;
    classroom)
        [ "$(uname -m)" = arm64 ] || fail_preview 'Tidewatch Classroom requires an Apple silicon Mac.'
        dir=build/classroom/$version/macOS-AppleSilicon
        zip="Tidewatch-Classroom-$version-macOS-AppleSilicon.zip"
        name="Tidewatch Classroom"
        ;;
    *) fail_preview 'Usage: tools/preview_mac.sh game|classroom [--verify]' ;;
esac
[ -z "${2:-}" ] || [ "$2" = --verify ] || fail_preview 'The only optional argument is --verify.'
[ -f "$dir/$zip" ] && [ -f "$dir/SHA256SUMS" ] || fail_preview 'Build the matching archive and SHA256SUMS first.'
expected=$(awk -v file="$zip" '$2 == file { print $1 }' "$dir/SHA256SUMS")
[[ "$expected" =~ ^[a-f0-9]{64}$ ]] || fail_preview 'A unique checksum entry is required.'
cache="$HOME/Library/Caches/local.tidewatch.preview"
dest="$cache/$1-$version-$expected"
app="$dest/$name.app"
[ ! -L "$cache" ] && [ ! -L "$dest" ] || fail_preview 'The preview cache path is invalid.'
if [ ! -d "$dest" ]; then
    printf '%s\n' "Preparing $name ${version}. Please wait while the archive is extracted."
    actual=$(/usr/bin/shasum -a 256 "$dir/$zip"|awk '{print $1}')
    [ "$actual" = "$expected" ] || fail_preview 'The archive differs from its recorded checksum. Rebuild it before trying again.'
    mkdir -p "$cache"
    work=$(mktemp -d "$cache/.install.XXXXXXXX")
    /usr/bin/ditto -x -k "$dir/$zip" "$work"
    /usr/bin/codesign --verify --deep --strict "$work/$name.app"
    # Rename the verified extraction in the same directory. Another local
    # launch may have prepared the same signed build in the meantime.
    if [ ! -d "$dest" ]; then mv -n "$work" "$dest"; fi
fi
[ -x "$app/Contents/MacOS/$name" ] || fail_preview 'The app in the cache is incomplete.'
[ "$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = "$version" ] || fail_preview 'The project and app versions differ.'
/usr/bin/codesign --verify --deep --strict "$app" || fail_preview 'The signature could not be verified. The app will stay closed.'
if [ "${2:-}" = --verify ]; then
    printf '%s\n' "$app"
else
    exec /usr/bin/open "$app"
fi
