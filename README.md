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
and [Blood](https://blood-lang.org) 0.0.25. The build script looks in `~/.blood/bin`
first. The first build may need network access to fetch Blood's `objc` package.

From the repository root, run

```sh
sh build.sh
open build/BloodKit.app
```

The script signs the app locally. The bundle is not notarized.

To rebuild from scratch and run the tests, keep the desktop unlocked and the smoke
test window visible for 12 seconds.

```sh
export PATH="$HOME/.blood/bin:$PATH"
sh build.sh clean
blood test
sh smoke.sh
```

See [AGENTS.md](AGENTS.md) for the source map, toolchain setup and type-checking commands.

## How it works

All application logic is in Blood. Blood 0.0.25 can call Objective-C methods and C
functions directly through typed `extern service` declarations. BloodKit uses these
declarations to reach AppKit, Metal and CoreText without a native shim.

AppKit provides a window and events. The window's content view hosts a single
`CAMetalLayer`. Blood runs the event loop, advances the particle simulation and lays
out the HUD. CoreText draws glyphs into an atlas so Metal can render the text alongside
the rest of the interface. There are no SwiftUI controls or AppKit subviews for the HUD.

Metal compiles the shaders embedded in `shaders.blood` at launch. Each frame, it draws
the sky and particles into a floating-point texture, then downsamples and blurs it.
The final pass uses that same blur for the aurora's glow and the glass behind the text.
The panel refracts the scene at its rim while the lettering stays sharp.

## Size and build time

| Measurement | Result |
| --- | ---: |
| Executable inside the app bundle | 252,912 bytes |
| Clean build | 1.03 s |
| Rebuild after a one-line edit | 0.64 s |

Measured on an M3 Max running macOS 27.3 with Blood 0.0.25. The clean build used an
empty Blood store with object caching disabled. The `objc` package was already downloaded
and the standard library ships precompiled.

## Credits and origins

Oskar Groth's [ZeroKit](https://oskargroth.com/blog/zerokit-metal-ui) inspired BloodKit.
BloodKit is an independent re-imagining of that concept in Blood. It is not a port and
has no affiliation with ZeroKit or Oskar Groth.

Built with the [Blood language](https://blood-lang.org).

## License

[MIT](LICENSE)
