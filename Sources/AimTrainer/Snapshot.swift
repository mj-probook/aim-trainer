import AimCore
import AppKit
import Metal
import SwiftUI

/// `--snapshot`: draws one screen to a PNG without showing a window, so a build can be checked
/// with nobody at the mouse. Reads saved settings and runs. `home` also reads the mouse's DPI,
/// as launching the app does, and saves it to settings.json when it differs.
enum Snapshot {
    static let size = CGSize(width: 1280, height: 760)

    static func write(_ what: String, to url: URL) -> Bool {
        let state = AppState(store: AppState.applicationSupportStore())
        let image: CGImage?
        if let kind = DrillKind(rawValue: what) {
            image = drillFrame(kind, settings: state.settings)
        } else {
            let sample = RunResult(drill: .gridFlick, finishedAt: Date(), seconds: state.settings.drillSeconds,
                                   score: 6240, shots: 96, hits: 78, avgKillMs: 612, onTargetFraction: nil)
            switch what {
            case "home": state.readMouse()
            case "results": state.screen = .results(sample)
            case "hud": break
            default: return false
            }
            let view: AnyView = what == "hud"
                ? AnyView(HUDView(hud: .init(secondsLeft: 42, score: 3150, paused: true)).frame(width: size.width, height: size.height).background(.gray))
                : AnyView(RootView().environmentObject(state))
            image = render(view)
        }
        guard let image, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: url)) != nil
    }

    private static func drillFrame(_ kind: DrillKind, settings: AimCore.Settings) -> CGImage? {
        guard let device = MTLCreateSystemDefaultDevice(), let renderer = Renderer(device: device) else { return nil }
        var session = DrillSession(kind: kind, seconds: 60, seed: 1)
        session.step(dt: 1.6, firePressed: false, fireHeld: false)  // long enough for reactionFlick to show its target
        return renderer.image(of: .init(
            yaw: session.yaw, pitch: session.pitch, targets: session.targets, settings: settings,
            size: [size.width, size.height], scale: 1))
    }

    private static func render(_ view: AnyView) -> CGImage? {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))  // let SwiftUI finish its first layout
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap.cgImage
    }
}
