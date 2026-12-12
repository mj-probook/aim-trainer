import Foundation


/// A sphere the player aims at. Positions are meters; the player's eye is the origin, looking down -Z.
public struct Target: Equatable, Sendable {
    public var id: Int
    public var position: SIMD3<Double>
    public var radius: Double
    /// 1 when spawned; `targetSwitch` drains it to 0.
    public var health: Double
    /// Seconds into the run when it appeared.
    public var spawnedAt: Double
}

public struct RunStats: Equatable, Sendable {
    public var shots = 0
    public var hits = 0
    public var kills = 0
    public var killMsTotal = 0.0
    public var onTargetSeconds = 0.0
}

/// One timed run of one drill. Holds every game rule; the app only feeds it input and draws `targets`.
public struct DrillSession {
    public let kind: DrillKind
    public let seconds: Int
    public private(set) var yaw = 0.0    // degrees, positive turns right
    public private(set) var pitch = 0.0  // degrees, positive looks up
    public private(set) var targets: [Target] = []
    public private(set) var stats = RunStats()
    public private(set) var remaining: Double
    public var finished: Bool { remaining <= 0 }

    /// Targets sit on a wall this far in front of the player.
    public static let wallDistance = 6.0
    public static let wallHalfWidth = 4.0
    public static let wallHalfHeight = 2.25
    static let maxPitch = 89.0

    static let pinpointRadius = 0.12
    static let reactionTargetLifetime = 2.0
    static let trackRadius = 0.3
    static let strafeSpeed = 3.0  // meters per second
    static let switchHoldSeconds = 0.5

    /// `smoothTrack` only: the four sine phases of this run's path.
    private var phases: [Double] = []
    /// `strafeTrack` only.
    private var strafeDirection = 1.0
    private var reversesAt = 0.0

    /// `reactionFlick` only: when the next target appears. Nil while one is showing.
    private var appearsAt: Double?
    private var rng: SeededRandom
    private var nextID = 0
    private var elapsed: Double { Double(seconds) - remaining }

    public init(kind: DrillKind, seconds: Int, seed: UInt64) {
        self.kind = kind
        self.seconds = seconds
        remaining = Double(seconds)
        rng = SeededRandom(seed: seed)
        switch kind {
        case .gridFlick: for _ in 0..<3 { spawnOnFreeGridCell() }
        case .pinpoint: spawnAtRandomSpot(radius: Self.pinpointRadius)
        case .reactionFlick: scheduleAppearance()
        case .smoothTrack:
            phases = (0..<4).map { _ in Double.random(in: 0..<(2 * .pi), using: &rng) }
            spawn(at: smoothPathPosition(), radius: Self.trackRadius)
        case .strafeTrack:
            spawn(at: SIMD2(0, 0), radius: Self.trackRadius)
            scheduleReverse()
        case .targetSwitch: for _ in 0..<4 { spawnClearOfOthers() }
        }
    }

    /// `dx` and `dy` are mouse counts. Positive `dy` is the mouse pulled toward the player, which looks down.
    public mutating func turn(dx: Double, dy: Double, degreesPerCount: Double) {
        yaw += dx * degreesPerCount
        pitch = min(max(pitch - dy * degreesPerCount, -Self.maxPitch), Self.maxPitch)
    }

    /// Advances the run. `firePressed` is true only on the frame the button went down.
    public mutating func step(dt: Double, firePressed: Bool, fireHeld: Bool) {
        guard !finished else { return }
        let dt = max(0, min(dt, remaining))  // time never runs backward or past the end
        remaining -= dt
        switch kind {
        case .gridFlick, .pinpoint:
            if firePressed { fire() }
        case .reactionFlick:
            if firePressed { fire() }
            stepReactionFlick()
        case .smoothTrack:
            let xy = smoothPathPosition()
            targets[0].position.x = xy.x
            targets[0].position.y = xy.y
            countTimeOnTarget(dt)
        case .strafeTrack:
            stepStrafe(dt)
            countTimeOnTarget(dt)
        case .targetSwitch:
            if fireHeld { drainTargetUnderCrosshair(dt) }
        }
    }

    public func result(at date: Date) -> RunResult {
        let fraction = seconds > 0 ? stats.onTargetSeconds / Double(seconds) : 0
        var hits = stats.hits
        var onTarget: Double?
        let score: Double
        switch kind {
        case .gridFlick, .pinpoint, .reactionFlick:
            score = stats.shots == 0 ? 0 : Double(stats.hits * 100) * Double(stats.hits) / Double(stats.shots)
        case .smoothTrack, .strafeTrack:
            score = 10_000 * fraction
            onTarget = fraction
        case .targetSwitch:
            score = Double(stats.kills * 100)
            hits = stats.kills
        }
        return RunResult(
            drill: kind, finishedAt: date, seconds: seconds, score: Int(score.rounded()),
            shots: stats.shots, hits: hits,
            avgKillMs: stats.kills == 0 ? nil : Int((stats.killMsTotal / Double(stats.kills)).rounded()),
            onTargetFraction: onTarget)
    }

    private mutating func countTimeOnTarget(_ dt: Double) {
        if targetUnderCrosshair() != nil { stats.onTargetSeconds += dt }
    }

