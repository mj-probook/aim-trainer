import Foundation
import Testing
@testable import AimCore

private func tempStore() -> RunStore {
    RunStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
}

private func run(_ drill: DrillKind, score: Int, seconds: Int = 60, at t: TimeInterval) -> RunResult {
    RunResult(drill: drill, finishedAt: Date(timeIntervalSince1970: t), seconds: seconds, score: score,
              shots: 10, hits: 5, avgKillMs: 400, onTargetFraction: nil)
}

@Test func aNewFolderGivesDefaultSettings() {
    let s = tempStore().loadSettings()
    #expect(s == Settings())
    #expect(s.dpi == 800 && s.drillSeconds == 60)
}

@Test func settingsSurviveASaveAndLoad() throws {
    let store = tempStore()
    var s = Settings()
    s.dpi = 1600; s.cmPer360 = 28.5; s.fieldOfView = 103; s.crosshair.colorHex = "#FF0000"; s.drillSeconds = 30
    try store.save(s)
    #expect(store.loadSettings() == s)
}

@Test func anUnreadableSettingsFileGivesDefaults() throws {
    let store = tempStore()
    try store.save(Settings())
    try Data("{not json".utf8).write(to: store.directory.appendingPathComponent("settings.json"))
    #expect(store.loadSettings() == Settings())
}

@Test func runsComeBackNewestFirstForOneDrill() throws {
    let store = tempStore()
    try store.append(run(.gridFlick, score: 100, at: 1))
    try store.append(run(.pinpoint, score: 999, at: 2))
    try store.append(run(.gridFlick, score: 300, at: 3))
    #expect(store.runs(for: .gridFlick).map(\.score) == [300, 100])
}

@Test func bestIsPerDrillAndPerRunLength() throws {
    let store = tempStore()
    #expect(store.best(for: .gridFlick, seconds: 60) == nil)
    try store.append(run(.gridFlick, score: 100, at: 1))
    try store.append(run(.gridFlick, score: 300, at: 2))
    try store.append(run(.gridFlick, score: 900, seconds: 120, at: 3))
    #expect(store.best(for: .gridFlick, seconds: 60) == 300)
}

@Test func anUnreadableRunsFileIsKeptAsideNotOverwritten() throws {
    let store = tempStore()
    try store.append(run(.gridFlick, score: 100, at: 1))
    let damaged = Data("[{\"drill\":".utf8)
    try damaged.write(to: store.directory.appendingPathComponent("runs.json"))
    try store.append(run(.gridFlick, score: 200, at: 2))
    #expect(store.runs(for: .gridFlick).map(\.score) == [200])
    #expect(try Data(contentsOf: store.directory.appendingPathComponent("runs.unreadable.json")) == damaged)
}

@Test func settingsOutsideTheirRangesLoadAsUsableValues() throws {
    let store = tempStore()
    try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
    let damaged = ##"{"dpi":0,"drillSeconds":0,"cmPer360":-4,"fieldOfView":0,"crosshair":{"colorHex":"#00FF88","size":900,"shape":"cross"}}"##
    try Data(damaged.utf8).write(to: store.directory.appendingPathComponent("settings.json"))
    let s = store.loadSettings()
    #expect(s.dpi == 800 && s.drillSeconds == 60)
    #expect(s.cmPer360 == 1 && s.fieldOfView == 60 && s.crosshair.size == 40)
    #expect(Sensitivity.degreesPerCount(dpi: s.dpi, cmPer360: s.cmPer360).isFinite)
}

@Test func validSettingsLoadUnchanged() throws {
    let store = tempStore()
    var s = Settings()
    s.dpi = 50_000; s.cmPer360 = 500; s.fieldOfView = 130; s.drillSeconds = 120; s.crosshair.size = 2
    try store.save(s)
    #expect(store.loadSettings() == s)
}
