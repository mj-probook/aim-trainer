import Foundation
import Testing
@testable import AimCore

/// Turns the view so the crosshair points at the center of `target`.
func aim(_ s: inout DrillSession, at target: Target) {
    let p = target.position
    let yaw = atan2(p.x, -p.z) * 180 / .pi
    let pitch = atan2(p.y, (p.x * p.x + p.z * p.z).squareRoot()) * 180 / .pi
    s.turn(dx: yaw - s.yaw, dy: -(pitch - s.pitch), degreesPerCount: 1)
}

/// Turns the view to a spot on the wall where no target is.
func aimAway(_ s: inout DrillSession) {
    s.turn(dx: 80 - s.yaw, dy: 0, degreesPerCount: 1)
}

@Test func turningMovesTheViewAndPitchStopsBeforeStraightUp() {
    var s = DrillSession(kind: .gridFlick, seconds: 30, seed: 1)
    s.turn(dx: 100, dy: 0, degreesPerCount: 0.05)
    #expect(abs(s.yaw - 5) < 1e-9)
    s.turn(dx: 0, dy: -100_000, degreesPerCount: 0.05)  // mouse pushed away = look up
    #expect(s.pitch == 89)
}

@Test func gridFlickStartsWithThreeTargetsOnDifferentCells() {
    let s = DrillSession(kind: .gridFlick, seconds: 30, seed: 7)
    #expect(s.targets.count == 3)
    #expect(Set(s.targets.map { "\($0.position.x),\($0.position.y)" }).count == 3)
}

@Test func clickingATargetCountsAHitAndPutsANewOneOnAFreeCell() {
    var s = DrillSession(kind: .gridFlick, seconds: 30, seed: 7)
    let first = s.targets[0]
    aim(&s, at: first)
    s.step(dt: 0.25, firePressed: true, fireHeld: true)
    #expect(s.stats.shots == 1 && s.stats.hits == 1)
    #expect(s.stats.killMsTotal == 250)
    #expect(s.targets.count == 3)
    #expect(!s.targets.contains { $0.id == first.id })
    #expect(!s.targets.contains { $0.position == first.position })
    #expect(Set(s.targets.map { "\($0.position.x),\($0.position.y)" }).count == 3)
}

@Test func clickingEmptyWallIsAMiss() {
    var s = DrillSession(kind: .gridFlick, seconds: 30, seed: 7)
    aimAway(&s)
    s.step(dt: 0.1, firePressed: true, fireHeld: true)
    #expect(s.stats.shots == 1 && s.stats.hits == 0 && s.targets.count == 3)
}

@Test func theRunEndsWhenTheClockRunsOutAndThenIgnoresInput() {
    var s = DrillSession(kind: .gridFlick, seconds: 30, seed: 7)
    s.step(dt: 29.5, firePressed: false, fireHeld: false)
    #expect(!s.finished)
    s.step(dt: 1, firePressed: false, fireHeld: false)
    #expect(s.finished && s.remaining == 0)
    aim(&s, at: s.targets[0])
    s.step(dt: 0.1, firePressed: true, fireHeld: true)
    #expect(s.stats.shots == 0)
}

// MARK: pinpoint and reactionFlick

@Test func pinpointHasOneSmallTargetInsideTheWall() {
    var s = DrillSession(kind: .pinpoint, seconds: 30, seed: 3)
    for _ in 0..<50 {
        #expect(s.targets.count == 1)
        let t = s.targets[0]
        #expect(t.radius == 0.12)
        #expect(abs(t.position.x) <= DrillSession.wallHalfWidth - t.radius)
        #expect(abs(t.position.y) <= DrillSession.wallHalfHeight - t.radius)
        aim(&s, at: t)
        s.step(dt: 0.1, firePressed: true, fireHeld: true)
    }
    #expect(s.stats.hits == 50)
}

@Test func reactionFlickShowsItsTargetAfterAWaitOfHalfToOneAndAHalfSeconds() {
    var s = DrillSession(kind: .reactionFlick, seconds: 30, seed: 5)
    #expect(s.targets.isEmpty)
    s.step(dt: 0.49, firePressed: false, fireHeld: false)
    #expect(s.targets.isEmpty)
    s.step(dt: 1.02, firePressed: false, fireHeld: false)
    #expect(s.targets.count == 1)
}

