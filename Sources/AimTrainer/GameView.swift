import AimCore
import AppKit
import MetalKit
import SwiftUI

/// Runs one drill: feeds mouse input to `DrillSession` every frame and draws what it reports.
final class GameView: MTKView {
    private let state: AppState
    private let renderer: Renderer
    private let input: MouseInput
    private var session: DrillSession
    private var lastFrame: CFTimeInterval?
    private var fireHeld = false
    private var cursorCaptured = false
    private var observers: [NSObjectProtocol] = []

    init?(state: AppState, kind: DrillKind) {
        guard let device = MTLCreateSystemDefaultDevice(), let renderer = Renderer(device: device) else { return nil }
        self.state = state
        self.renderer = renderer
        input = state.mouseInput
        session = DrillSession(kind: kind, seconds: state.settings.drillSeconds, seed: .random(in: .min ... .max))
        super.init(frame: .zero, device: device)
        colorPixelFormat = Renderer.colorFormat
        depthStencilPixelFormat = Renderer.depthFormat
        sampleCount = Renderer.sampleCount
        clearDepth = 1
        preferredFramesPerSecond = 120
        _ = input.take()  // drop movement from before the drill
        updateHUD(paused: false)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("GameView is created in code") }

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window {
            let center = NotificationCenter.default
            observers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) {
                [weak self] _ in MainActor.assumeIsolated { self?.setPaused(true) }
            })
            // Quitting never removes the view, so give the cursor back here.
            observers.append(center.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) {
                [weak self] _ in MainActor.assumeIsolated { self?.releaseCursor() }
            })
            window.makeFirstResponder(self)
            window.acceptsMouseMovedEvents = true
            // Never take the cursor from another app: start paused when this one is not in front.
            if NSApp.isActive { captureCursor() } else { setPaused(true) }
        } else {
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            releaseCursor()
        }
    }

    // MARK: frame

    /// MTKView calls this once per frame.
    override func draw(_ dirtyRect: NSRect) {
        let now = CACurrentMediaTime()
        let dt = min(now - (lastFrame ?? now), 0.1)  // a long stall must not skip the run ahead
        lastFrame = now

        if !state.hud.paused && !session.finished {
            applyMovement()
            session.step(dt: dt, firePressed: false, fireHeld: fireHeld)
            updateHUD(paused: false)
            if session.finished {
                releaseCursor()
                let result = session.result(at: Date())
                Task { @MainActor [state] in state.finish(result) }
            }
        }

        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let commands = renderer.makeCommandBuffer()
        else { return }
        let frame = Renderer.Frame(
            yaw: session.yaw, pitch: session.pitch, targets: session.targets, settings: state.settings,
            size: [Double(drawableSize.width), Double(drawableSize.height)],
            scale: Double(window?.backingScaleFactor ?? 1))
        renderer.encode(frame, into: pass, using: commands)
        commands.present(drawable)
        commands.commit()
    }

    /// Turns the view by the counts received since the last call.
    private func applyMovement() {
        let counts = input.take()
        let degreesPerCount = Sensitivity.degreesPerCount(dpi: state.settings.dpi, cmPer360: state.settings.cmPer360)
        session.turn(dx: counts.dx, dy: counts.dy, degreesPerCount: degreesPerCount)
    }

    private func updateHUD(paused: Bool) {
        let hud = AppState.HUD(
            secondsLeft: Int(session.remaining.rounded(.up)), score: session.result(at: Date()).score, paused: paused)
        if hud != state.hud { state.hud = hud }  // publish only when a shown number changes
    }

    // MARK: input

    override func mouseDown(with event: NSEvent) {
        if state.hud.paused {
            setPaused(false)
        } else {
            // Judge the shot now, where the crosshair is, not at the next frame after more movement.
            fireHeld = true
            applyMovement()
            session.step(dt: 0, firePressed: true, fireHeld: true)
        }
    }

    override func mouseUp(with event: NSEvent) { fireHeld = false }
    override func mouseMoved(with event: NSEvent) { addEventDelta(event) }
    override func mouseDragged(with event: NSEvent) { addEventDelta(event) }

    /// Only without a raw mouse (a trackpad). These deltas include pointer acceleration.
    private func addEventDelta(_ event: NSEvent) {
        if !input.hasRawMouse { input.add(dx: event.deltaX, dy: event.deltaY) }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {  // Esc
            setPaused(!state.hud.paused)
        } else if state.hud.paused, event.charactersIgnoringModifiers?.lowercased() == "q" {
            releaseCursor()
            state.leaveDrill(for: .home)
        } else {
            super.keyDown(with: event)
        }
    }

    private func setPaused(_ paused: Bool) {
        guard paused != state.hud.paused, !session.finished else { return }
        fireHeld = false
        _ = input.take()  // drop movement made while the cursor was free
        if paused { releaseCursor() } else { captureCursor() }
        updateHUD(paused: paused)
    }

    // MARK: cursor

    private func captureCursor() {
        guard !cursorCaptured else { return }
        cursorCaptured = true
        NSColorPanel.shared.orderOut(nil)  // the crosshair color panel floats; left open it would take the clicks
        // Park the hidden cursor on the view, or clicks would land wherever it was left (title bar, another app).
        if let window, let primary = NSScreen.screens.first {
            let center = window.convertPoint(toScreen: convert(NSPoint(x: bounds.midX, y: bounds.midY), to: nil))
            CGWarpMouseCursorPosition(CGPoint(x: center.x, y: primary.frame.height - center.y))
        }
        CGAssociateMouseAndMouseCursorPosition(0)
        NSCursor.hide()
    }

    private func releaseCursor() {
        guard cursorCaptured else { return }
        cursorCaptured = false
        CGAssociateMouseAndMouseCursorPosition(1)
        NSCursor.unhide()
    }
}

struct DrillView: NSViewRepresentable {
    let state: AppState
    let kind: DrillKind

    func makeNSView(context: Context) -> NSView {
        GameView(state: state, kind: kind) ?? NSTextField(labelWithString: "This Mac has no Metal device.")
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
