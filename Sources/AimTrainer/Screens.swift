import AimCore
import SwiftUI

private enum Look {
    static let background = Color(red: 0.05, green: 0.055, blue: 0.075)
    static let panel = Color.white.opacity(0.05)
    static let accent = Color(red: 0.15, green: 0.85, blue: 0.95)
    static let dim = Color.white.opacity(0.55)
    static let warning = Color(red: 1.0, green: 0.62, blue: 0.3)
}

/// The one filled button. Drawn by hand so it keeps its color when the window is not key.
private struct PrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Label(configuration: configuration) }

    private struct Label: View {
        let configuration: Configuration
        @State private var hovered = false

        var body: some View {
            configuration.label
                .font(.body.weight(.semibold)).foregroundStyle(.black)
                .padding(.horizontal, 18).padding(.vertical, 7)
                .background(Look.accent, in: RoundedRectangle(cornerRadius: 7))
                .brightness(configuration.isPressed ? -0.15 : hovered ? 0.08 : 0)
                .onHover { hovered = $0 }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Group {
            switch state.screen {
            case .home: HomeView()
            case .drill(let kind):
                ZStack {
                    DrillView(state: state, kind: kind).id(kind)
                    HUDView(hud: state.hud)
                }
            case .results(let result): ResultsView(result: result)
            }
        }
        .frame(minWidth: 1100, minHeight: 680)
        .background(Look.background)
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
    }
}

// MARK: home

struct HomeView: View {
    @EnvironmentObject var state: AppState
    /// Best score per drill at the current run length. Read once, not on every keystroke in a settings field.
    @State private var bests: [DrillKind: Int] = [:]

