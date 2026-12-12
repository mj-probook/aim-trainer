import Foundation
import Testing
@testable import AimCore

/// Random inputs. Each test names the guarantee it checks.

@Test func parseDPINeverCrashesAndOnlyAcceptsSuccessfulDpiReplies() {
    var rng = SeededRandom(seed: 42)
    for _ in 0..<20_000 {
        let length = Bool.random(using: &rng) ? 90 : Int.random(in: 0...200, using: &rng)
        var bytes = (0..<length).map { _ in UInt8.random(in: 0...255, using: &rng) }
        if length == 90, Bool.random(using: &rng) { bytes[0] = 0x02; bytes[6] = 0x04; bytes[7] = 0x85 }
        if let dpi = try? RazerReport.parseDPI(bytes) {
            #expect(bytes.count == 90 && bytes[0] == 0x02 && bytes[6] == 0x04 && bytes[7] == 0x85)
            #expect((0...65535).contains(dpi.x) && (0...65535).contains(dpi.y))
        }
    }
}

@Test func anyWrittenDpiReadsBackClampedThroughTheSameBytes() {
    var rng = SeededRandom(seed: 43)
    for _ in 0..<5_000 {
        let asked = Int.random(in: -100_000...200_000, using: &rng)
        var reply = RazerReport.writeDPI(x: asked, y: asked)
        reply[0] = 0x02; reply[7] = 0x85  // what the mouse would answer to a read
        let dpi = try! RazerReport.parseDPI(reply)
        #expect(dpi.x == min(max(asked, 100), 50_000) && dpi.y == dpi.x)
    }
}

@Test(arguments: DrillKind.allCases) func randomPlayKeepsEveryDrillSane(kind: DrillKind) {
    var rng = SeededRandom(seed: 44)
    for seed in 0..<40 {
        var s = DrillSession(kind: kind, seconds: 30, seed: UInt64(seed))
        var last = s.stats
        var steps = 0
        while !s.finished && steps < 100_000 {
            steps += 1
            s.turn(dx: .random(in: -4000...4000, using: &rng), dy: .random(in: -4000...4000, using: &rng),
                   degreesPerCount: .random(in: 0.001...0.2, using: &rng))
            let dt = [0, -0.5, 0.0001, 0.008, 0.016, 0.1, 3].randomElement(using: &rng)!
            let before = s.remaining
            s.step(dt: dt, firePressed: .random(using: &rng), fireHeld: .random(using: &rng))
            #expect(s.remaining <= before && s.remaining >= 0)
            #expect(abs(s.pitch) <= 89 && s.yaw.isFinite)
            #expect(s.stats.hits <= s.stats.shots || kind == .targetSwitch)
            #expect(s.stats.shots >= last.shots && s.stats.kills >= last.kills)
            #expect(s.stats.onTargetSeconds >= last.onTargetSeconds && s.stats.onTargetSeconds <= 30 + 1e-9)
            for t in s.targets {
                #expect(abs(t.position.x) <= DrillSession.wallHalfWidth && abs(t.position.y) <= DrillSession.wallHalfHeight)
                #expect(t.health > 0 && t.health <= 1)
            }
            last = s.stats
        }
        #expect(s.finished)
        let r = s.result(at: Date())
        #expect(r.score >= 0 && r.score <= 100 * max(r.hits, 100))
    }
}
