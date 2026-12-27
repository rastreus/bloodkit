# Visible verification, December 27, 2026

Every surface below rendered on an unlocked desktop with zero GPU errors. The
pass found one cosmetic defect, in the macOS versions of Arena and Racing. The code
under test was `80a93ee`, and this pass changed only documentation and pictures.

The runs used an M3 Max with its built-in display, macOS 27.3 (26C62), Xcode 27.3
(27C47), iOS 27.3 simulators and Blood 0.0.25. Before the first run, a screen
capture showed live app windows and the console session reported
`IOConsoleLocked = No`. It reported the same after the main app's run.

## macOS windows

Each row is one 12-second run of `sh smoke.sh`, one window at a time. The frame
rate is all frames divided by the whole run, including startup. CPU is the last
half-second reading before exit.

| Surface | Frames | Frame rate | CPU per frame | GPU errors | Verdict | Picture |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| BloodKit | 710 | 59.1 fps | 0.75 ms | 0 | Pass | [screenshot.png](screenshot.png) |
| Plasma | 698 | 58.1 fps | 0.44 ms | 0 | Pass | [plasma.png](plasma.png) |
| Flow | 713 | 59.4 fps | 0.39 ms | 0 | Pass | [flow.png](flow.png) |
| Controls | 711 | 59.2 fps | 1.32 ms | 0 | Pass | [controls.png](controls.png) |
| Arena | 710 | 59.1 fps | 0.34 ms | 0 | Renders, with the defect below | [corner](window-buttons-overlap.png) |
| Racing | 715 | 59.5 fps | 0.41 ms | 0 | Renders, with the defect below | [corner](window-buttons-overlap.png) |

The pictures are the smoke test's own window captures, scaled from 2x to 1x. The
corner picture is an unscaled crop.

### Window buttons touch the Arena and Racing HUDs

![Arena's radar and Racing's lap plate meeting the macOS window buttons](window-buttons-overlap.png)

The close, minimize and zoom buttons meet the top-left instrument. In Racing the
minimize and zoom buttons cover the top edge of the lap plate by one or two points.
In Arena the zoom button touches the radar's rim. All readings stay legible.

The window draws under a transparent title bar, while `examples/arena.blood:7` and
`examples/racing.blood:7` pass `Insets {}`, so the layout reserves no room for the
buttons. Offscreen runs have no title bar and could not show this. A top inset is
the likely fix. It is not applied here.

## The main screenshot

The previous `screenshot.png` predates the split into `kit/`. The new capture
matches it in substance, so it replaces the old file at the same size.

- The panel, its text and its position are the same. The panel region scores 0.96
  on structural similarity (SSIM), where 1 is identical. Its readings and chart
  are live, so they differ.
- The sky matches. After a blur that removes the particles, a region away from
  the ring scores 0.98.
- The ring sits lower because it follows the cursor. Particles start in random
  places on each launch, so individual dots never line up.

## iOS Simulator

`sh ios/measure.sh UDID --landscape` ran on two newly created simulators, one after
the other. Each row is 600 frames after a 120-frame warmup. These are Simulator
results and do not predict device performance.

| Simulator | Scene | Frame rate | HUD CPU per frame | GPU errors | Verdict | Picture |
| --- | --- | ---: | ---: | ---: | --- | --- |
| iPhone 17 | Arena | 59.70 fps | 0.0072 ms | 0 | Pass | [ios-iphone-arena.jpg](ios-iphone-arena.jpg) |
| iPhone 17 | Racing | 60.00 fps | 0.0054 ms | 0 | Pass | Not kept |
| iPad Pro 11-inch (M5) | Arena | 60.00 fps | 0.0074 ms | 0 | Pass | Not kept |
| iPad Pro 11-inch (M5) | Racing | 59.89 fps | 0.0086 ms | 0 | Pass | [ios-ipad-racing.jpg](ios-ipad-racing.jpg) |

The pictures are half size. The iPad's is also rotated upright, because its
simulator saves landscape captures in portrait layout.

## Supporting checks

Check and lint were clean, all 25 tests executed and passed, and clean builds of the
app, all five examples and the iOS bundle succeeded. The offscreen profile
reported 0.095 ms CPU and 1.305 ms GPU per frame, zero Blood heap allocations and
zero GPU errors.

## Not covered

- Nobody pressed, dragged, resized, minimized or restored a window in this pass.
  The ring in the main screenshot shows cursor attraction only.
- The Mac was in ordinary use, with other apps and simulators open. One of those
  simulators was still running BloodKit from earlier work. Read the frame rates
  as evidence of steady rendering, not as a benchmark.
- Physical iOS devices remain untested.
