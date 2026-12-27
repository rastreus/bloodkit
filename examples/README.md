# BloodKit examples

Use the [BloodKit setup](../README.md#build-and-run) and run these commands
from the repository root. Each example builds its own locally signed app.
Quit with Escape or Command-Q.

| Example | Try it | Build | Launch |
| --- | --- | --- | --- |
| [Plasma](plasma.blood) | Move the pointer and press to bend a full-screen shader's waves. | `sh build.sh plasma` | `open build/plasma.app` |
| [Flow](flow.blood) | Watch 2,400 particle trails accumulate over 15 seconds. Click to clear and reseed. | `sh build.sh flow` | `open build/flow.app` |
| [Controls](controls.blood) | Change the rosette's color, drag the petal slider, toggle rotation and layers, or reset. | `sh build.sh controls` | `open build/controls.app` |

Start with Plasma. [Shared startup](window.blood) opens the renderer and
passes the frame callback to the [window loop](../kit/window.blood). Flow
opens its own renderer to add a second pipeline. Controls draws its entire
panel with [quads](../kit/panel.blood) and [atlas text](../kit/atlas.blood).
All three share the root package and work without the aurora demo sources.

## Check a build

Substitute `flow` or `controls` for `plasma` as needed.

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
