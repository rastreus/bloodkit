---
name: bloodkit
description: Build, test and extend BloodKit, a native macOS demo that draws its entire interface with Metal, with game HUDs that also run on iOS Simulator. Use for direct-to-Metal visuals in pure Blood, a new shader scene, HUD and text layout, game instruments, UIKit safe areas, particle interaction, frame timing or a BloodKit build or launch failure.
---

# BloodKit

Blood runs the window loop, moves 20,000 particles and lays out the HUD. Metal
draws everything you see, right down to the letters on the glass.

Reach for `kit/` when you want to paint a macOS window or an iOS Simulator screen
yourself. AppKit supplies events and a content view with one `CAMetalLayer`.
UIKit supplies the view, safe area and display link on iOS. If the job calls for SwiftUI,
a hierarchy of native controls or a C, Objective-C or Swift shim, choose a
different foundation. Keep all app logic here in Blood.

## Get a window

Use an Apple silicon Mac with macOS 15 or later, Xcode Command Line Tools and
[Blood](https://blood-lang.org) 0.0.28 ([changelog](https://blood-lang.org/changelog)). The first build may need network access
to fetch Blood's `objc` package.

For a fresh checkout, run the following in an empty directory. For unpublished
work, replace the URL with the path to the local repository. The clone includes
committed changes only. Skip this step if you're already in the checkout.

```sh
git clone https://github.com/rastreus/bloodkit.git bloodkit
cd bloodkit
```

Run the remaining commands from the repository root. If `kit/window.blood`
is missing, switch to the revision containing `kit/` before using these recipes.

```sh
export PATH="$HOME/.blood/bin:$PATH"
xcode-select -p
blood --version
blood toolchain list
```

If Blood is older or the pinned compiler is missing, run
`blood toolchain install 0.0.28` and check `blood --version` here again.
`blood update --check` checks for a newer stable release. `blood update`
installs it. When upgrading the project, keep the pin in `package.blood`
and the `objc` revision in `package.lock` in sync.

The build replaces the bundle and signs it locally. On a locked desktop use
`open -n -W build/BloodKit.app --args --seconds 3` for a timed launch in place
of the interactive one. Run the offscreen profile below to exercise rendering.

```sh
sh build.sh
open build/BloodKit.app
```

Move the cursor to gather a ring, press to scatter it, then quit with Escape or
Command-Q. Run the tests and launch check.

```sh
blood test
sh smoke.sh
```

Smoke launches the built executable with `--seconds 12`. Leave its window visible
on an unlocked desktop until it exits. While editing, repeat `sh build.sh` and
`blood test`. Tests alone can miss the entry point and Metal compiles the shaders
only at launch.

## Follow one frame

The reusable code in `kit/` and the demo at the root share one package and
`namespace bloodkit`. Keep dependencies pointing from the demo into the kit.
The [standalone examples](../../examples/README.md) share the package and
give each `pub fn main()` a distinct namespace, such as `bloodkit.plasma`.
Blood only allows a program root or test to provide `std.sys.Host`. Keep
`provide { bloodkit.Example }` in each `main`, even with shared startup code.

1. **Open.** Follow `main.blood` for services, autorelease pools, `Gpu.open(AURORA)?`
   and `defer Gpu.close(gpu)`. In `kit/gpu.blood`, Metal compiles the demo source
   from `aurora.blood` between the shared prelude and the effects and panel
   shaders from `kit/shaders.blood`.
2. **Take input.** `run_window` in `kit/window.blood` pumps events, resizes the
   targets and refreshes the atlas on a scale change. It calls `Demo.render`
   with the renderer, `Stats`, `Frame`, mouse state and elapsed seconds. Positions
   are in points from the top left. Render targets are in pixels.
3. **Lay out.** `Demo.render` updates the well and swarm in `swarm.blood`, then
   calls `Hud.layout` in `hud.blood`. `kit/panel.blood` appends glass, dividers
   and text in paint order to a reusable `Vec<Quad>`. In `kit/atlas.blood`,
   CoreText draws printable ASCII into a sheet. `Atlas.width` measures in points.
   `Atlas.set` snaps letters to pixels. Spaces advance without a quad and each
   unsupported byte becomes `?`.
4. **Draw.** Return the result of `gpu.draw`. It draws the sky into a floating-point
   texture and lends the scene encoder and a free buffer slot to the particle
   draw. The kit ends the encoder, downsamples by four on each axis and blurs
   horizontally and vertically. Bloom and glass share that blur. Text stays sharp.
   An empty quad slice skips the HUD. The kit handles presentation and slot reuse.
5. **Count.** The window loop calls `Stats.tick` in `kit/stats.blood` after a
   successful submission. It resets the counters while occluded and drains
   outstanding commands on exit. `profile.blood` exercises the same demo callback
   offscreen with a fixed step and a centered cursor.

Use `kit/mac.blood` for AppKit and Metal declarations and `kit/atlas.blood` for
CoreText. Check each new `extern service` declaration against Apple's headers
and list symbols in `package.blood`. Blood cannot check the native ABI. Match
Blood and Metal field order and strides (`Frame` 32 bytes, `Particle` 24,
`Quad` 64). Keep the stride tests in sync.

## Add a shader scene

For a dusk sky, replace just the body of `scene_fragment` inside `AURORA` in
`aurora.blood`. Keep its signature, the `stars` helper and both `swarm_vertex`
and `swarm_fragment`. `Demo.new` looks up the two swarm shaders by name even if
you skip drawing particles.

```metal
float3 dusk = mix(float3(.01, .02, .12), float3(.7, .18, .08), in.uv.y);
return float4(dusk + stars(in.uv * f.size, f.time), 1.0);
```

Rebuild and profile to catch Metal errors. Look for stars over a blue-to-orange
gradient with the swarm and glass intact. When replacing the demo's source
string, pass it to `Gpu.open` in **both** `main.blood` and `profile.blood`. Supply one
`scene_fragment(Full in [[stage_in]], constant Frame &f [[buffer(0)]])` returning
`float4`. The prelude supplies `Full`, `Frame`, `hash` and `full_vertex`. A consumer
without a particle pipeline can pass `{ _encoder, _slot => () }` to `gpu.draw`.

For a standalone scene, start with [Plasma](../../examples/plasma.blood).
Its `scene_fragment` needs no swarm shaders. Run `sh build.sh plasma clean`
and `sh smoke.sh plasma`. The example uses `--offscreen` for a render check
on a locked desktop. The demo's `--profile` exercises the demo callback only.

`run_window` supplies raw cursor coordinates even when the mouse is `.Away`
and sets `pull` to zero. Decide how to handle an absent cursor and map
`.Pressed` yourself. [Controls](../../examples/controls.blood) remembers
the pressed control across frames to distinguish a click from a drag.
[Flow](../../examples/flow.blood) uses the scene encoder for extra draws.
The kit overwrites the scene each frame, so Flow redraws the accumulated
strokes from a seed and a count.

## Add a HUD row

In `hud.blood`, increase `PANEL.height` from `214.0` to `236.0` to move the
bottom-anchored chart down one line. Append this after the CPU row in `labels`.
The baseline is relative to the panel top. `Panel.row` right-aligns the value.

```blood
PANEL.row(mut out, atlas, 159.0, "Renderer", "Metal")
```

Append this test to `hud_tests.blood`. The test atlas has a nine-point ascent.
A 40 ms interval fills the chart to its maximum height. Check that all 13
letters clear the bar, even without a visible window.

```blood
test "the renderer row clears a full height bar" {
    let s = Stats.new(0)
    s.tick(40_000_000, 40.0, 1000)
    let hud = Hud.new()
    hud.layout(plain_atlas(), s, 20_000)
    let bar = hud.quads[hud.quads.len() - 1]
    assert bar.kind == SOLID
    let letters: u64 = 0
    for q in hud.quads {
        if q.kind == LETTER && q.y == PANEL.y + 159.0 - 9.0 {
            assert q.y + q.h < bar.y
            letters += 1
        }
    }
    assert letters == 13
}
```

Run `blood test`, rebuild and check the gap above the chart. `Hud.layout` caches
everything through `text_end`, truncates back to it and appends fresh bars each
frame. Keep all panels together within `QUADS` (512). The upload clips the tail.

## Add particles or change the interaction

- Raise `PARTICLES` in `swarm.blood` to `25_000`. `Swarm.scatter` pairs each dot
  with a CPU-only anchor. `Demo.new` sizes one buffer per in-flight frame.
  `Demo.render` copies only the dots into `d.buffers[slot]` via `ParticleUpload`
  and binds them at vertex buffer 1. Check the HUD count and profile again.
- For a stronger press, change the `.Pressed` target in `Well.follow` from
  `-1.6` to `-2.0`. Keep `.Away` easing to zero and the step clamp in `Swarm.step`.
  In `swarm_tests.blood`, call `w.follow(300.0, 200.0, .Pressed, DT)` for 120
  steps on a fresh `Well {}` and assert `w.pull < -1.9`. The existing throw test
  supplies a pull directly, so it misses changes to the mouse mapping.

## Change the panel's stats

In `hud.blood`, replace the fps row in `labels` with the average frame interval.
Derive it from the half-second fps reading. CPU time excludes explicit waits
and the chart tracks the last 57 individual intervals in milliseconds.

```blood
let ms = if s.fps > 0.0 { 1000.0 / s.fps } else { 0.0 }
PANEL.row(mut out, atlas, 93.0, "Frame interval", "${std.text.fmt_f32_fixed(ms, 1)} ms")
```

Expect `0.0 ms` before the first reading and `16.7 ms` at 60 fps. The existing
cache already watches `s.fps`. For a new independent reading, publish it in
`Stats.tick` before `s.rest(now)`, reset accumulators in `Stats.rest` and add
the cached value, comparison and assignment alongside `cpu_ms` in `Hud` and
`Hud.layout`. Exercise the half-second boundary and cache refresh in `hud_tests.blood`.

## Compose a game HUD

Start from `examples/game_scenes.blood`. Arena and Racing run on macOS and iOS
from the same layout, so change it once and check both.

1. Call `GameArea.fit(width, height, gpu.safe)`. Each host sets `gpu.safe` to the points
   covered at each edge, by the title bar on macOS and by UIKit's safe area on iOS.
   Passing `Insets {}` puts instruments under the window buttons. `fit` returns `.None`
   when the insets leave no room. Lay out in local units against `a.width` and `a.height`.
2. Append instruments from `kit/game.blood` in paint order.

   | Call | Inputs |
   | --- | --- |
   | `tile` | Solid rectangle and optional corner radius |
   | `meter` | Fraction from 0 to 1 across ten cells |
   | `radar` | Center, radius, sweep in radians and `Contact` values within the unit disc, positive y down |
   | `crosshair` | Center, recoil and hit, both from 0 to 1 |
   | `RaceOrder.draw` | Lap, laps, position and field in a 180 by 64 plate |

3. Call `a.place(mut out, first, atlas.scale)` once at the end. `first` is the index
   where this overlay began, so earlier quads keep their positions.

Clear and reuse one `Vec<Quad>` and stay within `QUADS`. The tests in
`hud_tests.blood` check safe-area bounds, animation and heap use in both orientations.
Run `sh build.sh arena` and `sh smoke.sh arena` for the macOS version.

## Run it on iOS Simulator

You need full Xcode with an iOS Simulator runtime of 17.4 or later. Choose a UDID
from `xcrun simctl list devices available`. One bundle serves iPhone and iPad.

```sh
udid='<simulator UDID>'
sh ios/build.sh
xcrun simctl bootstatus "$udid" -b
xcrun simctl install "$udid" build/ios/BloodKit.app
xcrun simctl launch --terminate-running-process --console-pty "$udid" com.rastreus.bloodkit.ios --landscape
```

Add `--racing` for the second scene. To time 600 frames of each scene and save
screenshots under `build/ios/<UDID>/landscape/`, run the following.

```sh
sh ios/measure.sh "$udid" --landscape
```

Landscape runs on iPhone 17 and iPad Pro 11-inch (M5) simulators held 60 fps in both
scenes with zero GPU errors and 0.012 to 0.015 ms of HUD CPU per frame on an M3 Max.
The iOS guide has the full table.

- `ios/host.blood` exports `bk_start` as the entry point and declares UIKit in an
  `extern service`. `ios/build.sh` links a Blood static archive with the simulator
  SDK's clang. Read [the iOS guide](../../docs/ios.md) before changing either.
- Leave `ios/` in the manifest's `unloaded` list. Otherwise UIKit exports break the
  macOS tests. `blood check` on the macOS files skips `ios/`. The iOS build checks it.
- Keep `display_link` set on the iOS renderer. The simulator's command buffer throws on
  `presentDrawable:afterMinimumDuration:`.
- HUD CPU covers overlay layout and encoding, not the whole frame. Physical devices
  are untested. Report Simulator numbers as such.

## Bring the kit to an existing game

Read [Using BloodKit from another app](../../docs/embedding.md) for the ways in and the
manifest entry. Strata's iPhone app, for the simulator, is the finished integration to copy.
It is a SwiftUI game with a Blood core, and its boundary is one small Blood file,
`ios/Surface/surface.blood` in that repository. Answer these first.

1. **What draws the game?** A Metal `scene_fragment` or draws in the scene callback use
   `Gpu`. A one-bit picture finished on the CPU uses `Picture`, which shows it unaltered.
   Never send one through the scene pass, which adds bloom, a vignette, grading and dither.
   A finished picture in color has no path yet. Pages of set type and flat color use
   `bloodkit.leaf`: `Sheet` for named faces and masks, `Press` for the pass. blood-prayer
   is the consumer to copy.
2. **Who owns the view?** `run_window` and `ios/host.blood` are whole hosts. An app with
   its own view passes a retained `CAMetalLayer` to `Picture.open` or `open_layer`. For
   `open_layer`, set `display_link` if one paces it, and set `gpu.safe` and call
   `gpu.resize` before each draw, as `ios/host.blood` does.
3. **What stays native?** Keep sheets, settings, haptics and accessibility in Swift.
   Never add Swift or a native shim to this repository.

Add to `kit/` only what a running consumer needs, with that consumer as the evidence.

## Verify before finishing

Bare `blood check` and `blood lint` reach seven unused helpers in Blood's own
`objc/class_builder.blood` that require `std.Unsafe`. External packages cannot
hold it. Leave permissions and the dependency alone. Name every app and test
file, including new sources. Omit `package.blood`. Lint in two runs: `ios/build.sh`
lints `kit/` with the iOS host, and the lint below covers the rest. Naming both sets
in one lint reaches the same helpers on Blood 0.0.28.

```sh
blood check kit/*.blood examples/*.blood aurora.blood hud.blood hud_tests.blood leaf_tests.blood main.blood picture_tests.blood profile.blood swarm.blood swarm_tests.blood
blood lint examples/*.blood aurora.blood hud.blood hud_tests.blood leaf_tests.blood main.blood picture_tests.blood profile.blood swarm.blood swarm_tests.blood
sh ios/build.sh clean
sh build.sh clean
BLOOD_NO_VERDICT_CACHE=1 blood test
build/BloodKit.app/Contents/MacOS/bloodkit --profile
sh smoke.sh
git diff --check
git status --short
```

- The clean build uses an empty temporary store and disables object caching.
  Check that `executed` matches `picked` and is nonzero. A warm `blood test`
  can count cached results as passes. Review the diff and account for each
  changed file. Leave `build/` and `.blood/` out of commits.
- Expect zero GPU errors and zero Blood heap allocations after warmup. The
  profiler serializes 600 frames. Compare interleaved runs on the same Mac.
- Smoke must exit cleanly with **more than 300 frames**, zero GPU errors and
  `smoke: ok`. A locked desktop can yield zero frames. Report that failure
  separately and leave visible fps unverified. Offscreen timing excludes presentation.
- After changing `kit/`, `ios/`, the shared scenes or `package.blood`, also
  measure an iPhone and an iPad simulator, one at a time.
  Expect `measure: ok` and look at the screenshots.
- For visual or input changes, also run `open build/BloodKit.app` on an unlocked
  desktop. Check attraction, press to repel, readability, resize, minimize and
  restore. Quit with Escape or Command-Q. Say which checks you could not perform.
