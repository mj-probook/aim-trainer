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
    #expect(store.runs(for: .gridFlick, seconds: 60).map(\.score) == [300, 100])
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
    #expect(store.runs(for: .gridFlick, seconds: 60).map(\.score) == [200])
    let aside = try FileManager.default.contentsOfDirectory(at: store.directory, includingPropertiesForKeys: nil)
        .filter { $0.lastPathComponent.hasPrefix("runs.unreadable") }
    #expect(try aside.map { try Data(contentsOf: $0) } == [damaged])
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

// Files written by version 0.1. If these stop decoding, a change to the saved types broke people's files.
@Test func filesSavedByTheFirstVersionStillLoad() throws {
    let store = tempStore()
    try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
    let settings = ##"{"dpi":3200,"drillSeconds":30,"cmPer360":28.5,"fieldOfView":103,"crosshair":{"colorHex":"#00FF88","size":6,"shape":"cross"}}"##
    let runs = ##"[{"drill":"gridFlick","finishedAt":786000000,"seconds":30,"score":6240,"shots":96,"hits":78,"avgKillMs":612},{"drill":"smoothTrack","finishedAt":786000100,"seconds":30,"score":7000,"shots":0,"hits":0,"onTargetFraction":0.7}]"##
    try Data(settings.utf8).write(to: store.directory.appendingPathComponent("settings.json"))
    try Data(runs.utf8).write(to: store.directory.appendingPathComponent("runs.json"))
    #expect(store.loadSettings().dpi == 3200 && store.loadSettings().cmPer360 == 28.5)
    #expect(store.runs(for: .gridFlick, seconds: 30).map(\.score) == [6240])
    #expect(store.runs(for: .smoothTrack, seconds: 30).first?.onTargetFraction == 0.7)
}

@Test func runsAreListedPerRunLength() throws {
    let store = tempStore()
    try store.append(run(.gridFlick, score: 100, seconds: 60, at: 1))
    try store.append(run(.gridFlick, score: 900, seconds: 120, at: 2))
    #expect(store.runs(for: .gridFlick, seconds: 60).map(\.score) == [100])
}

@Test func aSecondUnreadableRunsFileDoesNotReplaceTheFirstOneSetAside() throws {
    let store = tempStore()
    let runsURL = store.directory.appendingPathComponent("runs.json")
    try store.append(run(.gridFlick, score: 1, at: 1))
    try Data("first".utf8).write(to: runsURL)
    try store.append(run(.gridFlick, score: 2, at: 2))
    try Data("second".utf8).write(to: runsURL)
    try store.append(run(.gridFlick, score: 3, at: 3))
    let aside = try FileManager.default.contentsOfDirectory(atPath: store.directory.path).filter { $0.hasPrefix("runs.unreadable") }
    #expect(aside.count == 2)
}

@Test func appendSaysWhereItMovedAnUnreadableHistory() throws {
    let store = tempStore()
    #expect(try store.append(run(.gridFlick, score: 1, at: 1)) == nil)
    try Data("damaged".utf8).write(to: store.directory.appendingPathComponent("runs.json"))
    #expect(try store.append(run(.gridFlick, score: 2, at: 2))?.lastPathComponent == "runs.unreadable.json")
}

@Test func aHistoryFileThatCannotBeOpenedIsNeverReplaced() throws {
    let store = tempStore()
    try store.append(run(.gridFlick, score: 1, at: 1))
    let url = store.directory.appendingPathComponent("runs.json")
    try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path) }
    #expect(throws: (any Error).self) { try store.append(run(.gridFlick, score: 2, at: 2)) }
    try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
    #expect(store.runs(for: .gridFlick, seconds: 60).map(\.score) == [1])
}
