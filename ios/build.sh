#!/bin/sh
# Blood owns the entry point. clang only links the arm64 simulator archive.
set -eu
cd "$(dirname "$0")/.."
export PATH="$HOME/.blood/bin:$PATH"
case "$#:${1:-}" in
    0:) ;;
    1:clean)
        store=$(mktemp -d)
        trap 'rm -rf "$store"' EXIT
        export BLOOD_OBJ_CACHE=0
        set -- --db "$store"
        ;;
    *) echo "usage: sh ios/build.sh [clean]" >&2; exit 2 ;;
esac
app=build/ios/BloodKit.app
rm -rf "$app"
mkdir -p "$app"
cp ios/Info.plist "$app/"
# The native test linker roots all exports. Stage UIKit only for this target.
src=build/ios/src
rm -rf "$src"
mkdir -p "$src/kit" "$src/ios"
sed '/^    unloaded:/d; /^    entry:/d' package.blood > "$src/package.blood"
cp package.lock "$src/"
cp kit/*.blood "$src/kit/"
cp ios/*.blood examples/backdrops.blood examples/game_scenes.blood "$src/ios/"
(
    cd "$src"
    blood check kit/*.blood ios/*.blood
    blood lint kit/*.blood ios/*.blood
    blood "$@" build bloodkit --release --target ios-sim-arm64 --emit staticlib -o ../kit.a
)
xcrun --sdk iphonesimulator clang -target arm64-apple-ios17.4-simulator \
    -Wl,-e,_bk_start build/ios/kit.a -framework UIKit -framework Foundation \
    -framework Metal -framework QuartzCore -framework CoreText -framework CoreGraphics \
    -framework CoreFoundation -lobjc -o "$app/bloodkit"
codesign --force --sign - "$app"
