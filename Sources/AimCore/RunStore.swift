import Foundation

/// Settings and run history as two JSON files in one folder.
public struct RunStore {
    public let directory: URL

    public init(directory: URL) { self.directory = directory }

    private var settingsURL: URL { directory.appendingPathComponent("settings.json") }
    private var runsURL: URL { directory.appendingPathComponent("runs.json") }

    /// Defaults when the file is missing or unreadable.
    public func loadSettings() -> Settings {
        guard let data = try? Data(contentsOf: settingsURL),
              let settings = try? JSONDecoder().decode(Settings.self, from: data)
        else { return Settings() }
        return settings
    }

    public func save(_ settings: Settings) throws { try write(settings, to: settingsURL) }

    public func append(_ run: RunResult) throws { try write(allRuns() + [run], to: runsURL) }

    /// Newest first.
    public func runs(for drill: DrillKind) -> [RunResult] {
        allRuns().filter { $0.drill == drill }.sorted { $0.finishedAt > $1.finishedAt }
    }

    public func best(for drill: DrillKind, seconds: Int) -> Int? {
        allRuns().filter { $0.drill == drill && $0.seconds == seconds }.map(\.score).max()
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