@Test func reactionFlickTargetLeavesAfterTwoSecondsAndAnotherComesLater() {
    var s = DrillSession(kind: .reactionFlick, seconds: 30, seed: 5)
    s.step(dt: 1.51, firePressed: false, fireHeld: false)
    let first = s.targets[0].id
    for _ in 0..<21 { s.step(dt: 0.1, firePressed: false, fireHeld: false) }
    #expect(s.targets.isEmpty)
    s.step(dt: 1.51, firePressed: false, fireHeld: false)
    #expect(s.targets.count == 1 && s.targets[0].id != first)
}

@Test func reactionFlickHitRecordsTheTimeSinceTheTargetAppeared() {
    var s = DrillSession(kind: .reactionFlick, seconds: 30, seed: 5)
    while s.targets.isEmpty { s.step(dt: 0.01, firePressed: false, fireHeld: false) }
    aim(&s, at: s.targets[0])
    s.step(dt: 0.2, firePressed: true, fireHeld: true)
    #expect(s.stats.hits == 1 && s.targets.isEmpty)
    #expect(abs(s.stats.killMsTotal - 200) < 1e-6)
}

// MARK: tracking drills

@Test(arguments: [DrillKind.smoothTrack, .strafeTrack])
func trackingTargetKeepsMovingAndStaysOnTheWall(kind: DrillKind) {
    var s = DrillSession(kind: kind, seconds: 60, seed: 11)
    var xs: Set<Double> = []
    while !s.finished {
        #expect(s.targets.count == 1)
        let t = s.targets[0]
        #expect(abs(t.position.x) <= DrillSession.wallHalfWidth - t.radius + 1e-9)
        #expect(abs(t.position.y) <= DrillSession.wallHalfHeight - t.radius + 1e-9)
        xs.insert(t.position.x)
        s.step(dt: 0.01, firePressed: false, fireHeld: false)
    }
    #expect(xs.count > 100)  // a strafing target revisits the same spots
}

@Test(arguments: [DrillKind.smoothTrack, .strafeTrack])
func timeOnTargetCountsOnlyWhileTheCrosshairIsOnIt(kind: DrillKind) {
    var s = DrillSession(kind: kind, seconds: 30, seed: 11)
    for _ in 0..<500 {
        aim(&s, at: s.targets[0])
        s.step(dt: 0.01, firePressed: false, fireHeld: false)
    }
    #expect(abs(s.stats.onTargetSeconds - 5) < 1e-6)
    for _ in 0..<500 {
        aimAway(&s)
        s.step(dt: 0.01, firePressed: false, fireHeld: false)
    }
    #expect(abs(s.stats.onTargetSeconds - 5) < 1e-6)
    #expect(s.stats.shots == 0)
}

@Test func strafeTargetMovesSidewaysAtThreeMetersPerSecondAndReverses() {
    var s = DrillSession(kind: .strafeTrack, seconds: 30, seed: 11)
    var directions: Set<Double> = []
    for _ in 0..<1000 {
        let before = s.targets[0].position
        s.step(dt: 0.01, firePressed: false, fireHeld: false)
        let after = s.targets[0].position
        #expect(after.y == before.y)
        #expect(abs(abs(after.x - before.x) - 0.03) < 1e-9)
        directions.insert((after.x - before.x).sign == .minus ? -1 : 1)
    }
    #expect(directions == [-1, 1])
}

// MARK: targetSwitch

@Test func targetSwitchStartsWithFourTargetsThatDoNotOverlap() {
    let s = DrillSession(kind: .targetSwitch, seconds: 30, seed: 2)
    #expect(s.targets.count == 4)
    for a in s.targets {
        for b in s.targets where a.id != b.id {
            let d = a.position - b.position
            #expect((d * d).sum().squareRoot() >= a.radius + b.radius)
        }
    }
}

