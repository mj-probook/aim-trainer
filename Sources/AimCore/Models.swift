import Foundation

public enum DrillKind: String, Codable, CaseIterable, Sendable {
    case gridFlick      // 3 large targets on a 5x5 wall grid; click each
    case pinpoint       // 1 small target at a random wall spot; click it
    case reactionFlick  // 1 target after a random 0.5-1.5 s wait; gone after 2 s
    case smoothTrack    // 1 target on a smooth curved path; keep the crosshair on it
    case strafeTrack    // 1 target moving sideways, reversing at random; keep on it
    case targetSwitch   // 4 targets; hold fire on one for 0.5 s to clear it
}

public struct RunResult: Codable, Equatable, Sendable {
    public var drill: DrillKind          // which drill; history and best score group by this
    public var finishedAt: Date          // orders the history list
    public var seconds: Int              // run length, so 30 s and 60 s runs are not compared
    public var score: Int                // the one number shown large and used for "best"
    public var shots: Int                // clicks fired; 0 for the tracking drills and targetSwitch
    public var hits: Int                 // clicks that hit, or targets cleared in targetSwitch
    public var avgKillMs: Int?           // mean time from spawn to clear; nil when nothing was cleared
    public var onTargetFraction: Double? // share of time on target; nil outside the tracking drills

    public init(drill: DrillKind, finishedAt: Date, seconds: Int, score: Int, shots: Int, hits: Int,
                avgKillMs: Int?, onTargetFraction: Double?) {
        self.drill = drill
        self.finishedAt = finishedAt
        self.seconds = seconds
        self.score = score
        self.shots = shots
        self.hits = hits
        self.avgKillMs = avgKillMs
        self.onTargetFraction = onTargetFraction
    }
}

public struct Crosshair: Codable, Equatable, Sendable {
    public enum Shape: String, Codable, CaseIterable, Sendable { case dot, cross, both }
    public var shape: Shape = .cross
    public var size: Double = 6            // points
    public var colorHex: String = "#00FF88"
    public init() {}
}

public struct Settings: Codable, Equatable, Sendable {
    public var dpi = 800                   // from the mouse, or typed when the mouse cannot be read
    public var cmPer360 = 34.6             // hand travel for a full turn; the one stored sensitivity
    public var fieldOfView = 103.0         // horizontal degrees, 60-130
    public var crosshair = Crosshair()     // drawn at screen center
    public var drillSeconds = 60           // length of every run: 30, 60 or 120
    public init() {}
}
