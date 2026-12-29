# BloodKit examples

Use the [BloodKit setup](../README.md#build-and-run) and run these commands
from the repository root. Each example builds its own locally signed app.
Quit with Escape or Command-Q.

| Example | Try it | Build | Launch |
| --- | --- | --- | --- |
| [Plasma](plasma.blood) | Move the pointer and press to bend a full-screen shader's waves. | `sh build.sh plasma` | `open build/plasma.app` |
| [Flow](flow.blood) | Watch 2,400 particle trails accumulate over 15 seconds. Click to clear and reseed. | `sh build.sh flow` | `open build/flow.app` |
| [Controls](controls.blood) | Change the rosette's color, drag the petal slider, toggle rotation and layers, or reset. | `sh build.sh controls` | `open build/controls.app` |
| [Arena](arena.blood) | Watch a shooter HUD with a radar, crosshair, health, stamina and score. | `sh build.sh arena` | `open build/arena.app` |
| [Racing](racing.blood) | Watch a racing HUD with lap, position, lap time, radar, speed and boost. | `sh build.sh racing` | `open build/racing.app` |

| Plasma | Flow | Controls |
| --- | --- | --- |
| ![Plasma's rainbow contours filling the window](../docs/plasma.png) | ![Flow's turquoise and copper trails on a dark background](../docs/flow.png) | ![Controls' glass panel beside a glowing eight-petal rosette](../docs/controls.png) |

Each picture is a window captured during a
[visible run](../docs/verification-2026-12-27.md) on December 27, 2026.

Start with Plasma. [Shared startup](window.blood) opens the renderer and
passes the frame callback to the [window loop](../kit/window.blood). Flow
opens its own renderer to add a second pipeline. Controls draws its entire
panel with [quads](../kit/panel.blood) and [atlas text](../kit/atlas.blood).
Arena and Racing share [one layout file](game_scenes.blood) and
[two backgrounds](backdrops.blood), built from the
[game instruments](../kit/game.blood). They animate from the clock and take no
input. Both pass `gpu.safe` to their layout, so the instruments stay below the window
buttons. The same two scenes run on [iOS Simulator](../docs/ios.md).
All five share the root package and work without the aurora demo sources.

[Picture](picture.blood) opens no window. It times the kit's
[finished picture](../docs/embedding.md#a-finished-picture) and checks the last one. Run
`sh build.sh picture`, then `build/picture.app/Contents/MacOS/bloodkit`.

## Check a build

Substitute `flow`, `controls`, `arena` or `racing` for `plasma` as needed.

```sh
sh build.sh plasma clean
sh smoke.sh plasma
```

Leave the window visible for 12 seconds. Smoke expects a clean exit, more
than 300 frames and zero GPU errors. To capture the window, pass a path
after the name, as in `sh smoke.sh plasma build/plasma.png`.

On a locked desktop the window loop pauses. Run the same callback for 360
offscreen frames with a centered pointer to check Metal rendering separately.
This skips window events and presentation.

```sh
build/plasma.app/Contents/MacOS/bloodkit --offscreen
```