    /// Two sine waves per axis, so the path curves and never repeats soon. Peaks stay inside the wall.
    private func smoothPathPosition() -> SIMD2<Double> {
        let t = elapsed
        return SIMD2(
            2.5 * sin(0.7 * t + phases[0]) + 1.0 * sin(1.9 * t + phases[1]),
            1.2 * sin(0.9 * t + phases[2]) + 0.5 * sin(2.3 * t + phases[3]))
    }

    private mutating func stepStrafe(_ dt: Double) {
        if elapsed >= reversesAt {
            strafeDirection = -strafeDirection
            scheduleReverse()
        }
        let limit = Self.wallHalfWidth - Self.trackRadius
        if abs(targets[0].position.x + strafeDirection * Self.strafeSpeed * dt) > limit {
            strafeDirection = -strafeDirection
        }
        let x = targets[0].position.x + strafeDirection * Self.strafeSpeed * dt
        targets[0].position.x = min(max(x, -limit), limit)  // a very long frame still ends on the wall
    }

    private mutating func scheduleReverse() {
        reversesAt = elapsed + Double.random(in: 0.3...1.0, using: &rng)
    }

    private mutating func drainTargetUnderCrosshair(_ dt: Double) {
        guard let i = targetUnderCrosshair() else { return }
        targets[i].health -= dt / Self.switchHoldSeconds
        guard targets[i].health <= 1e-9 else { return }
        stats.kills += 1
        stats.killMsTotal += (elapsed - targets[i].spawnedAt) * 1000
        targets.remove(at: i)
        spawnClearOfOthers()
    }

    private mutating func stepReactionFlick() {
        let now = elapsed
        targets.removeAll { now - $0.spawnedAt >= Self.reactionTargetLifetime }
        guard targets.isEmpty else { return }
        if let at = appearsAt {
            if elapsed >= at {
                appearsAt = nil
                spawnAtRandomSpot(radius: 0.25)
            }
        } else {
            scheduleAppearance()
        }
    }

    private mutating func scheduleAppearance() {
        appearsAt = elapsed + Double.random(in: 0.5...1.5, using: &rng)
    }

    private mutating func fire() {
        stats.shots += 1
        guard let i = targetUnderCrosshair() else { return }
        stats.hits += 1
        stats.kills += 1
        stats.killMsTotal += (elapsed - targets[i].spawnedAt) * 1000
        let cleared = targets.remove(at: i)
        switch kind {
        case .gridFlick: spawnOnFreeGridCell(except: cleared.position)
        case .pinpoint: spawnAtRandomSpot(radius: Self.pinpointRadius)
        case .reactionFlick: break  // schedules its next target in step
        case .smoothTrack, .strafeTrack, .targetSwitch: break  // never call fire
        }
    }

    /// Index of the nearest target the crosshair ray passes through.
    private func targetUnderCrosshair() -> Int? {
        let y = yaw * .pi / 180, p = pitch * .pi / 180
        let forward = SIMD3(sin(y) * cos(p), sin(p), -cos(y) * cos(p))
        var best: (index: Int, along: Double)?
        for (i, t) in targets.enumerated() {
            let along = (t.position * forward).sum()
            guard along > 0 else { continue }
            let off = t.position - forward * along
            guard (off * off).sum() <= t.radius * t.radius else { continue }
            if best == nil || along < best!.along { best = (i, along) }
        }
        return best?.index
    }

    private mutating func spawn(at xy: SIMD2<Double>, radius: Double) {
        targets.append(Target(
            id: nextID, position: SIMD3(xy.x, xy.y, -Self.wallDistance),
            radius: radius, health: 1, spawnedAt: elapsed))
        nextID += 1
    }

    private mutating func spawnAtRandomSpot(radius: Double) {
        let x = Self.wallHalfWidth - radius, y = Self.wallHalfHeight - radius
        spawn(at: SIMD2(.random(in: -x...x, using: &rng), .random(in: -y...y, using: &rng)), radius: radius)
    }

    /// `targetSwitch`: a random spot at least a radius clear of every other target. Gives up after 50 tries and overlaps.
    private mutating func spawnClearOfOthers() {
        let r = Self.trackRadius
        let x = Self.wallHalfWidth - r, y = Self.wallHalfHeight - r
        var spot = SIMD2(0.0, 0.0)
        for _ in 0..<50 {
            spot = SIMD2(.random(in: -x...x, using: &rng), .random(in: -y...y, using: &rng))
            let clear = targets.allSatisfy {
                let d = SIMD2($0.position.x, $0.position.y) - spot
                return (d * d).sum() >= (3 * r) * (3 * r)  // a gap of one radius, so two never read as one
            }
            if clear { break }
        }
        spawn(at: spot, radius: r)
    }

    /// `except` is the cell just cleared: reusing it would hand the player a hit without moving.
    private mutating func spawnOnFreeGridCell(except cleared: SIMD3<Double>? = nil) {
        var free: [SIMD2<Double>] = []
        for col in -2...2 {
            for row in -2...2 {
                let cell = SIMD2(Double(col) * 1.0, Double(row) * 0.8)
                let taken = targets.map(\.position) + (cleared.map { [$0] } ?? [])
                if !taken.contains(where: { $0.x == cell.x && $0.y == cell.y }) {
                    free.append(cell)
                }
            }
        }
        spawn(at: free.randomElement(using: &rng)!, radius: 0.35)
    }
}
