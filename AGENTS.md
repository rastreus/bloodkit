# Working on BloodKit

BloodKit is a native macOS demo. Blood runs the event loop, simulates 20,000 particles
and lays out the HUD. Metal draws the whole scene, including the glass and text.
Two game HUDs built on the same kit also run on iOS Simulator through UIKit.

Start with the [BloodKit skill](skills/bloodkit/SKILL.md) to follow a frame
from input to presentation or try a change to the sky, HUD, swarm or stats.

## Set up

Use an Apple silicon Mac with macOS 15 or later, Xcode Command Line Tools and
[Blood](https://blood-lang.org) 0.0.30 ([changelog](https://blood-lang.org/changelog)). Run commands from the repository root.
The first build may need network access to fetch Blood's `objc` package.

```sh
export PATH="$HOME/.blood/bin:$PATH"
xcode-select -p
blood --version
blood toolchain list
```

If your installation is older or the pinned compiler is missing, install the exact
version from `package.blood`. Check the version again in this directory.

```sh
blood toolchain install 0.0.30
blood --version
```

`blood update --check` checks for a newer stable release without installing it.
Keep the project pin and the `objc` revision in `package.lock` in sync when upgrading.

## Where to work

The foundation lives in `kit/`. It shares the root package and `bloodkit` namespace
so one manifest controls all native symbols and capabilities. Keep dependencies
pointing from the demo into `kit/`. The kit must compile with a different consumer.

| Foundation | Responsibility |
| --- | --- |
| `kit/window.blood` | Window configuration, events, mouse, resize, title-bar insets, visibility and frame callback |
| `kit/stats.blood` | Half-second CPU and fps readings and frame interval ring |
| `kit/gpu.blood` | Layer, shared buffers, targets, pipelines, pass encoding and completion |
| `kit/shaders.blood` | Frame ABI, full-screen triangle, blur, bloom, glass and text shaders |
| `kit/panel.blood` | Panel geometry, header, divider, rows and quad ABI |
| `kit/atlas.blood` | CoreText declarations, printable ASCII atlas and pixel-aligned text |
| `kit/picture.blood` | A finished one-bit picture in a host's layer, at a whole-number scale and without effects |
| `kit/game.blood` | Safe-area fitting, meter, radar, crosshair and race readout |
| `kit/sheet.blood` | `bloodkit.leaf`: named faces, and one sheet of glyphs and caller-drawn masks |
| `kit/setter.blood` | `bloodkit.leaf`: CoreText shaping, line breaking and glyph placement |
| `kit/press.blood` | `bloodkit.leaf`: reusable plates of quads in one flat pass, with application kinds from 16 |
| `kit/notice.blood` | `bloodkit.notice`: leave to show local notices, the ones that wait, and which was touched |
| `kit/mac.blood` | Native handles and typed AppKit and Metal declarations |

| Demo and tooling | Responsibility |
| --- | --- |
| `main.blood` | Entry point, options, demo state, particle upload and draw callback |
| `aurora.blood` | Sky and particle shaders |
| `swarm.blood`, `swarm_tests.blood` | Particle springs, drag, cursor forces and Metal stride |
| `hud.blood`, `hud_tests.blood` | Readings, cached labels, chart, layout, atlas and timing tests |
| `picture_tests.blood` | Pixels of a finished picture read back from the GPU |
| `leaf_tests.blood` | Faces and measures, cached slots, and pixels of two plates with an application kind |
| `notice_tests.blood` | The request a notice becomes, as far as a program with no bundle can take it |
| `profile.blood` | Repeatable offscreen benchmark using the same demo callback |
| `examples/picture.blood` | The cost of a finished picture, offscreen |
| [`examples/`](examples/README.md) | Standalone Plasma, Flow, Controls, Arena and Racing programs and shared startup |
| `examples/game_scenes.blood`, `examples/backdrops.blood` | Arena and Racing layouts and shaders, shared by macOS and iOS |
| `ios/host.blood`, `ios/Info.plist` | UIKit declarations, `bk_start` entry point, scene delegate, display link and render thread |
| `ios/sample.blood`, `ios/measure.sh` | 600-frame HUD timing and the script that runs it on a simulator |
| `ios/build.sh` | Staged check, lint, static archive, link and local signing for `ios-sim-arm64` |
| `bench/` | Swift port of the demo, the script that compares the two and its [results](bench/RESULTS.md) |
| `package.blood`, `package.lock` | Entry point, allowed symbols, frameworks and dependency pin |
| `Info.plist`, `build.sh`, `smoke.sh` | Bundle metadata, local signing and launch check |

The public guide is `README.md`. Its screenshot lives in `docs/screenshot.png`.
The iOS route, commands and measurements live in [docs/ios.md](docs/ios.md).
How a separate app draws with the kit lives in [docs/embedding.md](docs/embedding.md).
Keep generated files under `build/` and local Blood caches out of commits.

## Use the foundation

1. Follow `main.blood` for service wiring and autorelease pools. Open `Gpu` with
   Metal source defining `scene_fragment`. The shared prelude supplies `Full`,
   `Frame`, `hash` and `full_vertex`. The fragment receives `Full` as stage input
   and a constant `Frame` at buffer 0. Keep scene-specific types and shaders outside
   `kit/`. Only the particle demo needs the `ParticleUpload` service.
2. Call `run_window` with a `WindowConfig`, optional time limit in seconds, the
   mutable renderer and a callback. The callback gets the renderer, stats,
   frame, mouse state and delta in seconds. Positions are in points from the
   top left. The harness resizes the targets and atlas before invoking the callback.
   The frame runs under the title bar, so pass `gpu.safe` to `GameArea.fit`. Any new
   host must set it each frame. Offscreen runs leave it at zero.
3. Append `Panel.header`, `divider` and `row` to a reusable `Vec<Quad>` in paint
   order. Offsets are relative to the panel top. `Atlas.width` and `Atlas.set`
   measure and place text in points. Rebuild cached text when the scale changes.
   Stay within `QUADS` across all panels. An empty slice skips the HUD.
4. Return the result of `gpu.draw`. Its callback receives the active scene encoder
   and a free slot in `0..IN_FLIGHT`. Use that slot for per-frame uploads or pass
   `{ _encoder, _slot => () }` for a scene without extra draws. The kit ends the
   encoder, runs post-processing, presents and tracks completion. The window loop
   drains pending commands on exit. Pair `Gpu.open` with `defer Gpu.close(gpu)`.

## Preserve the architecture

- Keep all app logic in Blood. Add no C, Objective-C or Swift source files or shims.
- Use the window's existing content view to host one `CAMetalLayer`. On iOS, use the root
  controller's view. Keep UI in Metal. Do not add SwiftUI or an AppKit or UIKit view hierarchy.
- Keep `ios/` in the manifest's `unloaded` list. The macOS test linker includes its UIKit
  exports otherwise and fails. `ios/build.sh` copies `kit/`, `ios/` and the two shared
  scene files, so `kit/` must not depend on desktop-only sources.
- Check each new foreign declaration against the Apple headers and update the symbol
  list in `package.blood`. Blood cannot validate the native ABI. Keep the app free of
  `std.Unsafe`.
- Keep GPU buffer layouts consistent with the shader inputs. Preserve the pass order
  from sky and particles through downsampling and blur to bloom, glass and text.

## Build and test while editing

```sh
sh build.sh
blood test
```

Bare `blood check` and `blood lint` reach seven unused helpers in Blood's own
`objc/class_builder.blood` that require `std.Unsafe`, which external packages cannot
hold. Name the app and test files explicitly as below. Include any new sources and
omit the manifest (`package.blood`). Leave the dependency and permissions alone.

With the `bloodkit.leaf` sources, Blood 0.0.30 reaches the same helpers when one lint
names the kit and the desktop files together. `ios/build.sh` lints the kit with its iOS
host, and the lint below covers the rest. Run both. The single `blood check` still works.

## Verify before finishing

Run the full sequence on an unlocked desktop. Keep the window visible for 12 seconds.
BloodKit pauses rendering while occluded, including behind the lock screen.

```sh
blood check kit/*.blood examples/*.blood aurora.blood hud.blood hud_tests.blood leaf_tests.blood main.blood notice_tests.blood picture_tests.blood profile.blood swarm.blood swarm_tests.blood
blood lint examples/*.blood aurora.blood hud.blood hud_tests.blood leaf_tests.blood main.blood notice_tests.blood picture_tests.blood profile.blood swarm.blood swarm_tests.blood
sh ios/build.sh clean
sh build.sh clean
BLOOD_NO_VERDICT_CACHE=1 blood test
build/BloodKit.app/Contents/MacOS/bloodkit --profile
sh smoke.sh
git diff --check
git status --short
```

The clean build uses a temporary empty store and disables object caching. Confirm
that tests actually execute and that smoke reports more than 300 frames, zero GPU
errors and `smoke: ok` after a clean exit. The launch check exercises shader compilation
and native calls that the unit tests miss. Review the diff and account for every changed file.

For changes to `kit/`, `ios/`, the shared scenes or `package.blood`, use that iOS build
and measure one iPhone and one iPad simulator, one at a time. The build checks and lints
`kit/` with the iOS sources. Expect `measure: ok`, a HUD in each
screenshot and zero GPU errors. Report results as Simulator results.

```sh
sh ios/measure.sh '<simulator UDID>' --landscape
```

The profiler exercises the same scene, particle, blur and HUD passes offscreen.
It serializes commands for timing and omits AppKit events and presentation. Compare
interleaved runs on the same machine. Check for zero GPU errors and zero Blood
heap allocations after warmup. If the desktop is locked, report the smoke result
separately and leave visible fps unverified.

For visual or input changes, also run `open build/BloodKit.app`. Check cursor attraction,
press to repel, panel readability, resize, minimize and restore. Quit with Escape or
Command-Q. Report anything you could not verify.
