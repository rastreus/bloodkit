#!/bin/sh
# Time 600 frames of each HUD scene on one simulator, then take its picture.
# Scenes run one after the other so they never compete for the host GPU.
set -eu
cd "$(dirname "$0")/.."
if [ "$#" -lt 1 ] || [ "$#" -gt 2 ] || [ "${2:---landscape}" != --landscape ]; then
    echo "usage: sh ios/measure.sh UDID [--landscape]" >&2
    exit 2
fi
app=build/ios/BloodKit.app
[ -x "$app/bloodkit" ] || { echo "measure: run sh ios/build.sh first" >&2; exit 1; }
device=$1
shift
bundle=com.rastreus.bloodkit.ios
orientation=portrait
[ "$#" -eq 0 ] || orientation=landscape
dir="build/ios/$device/$orientation"
mkdir -p "$dir"
xcrun simctl bootstatus "$device" -b >"$dir/boot.log" 2>&1 || { cat "$dir/boot.log" >&2; exit 1; }
xcrun simctl install "$device" "$app"
stop_scene() {
    xcrun simctl terminate "$device" "$bundle" >/dev/null 2>&1 || true
    wait "$pid" || true
}
for scene in Arena Racing; do
    log="$dir/$scene.log"
    if [ "$scene" = Racing ]; then set -- "$@" --racing; fi
    xcrun simctl launch --terminate-running-process --console-pty "$device" "$bundle" --measure "$@" >"$log" 2>&1 &
    pid=$!
    trap stop_scene EXIT
    seconds=0
    until grep -q "^$scene 600 frames," "$log"; do
        if ! kill -0 "$pid" 2>/dev/null || [ "$seconds" -ge 45 ]; then
            cat "$log" >&2
            echo "measure: $scene did not complete its sample" >&2
            exit 1
        fi
        sleep 1
        seconds=$((seconds + 1))
    done
    cat "$log"
    grep -Eq "^$scene .* [1-9][0-9]* quads" "$log" || { echo "measure: $scene drew no HUD" >&2; exit 1; }
    # iPadOS can decline a rotation, so check the last size drawn rather than trust the flag.
    size=$(sed -n "s/^$scene \([0-9]*\)x\([0-9]*\) .*/\1 \2/p" "$log" | tail -1)
    if [ "${size% *}" -gt "${size#* }" ]; then drawn=landscape; else drawn=portrait; fi
    [ "$drawn" = "$orientation" ] || { echo "measure: expected $orientation, drew $drawn" >&2; exit 1; }
    grep -q "^$scene 600 frames, .* 0 GPU errors" "$log" || { echo "measure: expected zero GPU errors" >&2; exit 1; }
    xcrun simctl io "$device" screenshot --type=jpeg "$dir/$scene.jpg" >/dev/null 2>&1
    [ -s "$dir/$scene.jpg" ] || { echo "measure: no $scene screenshot" >&2; exit 1; }
    echo "$dir/$scene.jpg"
    stop_scene
    trap - EXIT
done
echo "measure: ok"
