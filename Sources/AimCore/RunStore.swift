import Foundation

/// Settings and run history as two JSON files in one folder.
public struct RunStore {
    public let directory: URL

    public init(directory: URL) { self.directory = directory }

    private var settingsURL: URL { directory.appendingPathComponent("settings.json") }
    private var runsURL: URL { directory.appendingPathComponent("runs.json") }

    /// Defaults when the file is missing or unreadable; out-of-range numbers are pulled into range.
    public func loadSettings() -> Settings {
        guard let data = try? Data(contentsOf: settingsURL),
              let settings = try? JSONDecoder().decode(Settings.self, from: data)
        else { return Settings() }
        return settings.validated()
    }

    public func save(_ settings: Settings) throws { try write(settings, to: settingsURL) }

    /// A runs file that cannot be read is first moved to `runs.unreadable.json` (then `runs.unreadable-2.json`,
    /// and so on), so history is never overwritten blind. Returns where it was moved, or nil.
    @discardableResult
    public func append(_ run: RunResult) throws -> URL? {
        var movedTo: URL?
        // A file that exists but cannot be opened makes this throw, so it is not replaced either.
        let existing = FileManager.default.fileExists(atPath: runsURL.path) ? try Data(contentsOf: runsURL) : nil
        if let existing, (try? JSONDecoder().decode([RunResult].self, from: existing)) == nil {
            var aside = directory.appendingPathComponent("runs.unreadable.json")
            var n = 2
            while FileManager.default.fileExists(atPath: aside.path) {
                aside = directory.appendingPathComponent("runs.unreadable-\(n).json")
                n += 1
            }
            try FileManager.default.moveItem(at: runsURL, to: aside)
            movedTo = aside
        }
        try write(allRuns() + [run], to: runsURL)
        return movedTo
    }

    /// Runs of one drill at one run length, newest first.
    public func runs(for drill: DrillKind, seconds: Int) -> [RunResult] {
        allRuns().filter { $0.drill == drill && $0.seconds == seconds }.sorted { $0.finishedAt > $1.finishedAt }
    }

    public func best(for drill: DrillKind, seconds: Int) -> Int? {
        runs(for: drill, seconds: seconds).map(\.score).max()
    }

    private func allRuns() -> [RunResult] {
        guard let data = try? Data(contentsOf: runsURL) else { return [] }
        return (try? JSONDecoder().decode([RunResult].self, from: data)) ?? []
    }

    private func write(_ value: some Encodable, to url: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
}
