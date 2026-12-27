# Blood on iOS Simulator

**Phase A passed.** A Blood executable drew an orbiting teal ring on the
iPhone 17 (1206 × 2622) and iPad Pro 11-inch M5 (1668 × 2420) simulators.
Both reached 121 submissions with zero GPU errors on iOS 27.3, Xcode 27.3
(27C47), Apple silicon and Blood 0.0.25. These are simulator observations only.

## Reproduce

Use a simulator UDID from the list. Skip boot if it is already running.

```sh
xcrun simctl list devices available
udid='<simulator UDID>'
xcrun simctl bootstatus "$udid" -b
sh ios/build.sh clean
xcrun simctl install "$udid" build/ios/BloodKit.app
xcrun simctl launch --terminate-running-process --console-pty "$udid" com.rastreus.bloodkit.ios
```

In another terminal with the same UDID, capture a frame with
`xcrun simctl io "$udid" screenshot build/ios/frame.png` and stop with
`xcrun simctl terminate "$udid" com.rastreus.bloodkit.ios`.

## Route

- Blood's Apple app targets require a static archive. The compiler reserves
  `main`, so [the host](../ios/host.blood) exports `bk_start(argc, argv)`.
  [The build](../ios/build.sh) uses `--emit staticlib --target ios-sim-arm64`,
  then the simulator SDK's clang driver links the archive, libobjc and Apple
  frameworks with `-Wl,-e,_bk_start`. No shim or Xcode project is involved.
  The arm64 simulator deployment floor is 17.4. The script signs locally.
- Blood's native test linker includes exports even when a test never calls
  them. With UIKit in the macOS build, tests failed to link UIApplicationMain,
  UIWindow and UIViewController. The manifest unloads ios/ on macOS. The script
  stages kit/ and ios/ under build/ios/src with the same dependency lock and
  symbol list, dropping the exclusion and desktop entry. It checks and lints
  that source set before building.
- Typed extern calls register the app and scene classes. The scene manifest
  names BloodScene. Its methods use typed function pointers to Blood exports.
  UIApplicationMain runs UIKit. The scene delegate creates one UIWindow and
  adds a CAMetalLayer to the root controller's view. The view's trait collection
  supplies displayScale. Its contentScaleFactor returned 1 on the phone.
- CADisplayLink requests 60 Hz. A condition lock passes one pending snapshot
  to a dedicated NSThread, which owns the renderer and drains it on disconnect.
  The simulator threw an unrecognized selector exception for
  `-[MTLSimCommandBuffer presentDrawable:afterMinimumDuration:]`.
  Use `presentDrawable:` with the display link. AppKit retains its own pacing.