    var body: some View {
        HStack(alignment: .top, spacing: 32) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Aim Trainer").font(.system(size: 34, weight: .bold))
                Text("\(state.settings.drillSeconds) second runs. Esc pauses a drill.")
                    .foregroundStyle(Look.dim).padding(.bottom, 10)
                StorageErrorLine()
                ForEach(DrillKind.allCases, id: \.self) { DrillRow(kind: $0, best: bests[$0]) }
            }
            .task(id: state.settings.drillSeconds) {
                let seconds = state.settings.drillSeconds
                bests = Dictionary(uniqueKeysWithValues: DrillKind.allCases.compactMap { kind in
                    state.store.best(for: kind, seconds: seconds).map { (kind, $0) }
                })
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            SettingsPanel().frame(width: 340)
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct DrillRow: View {
    @EnvironmentObject var state: AppState
    let kind: DrillKind
    let best: Int?

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(kind.title).font(.title3.weight(.semibold))
                Text(kind.summary).font(.callout).foregroundStyle(Look.dim)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text("Best").font(.caption).foregroundStyle(Look.dim)
                Text(best?.formatted() ?? "none yet")
                    .font(.body.monospacedDigit())
            }
            .frame(width: 80, alignment: .trailing)
            Button("Play") { state.screen = .drill(kind) }.buttonStyle(PrimaryButton())
                .accessibilityLabel("Play \(kind.title)")
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(Look.panel, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// One line that appears only when the last save to disk failed.
private struct StorageErrorLine: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        if let error = state.storageError {
            Text(error).font(.callout).foregroundStyle(Look.warning).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: settings

private struct SettingsPanel: View {
    @EnvironmentObject var state: AppState
    @State private var dpiText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            section("Mouse") {
                Text(state.mouseName ?? "No Razer mouse found").font(.body.weight(.medium))
                HStack {
                    Text("DPI")
                    Spacer()
                    TextField("DPI", text: $dpiText).frame(width: 80).multilineTextAlignment(.trailing)
                        .onSubmit(applyDPI)
                    Button(state.mouseName == nil ? "Save" : "Set on mouse", action: applyDPI)
                }
                if state.mouseName != nil {
                    Text("Setting DPI on the mouse also changes pointer speed outside the app.")
                        .font(.caption).foregroundStyle(Look.dim).fixedSize(horizontal: false, vertical: true)
                }
                if let message = state.dpiMessage {
                    Text(message).font(.caption).foregroundStyle(state.dpiFailed ? Look.warning : Look.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            section("Sensitivity") {
                numberRow("cm per 360", value: $state.settings.cmPer360, range: AimCore.Settings.cmPer360Range)
                ForEach(Game.allCases, id: \.self) { game in
                    numberRow(game.displayName, value: Binding(
                        get: { Sensitivity.gameSens(game: game, cmPer360: state.settings.cmPer360, dpi: state.settings.dpi) },
                        set: {
                            let cm = Sensitivity.cmPer360(game: game, sens: $0, dpi: state.settings.dpi)
                            if AimCore.Settings.cmPer360Range.contains(cm) { state.settings.cmPer360 = cm }
                        }
                    ), range: 0.0001...10_000)
                }
            }
            section("Drill") {
                HStack {
                    Text("Length")
                    Spacer()
                    Picker("Length", selection: $state.settings.drillSeconds) {
                        ForEach(AimCore.Settings.drillLengths, id: \.self) { Text("\($0) s").tag($0) }
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 180)
                }
                numberRow("Field of view", value: $state.settings.fieldOfView, range: AimCore.Settings.fieldOfViewRange)
            }
            section("Crosshair") {
                HStack {
                    Text("Shape")
                    Spacer()
                    Picker("Shape", selection: $state.settings.crosshair.shape) {
                        ForEach(Crosshair.Shape.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 180)
                }
                numberRow("Size", value: $state.settings.crosshair.size, range: Crosshair.sizeRange)
                ColorPicker("Color", selection: Binding(
                    get: { Color(hex: state.settings.crosshair.colorHex) },
                    set: { state.settings.crosshair.colorHex = $0.hex }
                ), supportsOpacity: false)
            }
        }
        .textFieldStyle(.roundedBorder)
        .onAppear { dpiText = String(state.settings.dpi) }
        .onChange(of: state.settings.dpi) { dpiText = String(state.settings.dpi) }
    }

    private func applyDPI() {
        guard let dpi = Int(dpiText.trimmingCharacters(in: .whitespaces)) else {
            dpiText = String(state.settings.dpi)
            return
        }
        state.setDPI(dpi)
        dpiText = String(state.settings.dpi)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(Look.dim)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Look.panel, in: RoundedRectangle(cornerRadius: 10))
    }

    /// A labeled number field that ignores values outside `range`.
    private func numberRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField(label, value: Binding(
                get: { value.wrappedValue },
                set: { if range.contains($0) { value.wrappedValue = $0 } }
            ), format: .number.precision(.fractionLength(0...3)))
                .frame(width: 100).multilineTextAlignment(.trailing)
        }
    }
}

// MARK: drill overlay

struct HUDView: View {
    let hud: AppState.HUD

    var body: some View {
        ZStack {
            VStack {
                HStack(spacing: 28) {
                    label("TIME", "\(hud.secondsLeft)")
                    label("SCORE", hud.score.formatted())
                }
                .padding(.horizontal, 22).padding(.vertical, 8)
                .background(.black.opacity(0.45), in: Capsule())
                .padding(.top, 16)
                Spacer()
            }
            if hud.paused {
                VStack(spacing: 10) {
                    Text("Paused").font(.system(size: 40, weight: .bold))
                    Text("Click to resume. Press Q for the drill list.").foregroundStyle(Look.dim)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black.opacity(0.6))
            }
        }
        .allowsHitTesting(false)
    }

    private func label(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(Look.dim)
            Text(value).font(.title2.weight(.semibold).monospacedDigit())
        }
    }
}

// MARK: results

struct ResultsView: View {
    @EnvironmentObject var state: AppState
    let result: RunResult

    var body: some View {
        let history = Array(state.store.runs(for: result.drill, seconds: result.seconds).prefix(10))
        let best = state.store.best(for: result.drill, seconds: result.seconds) ?? result.score
        HStack(alignment: .top, spacing: 32) {
            VStack(alignment: .leading, spacing: 14) {
                Text(result.drill.title).font(.title2).foregroundStyle(Look.dim)
                Text(result.score.formatted()).font(.system(size: 84, weight: .bold).monospacedDigit())
                Text(result.score >= best ? "Best score for \(result.seconds) second runs" : "Best: \(best.formatted())")
                    .foregroundStyle(result.score >= best ? Look.accent : Look.dim)
                Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 8) {
                    ForEach(stats, id: \.0) { name, value in
                        GridRow {
                            Text(name).foregroundStyle(Look.dim)
                            Text(value).font(.body.monospacedDigit())
                        }
                    }
                }
                .padding(.vertical, 8)
                StorageErrorLine()
                HStack(spacing: 12) {
                    Button("Play again") { state.screen = .drill(result.drill) }
                        .buttonStyle(PrimaryButton()).keyboardShortcut(.defaultAction)
                    Button("Drill list") { state.screen = .home }.keyboardShortcut(.cancelAction)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 8) {
                Text("RECENT RUNS").font(.caption.weight(.semibold)).foregroundStyle(Look.dim)
                ForEach(Array(history.enumerated()), id: \.offset) { _, run in
                    HStack {
                        Text(run.finishedAt.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(Look.dim)
                        Spacer()
                        Text(run.score.formatted()).font(.body.monospacedDigit())
                    }
                }
            }
            .padding(14).frame(width: 340, alignment: .leading)
            .background(Look.panel, in: RoundedRectangle(cornerRadius: 10))
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Only the numbers this drill produces.
    private var stats: [(String, String)] {
        var rows: [(String, String)] = []
        let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(1))
        switch result.drill {
        case .gridFlick, .pinpoint, .reactionFlick:
            let accuracy = result.shots == 0 ? 0 : Double(result.hits) / Double(result.shots)
            rows.append(("Accuracy", accuracy.formatted(percent)))
            rows.append(("Hits", "\(result.hits)"))
            rows.append(("Misses", "\(result.shots - result.hits)"))
        case .smoothTrack, .strafeTrack:
            rows.append(("Time on target", (result.onTargetFraction ?? 0).formatted(percent)))
        case .targetSwitch:
            rows.append(("Targets cleared", "\(result.hits)"))
        }
        if let ms = result.avgKillMs { rows.append(("Average time to clear", "\(ms) ms")) }
        return rows
    }
}

private extension Color {
    init(hex: String) {
        let c = Renderer.color(hex: hex)
        self.init(red: Double(c.x), green: Double(c.y), blue: Double(c.z))
    }

    /// "#RRGGBB" in sRGB.
    var hex: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .green
        return String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()),
                      Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }
}