@Test func holdingFireOnATargetForHalfASecondClearsIt() {
    var s = DrillSession(kind: .targetSwitch, seconds: 30, seed: 2)
    let t = s.targets[0]
    aim(&s, at: t)
    for _ in 0..<20 { s.step(dt: 0.01, firePressed: false, fireHeld: false) }  // on it, not firing
    #expect(s.targets.first { $0.id == t.id }?.health == 1)
    for _ in 0..<25 { s.step(dt: 0.01, firePressed: false, fireHeld: true) }
    #expect(abs(s.targets.first { $0.id == t.id }!.health - 0.5) < 1e-9)
    for _ in 0..<26 { s.step(dt: 0.01, firePressed: false, fireHeld: true) }
    #expect(!s.targets.contains { $0.id == t.id })
    #expect(s.stats.kills == 1 && s.targets.count == 4)
}

// MARK: result

@Test func clickDrillScoreIsHitsTimesHundredTimesAccuracy() {
    var s = DrillSession(kind: .gridFlick, seconds: 30, seed: 7)
    for _ in 0..<3 {
        aim(&s, at: s.targets[0])
        s.step(dt: 0.4, firePressed: true, fireHeld: true)
    }
    aimAway(&s)
    s.step(dt: 0.4, firePressed: true, fireHeld: true)
    let r = s.result(at: Date(timeIntervalSince1970: 0))
    #expect(r.drill == .gridFlick && r.seconds == 30)
    #expect(r.shots == 4 && r.hits == 3)
    #expect(r.score == 225)  // 3 * 100 * 3/4
    #expect(r.avgKillMs != nil && r.onTargetFraction == nil)
}

@Test func aRunWithNoShotsScoresZero() {
    let r = DrillSession(kind: .pinpoint, seconds: 30, seed: 7).result(at: Date())
    #expect(r.score == 0 && r.avgKillMs == nil)
}

@Test func trackingScoreIsTenThousandTimesShareOfTimeOnTarget() {
    var s = DrillSession(kind: .smoothTrack, seconds: 30, seed: 11)
    for _ in 0..<1500 {
        aim(&s, at: s.targets[0])
        s.step(dt: 0.01, firePressed: false, fireHeld: false)
    }
    let r = s.result(at: Date())
    #expect(r.score == 5000)
    #expect(abs(r.onTargetFraction! - 0.5) < 1e-6 && r.avgKillMs == nil)
}

@Test func targetSwitchScoreIsHundredPerTargetCleared() {
    var s = DrillSession(kind: .targetSwitch, seconds: 30, seed: 2)
    for _ in 0..<2 {
        aim(&s, at: s.targets[0])
        for _ in 0..<51 { s.step(dt: 0.01, firePressed: false, fireHeld: true) }
    }
    let r = s.result(at: Date())
    #expect(r.score == 200 && r.hits == 2)
}

@Test(arguments: DrillKind.allCases) func theSameSeedReplaysTheSameRun(kind: DrillKind) {
    func play() -> (RunStats, [Target]) {
        var s = DrillSession(kind: kind, seconds: 30, seed: 99)
        for i in 0..<2000 {
            s.turn(dx: Double(i % 7) - 3, dy: Double(i % 5) - 2, degreesPerCount: 0.05)
            s.step(dt: 0.01, firePressed: i % 13 == 0, fireHeld: i % 3 != 0)
        }
        return (s.stats, s.targets)
    }
    let a = play(), b = play()
    #expect(a.0 == b.0 && a.1 == b.1)
}

// MARK: review round 1

@Test(arguments: DrillKind.allCases) func aZeroLengthRunScoresZeroInsteadOfCrashing(kind: DrillKind) {
    let s = DrillSession(kind: kind, seconds: 0, seed: 1)
    #expect(s.finished && s.result(at: Date()).score == 0)
}

@Test func gridFlickNeverPutsTheNewTargetWhereTheClearedOneWas() {
    var s = DrillSession(kind: .gridFlick, seconds: 120, seed: 21)
    for _ in 0..<1000 {
        let cleared = s.targets[0].position
        aim(&s, at: s.targets[0])
        s.step(dt: 0.05, firePressed: true, fireHeld: true)
        #expect(!s.targets.contains { $0.position == cleared })
    }
    #expect(s.stats.hits == 1000)
}
