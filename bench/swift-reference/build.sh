#!/bin/sh
# Build and sign the Swift reference. Every build is a whole-module release build from nothing.
set -eu
cd "$(dirname "$0")"
app=build/BloodKitSwift.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp ../../Info.plist "$app/Contents/"
plutil -replace CFBundleName -string BloodKitSwift "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string com.rastreus.bloodkit.swift "$app/Contents/Info.plist"
swiftc -O -whole-module-optimization -swift-version 6 -default-isolation MainActor \
    -target arm64-apple-macos15.0 Sources/*.swift -o "$app/Contents/MacOS/bloodkit"
strip "$app/Contents/MacOS/bloodkit"
codesign --force --sign - "$app"
