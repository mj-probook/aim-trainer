# aim-trainer

A native Mac aim trainer. Swift package, no Xcode project. `swift build`, `swift test`, `scripts/make-app.sh`. Swift 6 tools in Swift 5 language mode (`Package.swift`), so strict concurrency checks are off. CI is `.github/workflows/ci.yml`: build and test on a macOS runner.

## Layout

- `Sources/AimCore/` holds every rule and has no graphics or IOKit. All of it is unit tested.
  - `DrillSession` is one timed run. `turn` moves the view from mouse counts, `step` advances time and applies fire, `result` scores it. The six drills are one type switched on `DrillKind`. The player's eye is the origin looking down -Z; targets sit on a wall `wallDistance` meters away.
  - `Sensitivity` converts between DPI, cm per 360, degrees per count, and game sensitivity numbers.
  - `RazerReport` builds and parses the 90-byte Razer DPI command. Bytes only.
  - `RunStore` reads and writes `settings.json` and `runs.json` in one folder. Loaded settings go through `Settings.validated()`.
  - `Models.swift` holds `Settings`, `Crosshair`, `RunResult` and the allowed range of each setting. The settings fields in the app read those ranges.
- `Sources/AimTrainer/` is the app. It forwards input to `AimCore` and draws what it reports.
  - `GameView` (an `MTKView`) runs the frame loop and owns cursor capture.
  - `Renderer` draws the room, targets and crosshair with Metal. Shaders are a string compiled at launch.
  - `MouseInput` sums `GCMouse` counts between frames.
  - `RazerMouse` sends `RazerReport` bytes as HID feature reports through IOKit.
  - `Screens.swift` is the SwiftUI home, settings, HUD and results.
  - `AppState` holds the current screen, the settings (saved on every change) and the connected mouse. `readMouse()` and `setDPI(_:)` are the one DPI path, used by the settings panel and `--dpi`.
  - `main.swift` parses `--snapshot`, `--dpi` and `--drill`, then opens the window.
  - `Snapshot` implements `--snapshot`.
  - `Renderer` sizes the room from `DrillSession.wallDistance`, `wallHalfWidth` and `wallHalfHeight`.

## Rules

- A game rule goes in `AimCore` with a test first. The app has no rules.
- A new drill is a new `DrillKind` case; the compiler then lists every switch to fill in. Never write `default:` or an `==` test on a `DrillKind`.
- `Settings`, `Crosshair` and `RunResult` are saved as JSON. A field added later must be Optional, or files saved by older versions stop loading (`filesSavedByTheFirstVersionStillLoad` guards this). An unreadable `runs.json` is moved to `runs.unreadable.json`, never overwritten.
- The app writes DPI only when the person presses Set on mouse or Return in the DPI field, or passes `--dpi <value>`. `settings.dpi` only ever takes a value the mouse reported back, or a typed value when no mouse is found. Launching the app, bringing it to the front and `--dpi` read the mouse and copy its DPI into the saved settings.
- Sensitivity is stored only as `cmPer360`. Game sensitivity numbers are computed for display.
- Every path out of a drill must call `releaseCursor()` in `GameView`, including quitting the app.
- A click is judged in `mouseDown`, after applying the movement received so far, not at the next frame.

## Checking the app without a person

`swift run AimTrainer --snapshot <home|results|hud|drill name> out.png` draws one screen off screen. Open the PNG and look at it. Every snapshot reads the real saved settings and runs, writes nothing but the PNG, and never talks to the mouse, so `home` shows the no-mouse state. A drill snapshot is seed 1, 1.6 s into a 60 s run. `--drill <name>` opens the real window in a drill; it captures the cursor, so stop it by its process id.

`Tests/AimCoreTests/FuzzTests.swift` throws random input at `RazerReport.parseDPI` and `DrillSession`.

## The Razer command

From the openrazer Linux driver. 90 bytes: status, transaction id `0x1f`, 3 unused, data size, class `0x04`, command (`0x85` read, `0x05` write), 80 argument bytes, XOR checksum of bytes 2 to 87, 1 unused. Data size is `0x07`. A read sends one argument byte, `0x00`. A write sends `0x01` (store on the mouse), then X and Y DPI, each high byte first; DPI is clamped to 100 to 50,000 (`RazerReport.dpiRange`). The reply's first byte is `0x02` on success and `0x01` while the mouse is still busy, and it carries the DPI at bytes 9 to 12. `parseDPI` rejects a reply whose bytes 6 and 7 are not `0x04 0x85`. The DeathAdder V4 Pro shows up as three HID devices (vendor `0x1532`); only the one with mouse usage and a 90-byte feature report answers, on feature report id 0. Wait 60 ms between the command and reading the reply.
