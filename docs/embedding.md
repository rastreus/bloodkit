# Using BloodKit from another app

BloodKit has two complete hosts, the macOS window loop and the iOS Simulator app in
`ios/`. An app with a host of its own has five ways in.

| You have | Use |
| --- | --- |
| A scene and a HUD for the kit to draw | [`open_layer` and `Gpu`](#a-scene-in-your-own-layer) |
| A finished one-bit picture to show unaltered | [`Picture`](#a-finished-picture) |
| Pages of set type and flat color, moved as whole plates | [`bloodkit.leaf`](#named-faces-and-line-breaking) |
| A time at which the phone should show a notice | [`bloodkit.notice`](#local-notices) |
| A renderer of its own, for a surface `Gpu` should not light or grade | [The kit's parts](#a-pass-of-your-own) |

The iPhone app of [Strata](https://github.com/rastreus/strata) uses the second. It is a
SwiftUI app for the simulator, and its own record is
`docs/spdd/2026-12-27/BLOODKIT-PORT.md` in that repository.

## A finished picture

[`kit/picture.blood`](../kit/picture.blood) puts a picture made on the CPU on the screen. It
runs one pass and none of the scene, bloom, vignette, grading, dither or HUD of `Gpu`. A set
bit is white and a clear one is black, whatever the scale.

```blood
let p = bloodkit.Picture.open(bloodkit.Mac.retain(layer), 400, 240, 52)?
p.resize(3)
p.write(bits)
let shown = p.show()
```

1. Pass a retained `CAMetalLayer` to `Picture.open`, with the width, the height and the bytes
   in a row. `Picture.close` releases it.
2. Call `resize` with a whole number of screen pixels for each pixel of the picture. Make the
   layer that size, on whole pixels, or Core Animation will scale it.
3. Call `write` for each new picture. It copies the bytes before it returns.
4. Call `show` to present. It returns false without a size or a drawable. The picture is kept,
   so call `show` again after a resize or a return to the screen.
5. Call `finish_all` before `close`. `errors` counts pictures the GPU could not finish.

The host decides when to draw. Use it from one thread. `picture_tests.blood` reads every pixel
back from the GPU. `sh build.sh picture` builds [a program](../examples/picture.blood) that
times 600 pictures and checks the last one.

## A scene in your own layer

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

## A pass of your own

`Gpu` lights a scene and grades it. An app that draws flat ink on paper wants none of that, and
can put its own pass together from public parts.

| Part | For |
| --- | --- |
| `SHARED`, `text`, `reason` | A shader library compiled from source, and Metal's words when it fails |
| `pipeline` and `Blend` | Two shaders, a pixel format, and how the ink lies over what is there |
| `texture`, with `FORMAT_LETTERS`, `USAGE_READ`, `USAGE_TARGET` and `STORAGE_SHARED` | A sheet of glyphs, or a target to read back |
| `buffer`, `Quad`, `Ink` and `Metal.copy_quads` | The quads |
| `RenderPass.new` and `begin`, `SHAPE_STRIP` | The pass, and a strip of four corners to each quad |
| `STATUS_ERROR` | Counting frames the GPU could not finish |

Draw plain rectangles as `SOLID` and glyphs as `LETTER`. `GLASS`, `RADAR` and `RETICLE` mean
something only to the kit's own shader. After `begin`, clear the pass's target with
`Metal.set_target(pass.color, .None)`, so that the drawable goes back to its layer.

## Building it into another app

- A Blood static library built with `--rt-prefix NAME` has its own names for the runtime.
  Strata links one for the picture beside another for its game.
- Commit `package.lock`. It holds the content hash as well as the commit.
- Blood refuses a Git remote redirected by configuration. To try a commit that is not on
  GitHub, use a `file://` URL to a clone. The hash is the same for either URL.
- Set `gpu.safe` from the view's safe-area insets if you draw a HUD. `Picture` has no insets.

## Draw a custom one-bit overlay

Blood Lid centres the dots in a square and colours them in a single pass.
For a host like this that owns the pass, call
`fullscreen_pipeline(device, source, "tint", format)?`. Supply Metal source
defining a fragment named `tint` with `Full in [[stage_in]]`. The kit adds the
shared prelude and pairs it with `full_vertex` using replacement blending.
Match the target pixel format, bind your own parameters and bits, call
`fill(encoder, state)` and release the state with `Mac.release` when done.
Use `Picture` for plain one-bit presentation.

## Named faces and line breaking

Provide `Mac`, `CoreText` and `bloodkit.leaf.Type`. Pass an ordered slice of
`bloodkit.leaf.Face { name: "Helvetica", size: 18.0 }` values to
`bloodkit.leaf.Sheet.open(scale, faces)?`. Use PostScript names and point sizes.
Reopen when scale or sizes change. Call `sheet.close()` when finished.

Use the zero-based face index in `sheet.single(index, text)?` or
`sheet.lines(index, text, bloodkit.leaf.Measure { width: 300.0 })?`.
The optional first width and subsequent indent (`turn`) are in points.
CoreText shapes and breaks the lines. A substituted face fails the operation.
Call `line.place(mut quads, scale, x, baseline, ink)` for each line.

For a custom mask use `sheet.slot(key, width, height) { canvas, x, y => ... }?`.
The key identifies one drawing at one size, independent of glyph keys.
Dimensions are pixels. Draw within the slot from its top left, subtracting
distance down from y. The borrowed grayscale canvas is valid during the
callback. Use the returned cell's u, v, w and h as the LETTER texture region.

## Flat plates

`bloodkit.leaf.Press.open(layer, plates, room, shader)?` consumes a retained
CAMetalLayer. Give the number of plates and maximum quads per plate. Provide
`Mac`, `Metal`, `CoreText` and `bloodkit.leaf.Placing` for rendering.
Call `resize(width, height, scale)` in points, then
`lay(index, quads, mut sheet)` to replace a plate and upload new masks.
Keep one sheet per press and lay again after changing the sheet.
Pass an ordered slice of `bloodkit.leaf.Laid { plate: index, x, y }` to
`show` for presentation or `picture` for offscreen ARGB readback. Offsets
snap to pixels. Call `close()` to drain outstanding draws and release resources.

The pass handles SOLID and LETTER. Kinds below 16 are reserved for BloodKit.
For integer kinds starting at `bloodkit.leaf.CUSTOM` (16), the shader argument
supplies Metal statements setting `cover` from zero to one. It starts at one.
Use `q` (Quad), `in.local` (points within the box) and `p.scale` (pixels per point).
Pass an empty string if no custom kinds are used. See `leaf_tests.blood` for a
two-plate pixel test.

## Local notices

`bloodkit.notice` has iOS show words at a day and time. Nothing is sent to or from a server,
and no entitlement is needed. Provide `bloodkit.notice.Center`, `bloodkit.Mac`, and for `look`
and `ask` also `objc.BlockSys` and `objc.DarwinBlockRuntime`. Link `UserNotifications`.

1. Observe `bloodkit.notice.ANSWERED` on the default NSNotificationCenter. Pass the
   NSNotification to `leave_in` for `NotAsked`, `Refused` or `Given`. It comes on the main thread.
2. Call `look()` at launch and whenever the app becomes active, since leave can be taken back in
   the phone's Settings. Call `ask()` when the user first wants a notice. iOS asks them once.
3. Call `replace_all(notices)?` with every `Notice` that should wait, inside an autorelease pool
   or a UIKit callback. iOS keeps 64 for an app and drops the rest without a word. A notice has a
   day and a clock time and no zone, and comes once.
4. To hear of a touch, call `listen(delegate)` in `application:didFinishLaunchingWithOptions:`.
   In the delegate's `userNotificationCenter:didReceiveNotificationResponse:withCompletionHandler:`
   pass the response to `touched` for the notice's `id`, and the handler to `dealt_with`.

A notice that comes while the app is in front is not shown, which is iOS's default. Blood runs
Apple's completion blocks on Apple's threads, and a block can hold plain values but no native
handle. That is why an answer is posted, and not sent to an object of the host's.
