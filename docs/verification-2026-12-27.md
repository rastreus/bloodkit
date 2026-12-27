# Visible verification, December 27, 2026

Every surface below rendered on an unlocked desktop with zero GPU errors. The
pass found one cosmetic defect, in the macOS versions of Arena and Racing. It has since
been [fixed](#follow-up-title-bar-insets). The code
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
| Arena | 710 | 59.1 fps | 0.34 ms | 0 | Rendered with the defect below, since fixed | [Fixed corner](window-buttons-clear.png) |
| Racing | 715 | 59.5 fps | 0.41 ms | 0 | Rendered with the defect below, since fixed | [Fixed corner](window-buttons-clear.png) |

The pictures are the smoke test's own window captures, scaled from 2x to 1x. The
corner picture is an unscaled crop from the [recheck](#recheck-at-31590a7) after the fix.

### Fixed: window buttons touched the Arena and Racing HUDs

**Fixed in `f8c5e95`**, with the picture and runs in the [follow-up](#follow-up-title-bar-insets)
and [recheck](#recheck-at-31590a7). The original finding, against `80a93ee`:

The close, minimize and zoom buttons met the top-left instrument. In Racing the
minimize and zoom buttons covered the top edge of the lap plate by one or two points.
In Arena the zoom button touched the radar's rim. All readings stayed legible.

The window draws under a transparent title bar, while `examples/arena.blood:7` and
`examples/racing.blood:7` passed `Insets {}`, so the layout reserved no room for the
buttons. Offscreen runs have no title bar and could not show this.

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

## Follow-up: title-bar insets

`f8c5e95` fixes the overlap for every consumer. The window loop reads AppKit's
`contentLayoutRect` each frame and reports the covered edges in `gpu.safe`. Arena and
Racing pass that to their layout. The iOS host fills the same field from UIKit's safe area.

![Arena's radar and Racing's lap plate clear of the macOS window buttons](window-buttons-clear.png)

The same Mac was unlocked before and after these runs. Each macOS row is one 12-second
`sh smoke.sh` run of a clean build, one window at a time.

| Surface | Frames | Frame rate | CPU per frame | GPU errors | Verdict |
| --- | ---: | ---: | ---: | ---: | --- |
| BloodKit | 711 | 59.2 fps | 1.40 ms | 0 | Pass |
| Plasma | 715 | 59.5 fps | 0.65 ms | 0 | Pass |
| Flow | 707 | 58.9 fps | 0.20 ms | 0 | Pass |
| Controls | 713 | 59.4 fps | 0.16 ms | 0 | Pass |
| Arena | 718 | 59.8 fps | 0.21 ms | 0 | Pass, buttons clear |
| Racing | 716 | 59.6 fps | 0.17 ms | 0 | Pass, buttons clear |

`sh ios/measure.sh UDID --landscape` ran on two new iOS 27.3 simulators, one after the
other. The Mac was heavily loaded, with a load average between 117 and 250.

| Simulator | Scene | Frame rate | HUD CPU per frame | GPU errors |
| --- | --- | ---: | ---: | ---: |
| iPhone 17 | Arena | 59.99 fps | 0.0081 ms | 0 |
| iPhone 17 | Racing | 59.12 fps | 0.0116 ms | 0 |
| iPad Pro 11-inch (M5) | Arena | 60.00 fps | 0.0101 ms | 0 |
| iPad Pro 11-inch (M5) | Racing | 59.98 fps | 0.0092 ms | 0 |

Check and lint were clean, all 27 tests executed and passed, and all five examples ran
360 offscreen frames with zero GPU errors. The offscreen profile reported 0.091 ms CPU and
1.295 ms GPU per frame, zero Blood heap allocations and zero GPU errors.

Nobody resized a window or entered full screen. Two new tests cover the inset arithmetic
for a title bar and for full screen, and both HUDs at the smallest window size.

## Recheck at `31590a7`

A separate pass rebuilt everything clean and repeated the visible runs. The code matches
`f8c5e95`. The picture above comes from these runs. The radar and the lap plate start
about 30 points below the window buttons. The desktop was unlocked before and after.

| Surface | Frames | Frame rate | CPU per frame | GPU errors | Verdict |
| --- | ---: | ---: | ---: | ---: | --- |
| Arena | 708 | 59.0 fps | 0.26 ms | 0 | Pass, buttons clear |
| Racing | 708 | 58.9 fps | 0.55 ms | 0 | Pass, buttons clear |
| BloodKit | 717 | 59.7 fps | 0.65 ms | 0 | Pass |

A new iPhone 17 simulator on iOS 27.3 drew both HUDs in landscape: Arena at 60.00 fps with
0.0075 ms HUD CPU per frame and Racing at 60.03 fps with 0.0048 ms, both with zero GPU errors.
Arena's layout matches [the earlier picture](ios-iphone-arena.jpg). No iPad ran in this pass.

Check and lint were clean, all 27 tests executed and passed, and clean builds of the app,
all five examples and the iOS bundle succeeded. Plasma, Flow and Controls ran offscreen only.
