# Aim Trainer

A native Mac aim trainer: a first-person 3D range with six timed drills, raw mouse input, and DPI control for a Razer mouse without Razer Synapse.

## Run

```
scripts/make-app.sh      # builds AimTrainer.app in this folder
open AimTrainer.app
```

Or without a bundle: `swift run AimTrainer`. Needs macOS 14 or later and the Xcode 16 command line tools (Swift 6).

In a drill, Esc pauses and frees the cursor; switching to another app also pauses. While paused, click or press Esc to resume, or press Q to go back to the drill list. Q discards the run. On the results screen, Return plays again and Esc goes back to the drill list.

## Drills

| Drill | What you do | Score |
|---|---|---|
| Grid Flick | Click three large targets on a grid | hits x 100 x accuracy |
| Pinpoint | Click one small target at a time | hits x 100 x accuracy |
| Reaction Flick | Click a target that appears after a 0.5 to 1.5 second pause and leaves after 2 seconds | hits x 100 x accuracy |
| Smooth Track | Keep the crosshair on a target moving along a curve | 10,000 x share of time on target |
| Strafe Track | Keep the crosshair on a target that reverses direction | 10,000 x share of time on target |
| Target Switch | Hold fire on a target for a total of half a second to clear it | 100 per target cleared |

## Mouse DPI

On launch, and each time it comes to the front while the drill list is showing, the app looks for a Razer mouse on USB (cable or dongle) and reads its DPI. "Set on mouse" writes a new DPI to the mouse and reads it back to confirm. The new DPI stays on the mouse, so the pointer speed changes outside the app too. If the mouse does not confirm the value, the app shows the error and uses whatever DPI the mouse then reports; if the mouse does not answer at all, the app uses the DPI you typed. A mouse plugged in after the app last looked is read, not written, on the first press.

A wireless mouse stops answering when it sleeps. Move it, then switch to another app and back (on the drill list) to read it again; until then the app uses the saved DPI.

Checked on a Razer DeathAdder V4 Pro over the USB dongle. Other Razer mice that use transaction id `0x1f` in the openrazer driver should work; older models that use `0xff` or `0x3f` will not. With no Razer mouse, type the DPI your mouse is set to and press Save (or Return). DPI must be between 100 and 50,000.

From the terminal:

```
AimTrainer.app/Contents/MacOS/AimTrainer --dpi        # print the mouse's DPI
AimTrainer.app/Contents/MacOS/AimTrainer --dpi 1600   # set it (or: swift run AimTrainer --dpi 1600)
```

With no Razer mouse found, `--dpi` only prints the DPI saved in the app and changes nothing.

## Sensitivity

Sensitivity is stored as centimeters of mouse travel per 360 degree turn. The settings panel converts to and from the sensitivity numbers of Counter-Strike 2, Apex Legends, Valorant and Overwatch 2. Changing DPI keeps the same cm per 360.

Mouse movement comes from Apple's GameController framework (`GCMouse`), which is meant to report counts before pointer acceleration; this has not yet been measured on a real mouse in this app. If no mouse shows up in GameController (for example, only the trackpad), the app uses normal pointer movement, which is accelerated. While a mouse is connected, only that mouse turns the view.

## Settings

Run length is 30, 60 or 120 seconds (default 60). Best scores and the results screen's recent runs are kept separately for each length. Field of view is horizontal, 60 to 130 degrees (default 103). The crosshair has a shape (dot, cross or both), a size in points and a color.

## Files

Settings and run history are JSON in `~/Library/Application Support/aim-trainer/` (`settings.json`, `runs.json`). If `runs.json` holds something the app cannot understand, the next finished run moves it to `runs.unreadable.json` (or `runs.unreadable-2.json`, `-3`, and so on if that name is taken) and starts a new history, and the results screen says so. A `runs.json` that cannot be opened at all is left alone and the run is not saved. If a save fails, the home and results screens say so. On load, cm per 360, field of view and crosshair size outside their ranges are pulled back into range; a DPI outside 100 to 50,000 becomes 800 and a run length other than 30, 60 or 120 becomes 60. If `settings.json` cannot be read at all, the app starts from defaults and replaces the file at the next change.

## Develop

```
swift test                                        # the AimCore library
swift run AimTrainer --snapshot home out.png      # draw a screen to a PNG without opening a window
swift run AimTrainer --drill gridFlick            # start straight in a drill
```

`--snapshot` takes `home`, `results`, `hud`, or a drill name (`gridFlick`, `pinpoint`, `reactionFlick`, `smoothTrack`, `strafeTrack`, `targetSwitch`). A snapshot never talks to the mouse, so `home` shows the no-mouse state. `--drill` captures the cursor; quit with Cmd+Q. CI (`.github/workflows/ci.yml`) runs `swift build` and `swift test`.
