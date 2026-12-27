# BloodKit on iOS Simulator

The Arena and Racing game HUDs run on arm64 iPhone and iPad simulators. UIKit owns
the app lifecycle, Blood lays out each frame and the same `kit/` renderer used on
macOS draws it with Metal. There is no Swift, C or Objective-C source and no Xcode
project.

![Arena on an iPhone 17 simulator, with a radar, score, health, ammunition and crosshair](ios-iphone-arena.jpg)

![Racing on an iPad Pro 11-inch simulator, with lap, position, lap time, radar and speed](ios-ipad-racing.jpg)

Everything here was observed in Simulator on a Mac. Physical devices are untested.
The build has no device target, provisioning or distribution signing.

## Build and run

You need the [BloodKit setup](../README.md#build-and-run) plus full Xcode with an iOS
Simulator runtime of 17.4 or later. The work was verified with Xcode 27.3 (27C47) and
iOS 27.3. Run commands from the repository root and pick a UDID from the list.

```sh
xcrun simctl list devices available
udid='<simulator UDID>'
sh ios/build.sh
xcrun simctl bootstatus "$udid" -b
xcrun simctl install "$udid" build/ios/BloodKit.app
xcrun simctl launch --terminate-running-process --console-pty "$udid" com.rastreus.bloodkit.ios --landscape
```

One arm64 bundle serves both iPhone and iPad. `sh ios/build.sh clean` builds it from
an empty Blood store with object caching disabled. Open the Simulator app to watch.
The launch command stays attached and prints the target size, safe insets and quad
count after each resize. Add these arguments after the bundle identifier.

| Argument | Effect |
| --- | --- |
| none | Arena in the current orientation |
| `--racing` | Racing instead of Arena |
| `--landscape` | Ask UIKit for landscape |
| `--measure` | Warm up for 120 frames, time 600 and print one result line |
| `--proof` | The original orbiting ring, without a HUD |

Capture a frame or stop the app from another terminal with the same `udid`.

```sh
xcrun simctl io "$udid" screenshot build/ios/frame.png
xcrun simctl terminate "$udid" com.rastreus.bloodkit.ios
```

## Route

**Entry point.** Blood's Apple app targets require a static archive and the compiler
reserves `main`. [The host](../ios/host.blood) exports `bk_start(argc, argv)`, which
registers the app and scene delegate classes and calls `UIApplicationMain`. The linker
makes `_bk_start` the executable's entry point. `BloodScene` is named in the scene
manifest in [Info.plist](../ios/Info.plist). Its methods are Blood exports passed to
`class_addMethod` as typed function pointers.

**Declarations.** `extern service UIKit` in the host declares the UIKit, Foundation,
display link and Objective-C runtime calls. The Metal and CoreText declarations come
from `kit/` unchanged, apart from an added `presentDrawable:`. Every symbol is listed in
`package.blood`.

**Build arrangement.** Blood's native test linker includes exports even when no test
calls them, so UIKit exports would break the macOS tests. The manifest marks `ios/` as
unloaded on macOS. [The build](../ios/build.sh) stages `kit/`, `ios/` and the two shared
scene files under `build/ios/src` with the same dependency lock and symbol list, minus
the exclusion and the desktop entry. It checks and lints that set, then emits a static
archive with `--emit staticlib --target ios-sim-arm64`. The simulator SDK's clang only
links the archive with Apple's frameworks and `-Wl,-e,_bk_start`. The script signs
locally. The deployment floor is 17.4.

**Frames.** The scene delegate creates one `UIWindow` and adds a `CAMetalLayer` to the
root controller's view. `CADisplayLink` requests 60 Hz on the main thread. Each tick
offers the view size, display scale and safe-area insets through a condition lock that
holds one pending snapshot, so the main thread never waits for a drawable. A dedicated
`NSThread` owns the renderer and drains it when the scene disconnects.

Three platform details shaped this code.

- `-[MTLSimCommandBuffer presentDrawable:afterMinimumDuration:]` throws an unrecognized
  selector exception. The iOS host presents with `presentDrawable:` and lets the
  display link set the pace. macOS keeps its own pacing.
- The view's `contentScaleFactor` returned 1 on the phone. The host reads
  `displayScale` from the trait collection.
- iPadOS ignored the landscape request until `Info.plist` set `UIRequiresFullScreen`.

## HUD components

[kit/game.blood](../kit/game.blood) appends to the same `Vec<Quad>` as the glass panel.
The radar and crosshair are one quad each, drawn by the shared panel shader.

| Component | What it draws |
| --- | --- |
| `Insets`, `GameArea.fit` | Safe rectangle and a zoom of at most 1.35 that shrinks to keep instruments apart. Returns `.None` if the insets leave no room. |
| `GameArea.place` | Maps quads from local units into the safe rectangle and snaps letters to pixels. Call it once, after the overlay is laid out. |
| `tile` | A solid rectangle with an optional corner radius |
| `meter` | Ten cells with a continuous partial fill, for health, stamina or boost |
| `radar` | A sweeping disc with player-relative `Contact` dots. Contacts beyond the unit disc are dropped. |
| `crosshair` | A sight that opens with recoil and lights four diagonal strokes on a hit |
| `RaceOrder.draw` | Lap and position counters in a 180 by 64 plate |

[examples/game_scenes.blood](../examples/game_scenes.blood) composes them. Arena has a
radar, score and clock, health and stamina, ammunition and a crosshair. Racing has lap
and position, lap time and progress, a radar, and speed, gear and boost. The crosshair
stays on the center of the view when the safe insets are uneven. The procedural
backgrounds are in [examples/backdrops.blood](../examples/backdrops.blood). Game values
are animated from the clock and there is no touch input.

The macOS versions share all of this. Both hosts report the covered edges in `gpu.safe`,
from UIKit's safe area here and from the title bar on macOS. See the
[examples](../examples/README.md).

To draw from an app that already has its own host, read
[Using BloodKit from another app](embedding.md).

## Measurements

```sh
sh ios/build.sh clean
sh ios/measure.sh "$udid" --landscape
```

[The script](../ios/measure.sh) boots the simulator if needed, runs Arena then Racing
and fails on a missing HUD, an incomplete sample, the wrong orientation or any GPU
error. Logs and screenshots go to `build/ios/<UDID>/landscape/`, or `portrait/` without
the flag. The iPad's landscape screenshots keep the panel's portrait pixel layout.
Measure one simulator at a time and let a newly created one finish its first-boot work.

| Simulator | Target | Scene | Frame rate | HUD CPU per frame | Of which layout | GPU errors |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| iPhone 17 | 2622 × 1206 | Arena | 60.01 fps | 0.0145 ms | 0.0101 ms | 0 |
| iPhone 17 | 2622 × 1206 | Racing | 59.99 fps | 0.0147 ms | 0.0107 ms | 0 |
| iPad Pro 11-inch (M5) | 2420 × 1668 | Arena | 60.00 fps | 0.0117 ms | 0.0083 ms | 0 |
| iPad Pro 11-inch (M5) | 2420 × 1668 | Racing | 60.00 fps | 0.0121 ms | 0.0087 ms | 0 |

Each row is one 600-frame run in landscape on an M3 Max with macOS 27.3, Xcode 27.3,
iOS 27.3 and Blood 0.0.25. Every run reported zero Blood heap allocations. HUD CPU
varies with the state of the Mac. Two earlier phone passes on a busy machine measured
0.0045 to 0.0085 ms, so read these as roughly 0.005 to 0.015 ms rather than comparing
rows.

HUD CPU is the mean per frame of render-thread CPU time spent on layout, copying quads
and encoding the HUD draw. It excludes the scene and blur passes, drawable
acquisition, GPU waits and UIKit's main thread. Layout is the part spent building quads.
These are Simulator results from a Mac GPU and CPU. They do not predict device
performance.
