#!/bin/sh
# Opens the built app for 12 seconds and fails unless it lives, draws, and leaves cleanly.
# `sh smoke.sh shot.png` also takes a picture of its window, and of nothing else.
set -eu
cd "$(dirname "$0")"
name=BloodKit
case "${1:-}" in
    plasma|flow|controls|arena|racing) name=$1; shift ;;
esac
log=$(mktemp)
trap 'rm -f "$log"' EXIT
"build/$name.app/Contents/MacOS/bloodkit" --seconds 12 2>"$log" &
pid=$!
sleep 10.5
kill -0 "$pid" || { cat "$log"; echo "smoke: it died within 10 seconds" >&2; exit 1; }
if [ $# -gt 0 ]; then
    /usr/sbin/screencapture -x -o -l"$(sed -n 's/^window //p' "$log")" "$1"
fi
wait "$pid" || { cat "$log"; echo "smoke: it did not leave cleanly" >&2; exit 1; }
cat "$log"
grep -q ' 0 GPU errors' "$log" || { echo "smoke: expected zero GPU errors" >&2; exit 1; }
frames=$(sed -n 's/ frames in.*//p' "$log")
[ "$frames" -gt 300 ] || {
    echo "smoke: expected more than 300 frames. Keep the window visible on an unlocked desktop." >&2
    exit 1
}
echo "smoke: ok"
