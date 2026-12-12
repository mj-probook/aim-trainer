# aim-trainer

A native Mac aim trainer. Swift package, no Xcode project. `swift build`, `swift test`, `scripts/make-app.sh`.

## Layout

- `Sources/AimCore/` holds every rule and has no graphics or IOKit. All of it is unit tested.
  - `DrillSession` is one timed run. `turn` moves the view from mouse counts, `step` advances time and applies fire, `result` scores it. The six drills are one type switched on `DrillKind`. The player's eye is the origin looking down -Z; targets sit on a wall `wallDistance` meters away.
  - `Sensitivity` converts between DPI, cm per 360, degrees per count, and game sensitivity numbers.
  - `RazerReport` builds and parses the 90-byte Razer DPI command. Bytes only.
  - `RunStore` reads and writes `settings.json` and `runs.json` in one folder.
- `Sources/AimTrainer/` is the app. It forwards input to `AimCore` and draws what it reports.
  - `GameView` (an `MTKView`) runs the frame loop and owns cursor capture.
  - `Renderer` draws the room, targets and crosshair with Metal. Shaders are a string compiled at launch.
  - `MouseInput` sums `GCMouse` counts between frames.
  - `RazerMouse` sends `RazerReport` bytes as HID feature reports through IOKit.
  - `Screens.swift` is the SwiftUI home, settings, HUD and results.
  - `Snapshot` implements `--snapshot`.

## Rules

- A game rule goes in `AimCore` with a test first. The app has no rules.
- A new drill is a new `DrillKind` case; the compiler then lists every switch to fill in.
- The app writes DPI only when the person presses the button or passes `--dpi <value>`. Every write is read back before `settings.dpi` changes.
- Sensitivity is stored only as `cmPer360`. Game sensitivity numbers are computed for display.
- Every path out of a drill must call `releaseCursor()` in `GameView`.

## Checking the app without a person

`swift run AimTrainer --snapshot <home|results|hud|drill name> out.png` draws one screen off screen. Open the PNG and look at it. `--drill <name>` opens the real window in a drill; it captures the cursor, so stop it by its process id.

`Tests/AimCoreTests/FuzzTests.swift` throws random input at `RazerReport.parseDPI` and `DrillSession`.

## The Razer command

From the openrazer Linux driver. 90 bytes: status, transaction id `0x1f`, 3 unused, data size, class `0x04`, command (`0x85` read, `0x05` write), 80 argument bytes, XOR checksum of bytes 2 to 87, 1 unused. The reply's first byte is `0x02` on success. A Razer mouse shows up as three HID devices; only the one with mouse usage and a 90-byte feature report answers. Wait 60 ms between the command and reading the reply.
