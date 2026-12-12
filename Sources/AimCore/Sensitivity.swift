/// A game whose sensitivity number the app converts to and from cm per 360.
public enum Game: String, CaseIterable, Sendable {
    case cs2, apex, valorant, overwatch2

    public var displayName: String {
        switch self {
        case .cs2: "Counter-Strike 2"
        case .apex: "Apex Legends"
        case .valorant: "Valorant"
        case .overwatch2: "Overwatch 2"
        }
    }

    /// Degrees the view turns per mouse count at in-game sensitivity 1.
    public var degreesPerCountAtSens1: Double {
        switch self {
        case .cs2, .apex: 0.022
        case .valorant: 0.07
        case .overwatch2: 0.0066
        }
    }
}

/// Sensitivity is stored as centimeters of mouse travel per 360 degree turn.
public enum Sensitivity {
    static let cmPerInch = 2.54

    public static func degreesPerCount(dpi: Int, cmPer360: Double) -> Double {
        360 / (Double(dpi) * cmPer360 / cmPerInch)
    }

    public static func cmPer360(game: Game, sens: Double, dpi: Int) -> Double {
        360 / (game.degreesPerCountAtSens1 * sens * Double(dpi)) * cmPerInch
    }

    public static func gameSens(game: Game, cmPer360: Double, dpi: Int) -> Double {
        360 / (game.degreesPerCountAtSens1 * cmPer360 * Double(dpi)) * cmPerInch
    }
}
