# Working on BloodKit

BloodKit is a native macOS demo. Blood runs the event loop, simulates 20,000 particles
and lays out the HUD. Metal draws the whole scene, including the glass and text.

## Set up

Use an Apple silicon Mac with macOS 15 or later, Xcode Command Line Tools and
[Blood](https://blood-lang.org) 0.0.25. Run commands from the repository root.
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
blood toolchain install 0.0.25
blood --version
```

`blood update --check` checks for a newer stable release without installing it.
Keep the project pin and the `objc` revision in `package.lock` in sync when upgrading.

## Where to work

| Root files | Responsibility |
| --- | --- |
| `main.blood` | Window, input, timing, visibility and frame loop |
| `swarm.blood`, `swarm_tests.blood` | Particle springs, drag and cursor forces |
| `hud.blood`, `hud_tests.blood` | Panel layout, formatting, text and layout tests |
| `type.blood` | CoreText declarations, glyph atlas and text measurement |
| `mac.blood` | Typed AppKit and Metal declarations |
| `gpu.blood` | Buffers, textures, pipelines and render passes |
| `shaders.blood` | Embedded Metal shader source compiled at launch |
| `package.blood`, `package.lock` | Entry point, allowed symbols, frameworks and dependency pin |
| `Info.plist`, `build.sh`, `smoke.sh` | Bundle metadata, local signing and launch check |

The public guide is `README.md`. Its screenshot lives in `docs/screenshot.png`.
Keep generated files under `build/` and local Blood caches out of commits.

## Preserve the architecture

- Keep all app logic in Blood. Add no C, Objective-C or Swift source files or shims.
- Use the window's existing content view to host one `CAMetalLayer`. Keep UI in Metal.
  Do not add SwiftUI or an AppKit view hierarchy.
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

## Verify before finishing

Run the full sequence on an unlocked desktop. Keep the window visible for 12 seconds.
BloodKit pauses rendering while occluded, including behind the lock screen.

```sh
blood check gpu.blood hud.blood hud_tests.blood mac.blood main.blood shaders.blood swarm.blood swarm_tests.blood type.blood
blood lint gpu.blood hud.blood hud_tests.blood mac.blood main.blood shaders.blood swarm.blood swarm_tests.blood type.blood
sh build.sh clean
BLOOD_NO_VERDICT_CACHE=1 blood test
sh smoke.sh
git diff --check
git status --short
```

The clean build uses a temporary empty store and disables object caching. Confirm
that tests actually execute and that smoke reports more than 300 frames, zero GPU
errors and `smoke: ok` after a clean exit. The launch check exercises shader compilation
and native calls that the unit tests miss. Review the diff and account for every changed file.

For visual or input changes, also run `open build/BloodKit.app`. Check cursor attraction,
press to repel, panel readability, resize, minimize and restore. Quit with Escape or
Command-Q. Report anything you could not verify.
