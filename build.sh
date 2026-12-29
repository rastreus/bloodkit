#!/bin/sh
# Build and sign a local app. Clean builds use an empty store and no cached objects.
set -eu
cd "$(dirname "$0")"
export PATH="$HOME/.blood/bin:$PATH"
name=BloodKit
entry=bloodkit.main
case "${1:-}" in
    plasma|flow|controls|arena|racing|picture) name=$1; entry="bloodkit.$name.main"; shift ;;
esac
case "$#:${1:-}" in
    0:) ;;
    1:clean)
        store=$(mktemp -d)
        trap 'rm -rf "$store"' EXIT
        export BLOOD_OBJ_CACHE=0
        set -- --db "$store"
        ;;
    *) echo "usage: build.sh [plasma|flow|controls|arena|racing|picture] [clean]" >&2; exit 2 ;;
esac

app="build/$name.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
if [ "$name" != BloodKit ]; then
    plutil -replace CFBundleName -string "$name" "$app/Contents/Info.plist"
    plutil -replace CFBundleIdentifier -string "com.rastreus.bloodkit.$name" "$app/Contents/Info.plist"
fi
# The linker drops unused runtime code and does the vectorizing that --opt 1 leaves out.
blood "$@" build "$entry" --opt 1 --lto thin -o "$app/Contents/MacOS/bloodkit"
codesign --force --sign - "$app"
