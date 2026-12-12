import AimCore
import Foundation

/// What the window shows, the saved settings, and the connected mouse.
@MainActor
final class AppState: ObservableObject {
    enum Screen: Equatable {
        case home
        case drill(DrillKind)
        case results(RunResult)
    }

    struct HUD: Equatable {
        var secondsLeft = 0
        var score = 0
        var paused = false
    }

    let store: RunStore
    @Published var screen = Screen.home
    @Published var settings: Settings { didSet { if settings != oldValue { saving { try store.save(settings) } } } }
    /// Set when settings or a run could not be written to disk, or the history file had to be set aside.
    /// Shown on the home and results screens.
    @Published private(set) var storageError: String?
    @Published var hud = HUD()
    /// Name of the Razer mouse that answers DPI commands; nil when none does.
    @Published private(set) var mouseName: String?
    /// Outcome of the last DPI action, shown under the DPI field.
    @Published private(set) var dpiMessage: String?
    /// True when `dpiMessage` reports a failure.
    @Published private(set) var dpiFailed = false
    private var mouse: RazerMouse?
    private var historyNotice: String?
    /// One for the whole app, so a drill view coming or going never leaves the mouse without a listener.
    let mouseInput = MouseInput()

    init(store: RunStore) {
        self.store = store
        settings = store.loadSettings()
    }

    static func applicationSupportStore() -> RunStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return RunStore(directory: base.appendingPathComponent("aim-trainer"))
    }

    /// Looks for the mouse and copies its DPI into the settings.
    func readMouse() {
        dpiFailed = false
        mouse = RazerMouse.find()
        mouseName = mouse?.name
        guard let mouse else {
            dpiMessage = "No Razer mouse found. Type the DPI your mouse is set to."
            return
        }
        do {
            let dpi = try mouse.readDPI()
            guard RazerReport.dpiRange.contains(dpi) else {
                dpiMessage = "The mouse reported \(dpi) DPI, which cannot be right. Type the DPI instead."
                dpiFailed = true
                return
            }
            settings.dpi = dpi
            dpiMessage = "Read from the mouse."
        } catch {
            dpiMessage = "\(error.localizedDescription) Until then the app uses \(settings.dpi) DPI."
            dpiFailed = true
        }
    }

    /// Writes `dpi` to the mouse and keeps it only if the mouse confirms. With no mouse, stores the typed number.
    /// Looks for the mouse again first, so one plugged in or unplugged since launch is handled.
    func setDPI(_ dpi: Int) {
        let knewOfMouse = mouseName != nil
        mouse = RazerMouse.find()
        mouseName = mouse?.name
        if mouse != nil && !knewOfMouse {
            // Plugged in since the last look. The button said "Save", so read it; never write unannounced.
            readMouse()
            if !dpiFailed { dpiMessage = "Found \(mouseName ?? "a mouse") at \(settings.dpi) DPI. Press Set on mouse to change it." }
            return
        }
        dpiFailed = !RazerReport.dpiRange.contains(dpi)
        guard !dpiFailed else {
            dpiMessage = "DPI must be between \(RazerReport.dpiRange.lowerBound) and \(RazerReport.dpiRange.upperBound)."
            return
        }
        guard let mouse else {
            settings.dpi = dpi
            dpiMessage = "Saved in the app only. No Razer mouse found."
            return
        }
        do {
            try mouse.setDPI(dpi)
            settings.dpi = dpi
            dpiMessage = "The mouse is now at \(dpi) DPI."
        } catch {
            // The write may have reached the mouse. Ask it, so the app never aims with a DPI the mouse is not at.
            // A mouse that does not answer at all (asleep, or a model without this command) must not block a typed DPI.
            if let actual = try? mouse.readDPI(), RazerReport.dpiRange.contains(actual) {
                settings.dpi = actual
                dpiMessage = "\(error.localizedDescription) The app uses the \(actual) DPI the mouse reports."
            } else {
                settings.dpi = dpi
                dpiMessage = "\(error.localizedDescription) The app uses the typed \(dpi) DPI."
            }
            dpiFailed = true
        }
    }

    /// Clears the drill overlay so the next drill does not open showing the last one's numbers.
    func leaveDrill(for next: Screen) {
        hud = HUD()
        screen = next
    }

    private func saving(_ write: () throws -> Void) {
        do {
            try write()
            storageError = nil
        } catch {
            storageError = "Could not save to \(store.directory.path): \(error.localizedDescription)"
        }
    }

    func finish(_ result: RunResult) {
        saving {
            if let aside = try store.append(result) {
                historyNotice = "The run history could not be read. It was kept as \(aside.lastPathComponent) and a new history started."
            }
        }
        if let historyNotice { storageError = historyNotice }
        leaveDrill(for: .results(result))
    }
}

extension DrillKind {
    var title: String {
        switch self {
        case .gridFlick: "Grid Flick"
        case .pinpoint: "Pinpoint"
        case .reactionFlick: "Reaction Flick"
        case .smoothTrack: "Smooth Track"
        case .strafeTrack: "Strafe Track"
        case .targetSwitch: "Target Switch"
        }
    }

    var summary: String {
        switch self {
        case .gridFlick: "Three large targets on a grid. Click each one."
        case .pinpoint: "One small target. Click it, then find the next."
        case .reactionFlick: "A target appears after a pause. Click it within 2 seconds."
        case .smoothTrack: "Keep the crosshair on a target that curves around."
        case .strafeTrack: "Keep the crosshair on a target that changes direction."
        case .targetSwitch: "Hold fire on a target for half a second, then switch."
        }
    }
}
