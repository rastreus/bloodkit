# BloodKit

A native macOS demo written in [Blood](https://github.com/anomalyco/blood) that draws its whole interface
with Metal. An aurora moves over a star field, 20,000 particles follow the cursor, and a frosted glass
panel shows live numbers. It takes its idea from [ZeroKit](https://oskargroth.com/blog/zerokit-metal-ui),
a UI engine that goes straight to Metal without SwiftUI or AppKit views. It does not copy ZeroKit's API.

![BloodKit running](docs/screenshot.png)

There is no C, Objective-C or Swift in this repository.

| | |
|---|---|
| Executable | 252,912 bytes (256 KB as `BloodKit.app`) |
| Clean build | 1.03 s |
| Rebuild after a one-line edit | 0.64 s |
| Frame rate | 59.5 fps over 12 s (target 60) |
| CPU per frame | 0.6 to 1.5 ms, physics included |

Measured on an M3 Max with macOS 27.3 and Blood 0.0.25. "Clean" means an empty Blood store and no cached
objects. The `objc` package was already downloaded, and the standard library comes compiled with Blood.

## Build and run

You need an Apple silicon Mac with macOS 15 or later, Blood 0.0.25 in `~/.blood/bin`, and Xcode's command
line tools. The first build downloads Blood's `objc` package.

```sh
sh build.sh              # build/BloodKit.app
open build/BloodKit.app
```

Move the cursor to pull the particles into a ring. Hold the mouse button to throw them out. Escape or
Command-Q quits.

```sh
blood test               # physics, text, layout and the numbers on the panel
sh build.sh clean        # build from nothing
sh smoke.sh              # open the app for 12 seconds and check that it draws and leaves cleanly
sh smoke.sh shot.png     # the same, with a picture of its window
```

To check the sources, name them: `blood check $(ls *.blood | grep -v '^package')`. A bare `blood check`
also checks the `objc` package and stops at seven functions there that an outside package may not use.
`objc`'s README describes this. BloodKit does not call them.

## Where Blood ends and macOS begins

The plan allowed for a small Objective-C shim. Blood 0.0.25 made it unnecessary: an `extern service` can
name an Objective-C message or a C function with its types, and Blood makes the call itself. So the border
is a list of declarations and nothing else.

```blood
@objc("nextDrawable") fn drawable(layer: Obj) -> Option<Obj>
```

**macOS supplies** one `NSWindow` whose content view holds a `CAMetalLayer`, a one-item menu for
Command-Q, the event queue, the Metal device and shader compiler, and CoreText's drawing of each letter.

**Blood decides** everything else, and runs the loop that asks macOS for events and drawables.

| File | What it holds |
|---|---|
| `main.blood` | The window, the event loop and what happens in a frame |
| `swarm.blood` | Particle physics: springs, the cursor's well, drag |
| `hud.blood` | What the panel says and where, as a flat list of quads |
| `type.blood` | The letter sheet, spacing and measuring, and the CoreText declarations |
| `gpu.blood` | Buffers, textures, pipelines and the order of passes |
| `shaders.blood` | All Metal shader source, compiled by the driver at launch |
| `mac.blood` | The AppKit and Metal declarations |

BloodKit's code never asks for `std.Unsafe`, Blood's permission to touch raw memory. The compiler cannot
check the declarations against Apple's headers, though. A wrong type in one could still crash the app, so
they need the same care a shim would.

## A frame

1. Blood hands waiting events to AppKit and reads the cursor.
2. It moves the particles, lays the panel out again, and copies both into buffers the GPU has finished with.
3. Metal draws the sky and then the particles into a floating-point picture.
4. That picture is shrunk to a quarter of its size each way and blurred across and down.
5. The last pass puts the sharp picture on screen with some of the blur as bloom, then draws the panel.
   The glass samples the blur, bends it at the rim and adds grain. The panel's text is on top.

When the window is hidden, covered or minimised, drawing stops and the loop checks four times a second.

## What has been checked

Checked on the machine above:

- A clean build, 11 passing tests and no lint findings.
- The smoke test: 715 frames in 12 seconds with no GPU errors. The picture above is from that run.
- Particles gathering around the real cursor.
- More than 100 changes of window size, then minimising and coming back, in a 25 second run. Memory stayed
  between 91 and 93 MB, and the CPU fell to 1% while minimised.
- The push, Escape, the Quit menu item and the close button. A scratch copy of the app set these off from
  inside, so no real click or key press was involved.

Not checked:

- Any other Mac, an external or 1x display, or moving between displays of different scale.
- Runs longer than 25 seconds.
- Pausing while hidden or covered by another window. Only minimising was tried.
- Dragging a window edge. AppKit holds the loop during a drag, so the picture should stretch until you let go.
- VoiceOver. The panel is only pixels, so assistive tools cannot read it.
- Distribution. The app is signed for local use and is not notarised.
