#!/bin/sh
# Builds build/BloodKit.app. `sh build.sh clean` builds from nothing: an empty store, no cached objects.
set -eu
cd "$(dirname "$0")"
export PATH="$HOME/.blood/bin:$PATH"
app=build/BloodKit.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
case "${1:-}" in
"") blood build bloodkit.main -o "$app/Contents/MacOS/bloodkit" ;;
clean)
    store=$(mktemp -d)
    trap 'rm -rf "$store"' EXIT
    BLOOD_OBJ_CACHE=0 blood --db "$store" build bloodkit.main -o "$app/Contents/MacOS/bloodkit"
    ;;
*) echo "usage: build.sh [clean]" >&2; exit 2 ;;
esac
codesign --force --sign - "$app"
