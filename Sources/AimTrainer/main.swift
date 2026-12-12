import AimCore
import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    let state = AppState(store: AppState.applicationSupportStore())
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = NSMenu()
        appItem.submenu?.addItem(withTitle: "Quit Aim Trainer", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        menu.addItem(appItem)
        NSApp.mainMenu = menu

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Aim Trainer"
        window.contentView = NSHostingView(rootView: RootView().environmentObject(state))
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        state.readMouse()
        // `--drill gridFlick` starts straight in that drill.
        if let flag = arguments.firstIndex(of: "--drill"), arguments.count > flag + 1,
           let kind = DrillKind(rawValue: arguments[flag + 1]) {
            state.screen = .drill(kind)
        }
    }

    /// The mouse may have been plugged in, unplugged, or had its DPI button pressed while the app was in the back.
    func applicationDidBecomeActive(_ notification: Notification) {
        if state.screen == .home { state.readMouse() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let arguments = CommandLine.arguments
if let flag = arguments.firstIndex(of: "--snapshot") {
    guard arguments.count == flag + 3 else {
        FileHandle.standardError.write(Data("usage: AimTrainer --snapshot <home|results|hud|\(DrillKind.allCases.map(\.rawValue).joined(separator: "|"))> <png path>\n".utf8))
        exit(2)
    }
    exit(Snapshot.write(arguments[flag + 1], to: URL(fileURLWithPath: arguments[flag + 2])) ? 0 : 1)
}

// `--dpi` prints the mouse's DPI; `--dpi 1600` sets it. Same code path as the settings screen.
if let flag = arguments.firstIndex(of: "--dpi") {
    let state = AppState(store: AppState.applicationSupportStore())
    state.readMouse()
    if arguments.count > flag + 1, let dpi = Int(arguments[flag + 1]), state.mouseName != nil { state.setDPI(dpi) }
    print("\(state.mouseName ?? "no mouse"): \(state.settings.dpi) DPI. \(state.dpiMessage ?? "")")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
