import Testing
@testable import AimCore

@Test func degreesPerCountFromDpiAndCmPer360() {
    // 800 DPI, 34.64 cm per turn = 10910 counts per turn
    let d = Sensitivity.degreesPerCount(dpi: 800, cmPer360: 34.64)
    #expect(abs(d - 0.033) < 0.0001)
}

@Test func cs2SensitivityToCmPer360() {
    // CS2 sens 1.5 at 800 DPI: 360 / (0.022 * 1.5 * 800) * 2.54 = 34.636 cm
    #expect(abs(Sensitivity.cmPer360(game: .cs2, sens: 1.5, dpi: 800) - 34.636) < 0.001)
}

@Test(arguments: Game.allCases) func gameSensitivityRoundTrips(game: Game) {
    let cm = Sensitivity.cmPer360(game: game, sens: 0.8, dpi: 1600)
    #expect(abs(Sensitivity.gameSens(game: game, cmPer360: cm, dpi: 1600) - 0.8) < 1e-9)
}

// One hand-computed value per game, so a wrong constant cannot hide behind the round trip.
@Test(arguments: [(Game.apex, 1.5, 34.636), (.valorant, 0.5, 32.657), (.overwatch2, 5.0, 34.636)])
func eachGameConvertsAKnownSensitivity(game: Game, sens: Double, cm: Double) {
    #expect(abs(Sensitivity.cmPer360(game: game, sens: sens, dpi: 800) - cm) < 0.001)
}
