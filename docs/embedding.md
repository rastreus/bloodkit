# Using BloodKit from another app

BloodKit has two complete hosts, the macOS window loop and the iOS Simulator app in
`ios/`. No separate app has shipped on the kit yet. This page records what an outside
package can do today, what the renderer cannot carry and what a first port has to decide.

It comes from the attempt to move the iOS app of
[Strata](https://github.com/rastreus/strata) onto BloodKit on December 27, 2026. That
port stopped before any code changed, because an open defect in the macOS examples
failed its entry check. It never compared Strata's frame model with BloodKit's. The
defect is now [fixed](verification-2026-12-27.md#follow-up-title-bar-insets).

## What works

Each result comes from a small package outside this repository that depended on BloodKit
at `80a93ee`, using Blood 0.0.25.

| Trial | Result |
| --- | --- |
| Git dependency calling `Gpu.open`, `run_window` and `tile` | Ran for 3 seconds, 174 frames, zero GPU errors |
| The same with `open_layer` and a `CAMetalLayer` the package made | Ran for 3 seconds, 174 frames, zero GPU errors |
| iOS Simulator static library exporting one function that takes a `CAMetalLayer` | Built, and exported only that function. Never linked into an app or run |

Declare both packages. BloodKit needs `allow_ffi` for its native calls, and its own
entry point needs the two capabilities. Give `rev` a full commit SHA, then run
`blood pkg lock`.

```blood
deps: [
    Dep {
        name: "bloodkit"
        source: .Git { url: "https://github.com/rastreus/bloodkit.git", rev: "<commit SHA>" }
        allow_ffi: true
        caps: [.Env, .Stdio]
    }
    Dep { name: "objc", source: .Blood, allow_ffi: true }
]
```

A local copy did not work as a workspace member. Blood allows `toolchain` only in the
workspace manifest, and rejected `unloaded: ["ios"]` as naming files outside the package.

A host that owns the view does what [ios/host.blood](../ios/host.blood) does.

1. Pass a retained layer to `open_layer`. The renderer releases it in `Gpu.close`.
2. Set `gpu.display_link` when a display link paces the frames.
3. Before each draw, call `gpu.resize` with pixels and scale, and set `gpu.safe` in points.
4. Call `gpu.finish_all` before closing.

`open_layer` and `display_link` are not marked `pub`. Blood 0.0.25 treats unmarked
declarations as public "for now", so a later compiler could close them. They stay
unmarked until an app has used them and settled their shape.

## What it cannot carry yet

**A finished picture.** The kit has no way to show pixels made on the CPU without
changing them. `scene_fragment` receives only `Frame`. Anything drawn in the scene pass,
including the callback's own draws, then goes through bloom, a vignette, color grading
and dither. Quads are drawn afterwards, but they sample only the font atlas and the blur.

This matters for Strata. Its Blood core draws a 400 by 240 one-bit picture on the CPU.
Swift turns it into a `CGImage` for SwiftUI, and its tests compare every visible pixel.
Carrying that would take three additions.

- An upload from Blood bytes into a texture for each frame in flight
- A draw at a whole-number scale with nearest sampling
- A path to the screen that skips the effects

This limit comes from reading both codebases. None of the additions has been tried, and
none is in the kit. The port should choose their shape from a working frame.

Timing looks compatible, but is also untried. Strata's game clock runs at 30 Hz and stops
under its native sheets. BloodKit's own hosts request 60 Hz, but a host that owns its
loop calls `gpu.draw` only when it has a new frame.

## What changes for Strata

Nothing in Strata depends on BloodKit, so nothing there needs to change.

- The entry check that stopped the port can be repeated. Both examples now clear the
  window buttons, with a [new visible check](verification-2026-12-27.md#follow-up-title-bar-insets).
- Pin a revision that has `Gpu.safe`, and set it from the view's safe-area insets.
- `open_layer` is reachable today, although the port record lists it as not `pub`.
- Begin with the finished picture above. It decides whether BloodKit can own the game
  surface or only instruments around it.
