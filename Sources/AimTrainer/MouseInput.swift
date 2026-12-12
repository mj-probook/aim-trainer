import AppKit
import GameController

/// Sums mouse counts between frames. `GCMouse` reports counts before macOS pointer acceleration.
/// With no `GCMouse` (a trackpad), `GameView` adds the accelerated deltas of its own mouse events.
@MainActor
final class MouseInput {
    private var dx = 0.0
    private var dy = 0.0
    private var observers: [NSObjectProtocol] = []

    /// True while a raw mouse is connected.
    private(set) var hasRawMouse = false

    init() {
        let center = NotificationCenter.default
        // Both observers and the GCMouse handlers run on the main queue.
        for name in [Notification.Name.GCMouseDidConnect, .GCMouseDidDisconnect] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.attach() }
            })
        }
        attach()
    }

    /// Stops listening. Called when the drill view leaves its window.
    func detach() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        GCMouse.mice().forEach { $0.mouseInput?.mouseMovedHandler = nil }
    }

    private func attach() {
        hasRawMouse = !GCMouse.mice().isEmpty
        for mouse in GCMouse.mice() {
            mouse.handlerQueue = .main
            // GCMouse reports up as positive Y; DrillSession wants the pull toward the player as positive.
            mouse.mouseInput?.mouseMovedHandler = { [weak self] _, x, y in
                MainActor.assumeIsolated { self?.add(dx: Double(x), dy: Double(-y)) }
            }
        }
    }

    func add(dx: Double, dy: Double) {
        self.dx += dx
        self.dy += dy
    }

    /// Counts since the last call.
    func take() -> (dx: Double, dy: Double) {
        defer { dx = 0; dy = 0 }
        return (dx, dy)
    }
}
