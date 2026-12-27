#!/bin/sh
# Build and sign a local app. Clean builds use an empty store and no cached objects.
set -eu
cd "$(dirname "$0")"
export PATH="$HOME/.blood/bin:$PATH"
case "$#:${1:-}" in
    0:) ;;
    1:clean)
        store=$(mktemp -d)
        trap 'rm -rf "$store"' EXIT
        export BLOOD_OBJ_CACHE=0
        set -- --db "$store"
        ;;
    *) echo "usage: build.sh [clean]" >&2; exit 2 ;;
esac

app=build/BloodKit.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
blood "$@" build bloodkit.main -o "$app/Contents/MacOS/bloodkit"
codesign --force --sign - "$app"
