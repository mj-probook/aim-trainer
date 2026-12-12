# Aim Trainer

A native Mac aim trainer: a first-person 3D range with six timed drills, raw mouse input, and DPI control for a Razer mouse without Razer Synapse.

## Run

```
scripts/make-app.sh      # builds AimTrainer.app in this folder
open AimTrainer.app
```

Or without a bundle: `swift run AimTrainer`. Needs macOS 14 or later and the Xcode command line tools.

In a drill, Esc pauses and frees the cursor. While paused, click to resume or press Q for the drill list.

## Drills

| Drill | What you do | Score |
|---|---|---|
| Grid Flick | Click three large targets on a grid | hits x 100 x accuracy |
| Pinpoint | Click one small target at a time | hits x 100 x accuracy |
| Reaction Flick | Click a target that appears after a 0.5 to 1.5 second pause and leaves after 2 seconds | hits x 100 x accuracy |
| Smooth Track | Keep the crosshair on a target moving along a curve | 10,000 x share of time on target |
| Strafe Track | Keep the crosshair on a target that reverses direction | 10,000 x share of time on target |
| Target Switch | Hold fire on a target for half a second to clear it | 100 per target cleared |

## Mouse DPI

On launch the app looks for a Razer mouse on USB (cable or dongle) and reads its DPI. "Set on mouse" writes a new DPI to the mouse and reads it back to confirm. The new DPI stays on the mouse, so the pointer speed changes outside the app too.

Checked on a Razer DeathAdder V4 Pro over the USB dongle. Other Razer mice that use transaction id `0x1f` in the openrazer driver should work; older models that use `0xff` or `0x3f` will not. With no Razer mouse, type the DPI your mouse is set to.

From the terminal:

```
AimTrainer --dpi          # print the mouse's DPI
AimTrainer --dpi 1600     # set it
```

## Sensitivity

Sensitivity is stored as centimeters of mouse travel per 360 degree turn. The settings panel converts to and from the sensitivity numbers of Counter-Strike 2, Apex Legends, Valorant and Overwatch 2. Changing DPI keeps the same cm per 360.

Mouse movement comes from Apple's GameController framework (`GCMouse`), which reports counts before macOS pointer acceleration. With only a trackpad, the app falls back to normal pointer movement, which is accelerated.

## Files

Settings and run history are JSON in `~/Library/Application Support/aim-trainer/` (`settings.json`, `runs.json`).

## Develop

```
swift test                                        # the AimCore library
swift run AimTrainer --snapshot home out.png      # draw a screen to a PNG without opening a window
swift run AimTrainer --drill gridFlick            # start straight in a drill
```

`--snapshot` takes `home`, `results`, `hud`, or a drill name (`gridFlick`, `pinpoint`, `reactionFlick`, `smoothTrack`, `strafeTrack`, `targetSwitch`).
