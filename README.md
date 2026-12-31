# BloodKit

Direct to Metal in Blood 🩸

![BloodKit’s aurora and particle swarm with a frosted glass performance panel](docs/screenshot.png)

BloodKit is a native macOS demo that draws generative visuals and its entire interface
with Metal. An aurora moves across a star field while 20,000 particles respond to the
cursor. A frosted glass HUD shows the frame rate, particle count and CPU time per frame.

Move the cursor to gather particles into a ring. Hold the mouse button to scatter them.
Press Escape or Command-Q to quit.

## Build and run

You'll need an Apple silicon Mac running macOS 15 or later, Xcode Command Line Tools
and [Blood](https://blood-lang.org) 0.0.28 ([changelog](https://blood-lang.org/changelog)). The build script looks in `~/.blood/bin`
first. The first build may need network access to fetch Blood's `objc` package.

From the repository root, run

```sh
sh build.sh
open build/BloodKit.app
```

The script signs the app locally. The bundle is not notarized.

For smaller starting points, try the [standalone examples](examples/README.md)
for a mouse-driven plasma shader, a flow-field painting, an interactive glass panel
and two animated game HUDs.

To rebuild from scratch and run the tests, keep the desktop unlocked and the smoke
test window visible for 12 seconds.

```sh
export PATH="$HOME/.blood/bin:$PATH"
sh build.sh clean
BLOOD_NO_VERDICT_CACHE=1 blood test
sh smoke.sh
```

See [AGENTS.md](AGENTS.md) for the source map, toolchain setup and type-checking commands.
The [BloodKit agent skill](skills/bloodkit/SKILL.md) walks through a frame and shows
how to change the sky, add a HUD row, tune the swarm and display a different reading.

## Run the game HUDs on iOS Simulator

The Arena and Racing HUDs also run on arm64 iPhone and iPad simulators, using UIKit
and the same Metal renderer. This needs full Xcode with an iOS Simulator runtime of
17.4 or later. Pick a simulator UDID from the list.

```sh
xcrun simctl list devices available
udid='<simulator UDID>'
sh ios/build.sh
xcrun simctl bootstatus "$udid" -b
xcrun simctl install "$udid" build/ios/BloodKit.app
xcrun simctl launch --terminate-running-process --console-pty "$udid" com.rastreus.bloodkit.ios --landscape
```

Add `--racing` for the second scene. The HUDs combine a radar, crosshair, segmented
meters and a race readout, laid out inside UIKit's safe area.

| Simulator | Scene | Frame rate | HUD CPU per frame | GPU errors |
| --- | --- | ---: | ---: | ---: |
| iPhone 17 | Arena | 60.01 fps | 0.0145 ms | 0 |
| iPhone 17 | Racing | 59.99 fps | 0.0147 ms | 0 |
| iPad Pro 11-inch (M5) | Arena | 60.00 fps | 0.0117 ms | 0 |
| iPad Pro 11-inch (M5) | Racing | 60.00 fps | 0.0121 ms | 0 |

HUD CPU covers layout and Metal encoding for the overlay, not the whole frame. These
are Simulator results on the Mac described below. Physical iOS devices are untested.
[BloodKit on iOS Simulator](docs/ios.md) covers the entry point, build, HUD components
and measurement method.

[Using BloodKit from another app](docs/embedding.md) covers drawing in a layer your own app
owns, with a scene and HUD, a finished one-bit picture, or pages of set type.

## How it works

All application logic is in Blood. Blood 0.0.28 can call Objective-C methods and C
functions directly through typed `extern service` declarations. BloodKit uses these
declarations to reach AppKit, Metal and CoreText without a native shim.

AppKit provides a window and events. The window's content view hosts a single
`CAMetalLayer`. Blood runs the event loop, advances the particle simulation and lays
out the HUD. CoreText draws glyphs into an atlas so Metal can render the text alongside
the rest of the interface. There are no SwiftUI controls or AppKit subviews for the HUD.

The reusable modules live in [kit/](kit/). [main.blood](main.blood) connects the demo to
the window loop. [hud.blood](hud.blood) describes the panel using a header, divider and
rows, then draws the last 57 frame intervals. It reuses the label geometry between
readings and updates the chart every frame.

At launch, Metal compiles the demo's [aurora and swarm](aurora.blood) together with
the [shared shaders](kit/shaders.blood). Each frame, it draws the sky and particles
into a floating-point texture, then downsamples and blurs it.
The final pass uses that same blur for the aurora's glow and the glass behind the text.
The panel refracts the scene at its rim while the lettering stays sharp.

## Frame performance

The window targets 60 fps and pauses when occluded. To profile the renderer without
a visible window, run the built executable directly.

```sh
build/BloodKit.app/Contents/MacOS/bloodkit --profile
```

The profiler runs the demo at a fixed 1/60 s step with 20,000 particles, a centered
cursor and a 2200 × 1440 offscreen target. It warms up for 60 frames, then measures
600 frames, waiting for each submission to finish. CPU time is elapsed time outside
explicit waits. GPU time comes from completed Metal command buffers. The total
includes synchronization. Use a visible window to measure the displayed frame rate.

| Per frame | Baseline (`ee038a4`) | Refactored (`46129e4`) |
| --- | ---: | ---: |
| CPU | 0.190 ms | 0.096 ms |
| GPU | 1.288 ms | 1.291 ms |
| Total with waits | 1.872 ms | 1.794 ms |
| Particle upload | 640,000 bytes | 480,000 bytes |

Timings are medians of five interleaved runs per revision on an M3 Max running
macOS 27.3 with Blood 0.0.25. The baseline adds profiling to the original renderer.
Keeping spring anchors on the CPU reduced the particle stride from 32 to 24 bytes.
Both revisions reported zero Blood heap allocations during measurement and zero GPU
errors. These runs were offscreen because the desktop was locked.

In a later run on an unlocked desktop, the app drew 710 frames in 12 seconds
(59.1 fps) with zero GPU errors. The
[verification record](docs/verification-2026-12-27.md) covers the app, the examples
and the simulators.

## Size and build time

| Measurement | Result |
| --- | ---: |
| Executable inside the signed app bundle | 252,112 bytes |
| Clean build | 1.12 s |
| Rebuild after a one-line edit | 0.78 s |

Build times are medians of five wall-clock runs on the same machine, including
local signing. Each `sh build.sh clean` used an empty Blood store with object caching
disabled. Incremental builds used a warm default store with a one-line edit to
`SWIRL` in `swarm.blood` before each `sh build.sh`. The `objc` package was
already downloaded and the standard library ships precompiled.

[Blood against a Swift reference](bench/RESULTS.md) compares the demo with a plain Swift port
of itself on speed, size, source and build time.

## Credits and origins

Oskar Groth's [ZeroKit](https://oskargroth.com/blog/zerokit-metal-ui) inspired BloodKit.
BloodKit is an independent re-imagining of that concept in Blood. It is not a port and
has no affiliation with ZeroKit or Oskar Groth.

Built with the [Blood language](https://blood-lang.org).

## License

[MIT](LICENSE)
