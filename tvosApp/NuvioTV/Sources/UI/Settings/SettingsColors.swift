import SwiftUI

enum SettingsAccent: String, CaseIterable, Identifiable {
    case white = "White"
    case sky = "Sky"
    case emerald = "Emerald"
    case rose = "Rose"
    case amber = "Amber"
    case violet = "Violet"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .white: return .white
        case .sky: return Color(red: 0.25, green: 0.62, blue: 0.96)
        case .emerald: return Color(red: 0.19, green: 0.78, blue: 0.48)
        case .rose: return Color(red: 0.95, green: 0.31, blue: 0.48)
        case .amber: return Color(red: 0.97, green: 0.72, blue: 0.26)
        case .violet: return Color(red: 0.60, green: 0.45, blue: 0.95)
        }
    }

    static func color(for rawValue: String) -> Color {
        SettingsAccent(rawValue: rawValue)?.color ?? SettingsAccent.white.color
    }
}

/// Dark background tints for the app body. Distinct from `SettingsAccent`
/// (which are bright focus/accent colors unsuitable as a full-screen fill).
enum SettingsBackground: String, CaseIterable, Identifiable {
    case charcoal = "Charcoal"
    case black = "Black"
    case midnight = "Midnight"
    case forest = "Forest"
    case plum = "Plum"
    case slate = "Slate"
    case wine = "Wine"
    case ocean = "Ocean"
    case indigo = "Indigo"
    case crimson = "Crimson"
    case rust = "Rust"
    case teal = "Teal"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .charcoal: return Color(red: 13.0 / 255.0, green: 13.0 / 255.0, blue: 13.0 / 255.0)
        case .black: return .black
        case .midnight: return Color(red: 0.020, green: 0.030, blue: 0.065)
        case .forest: return Color(red: 0.018, green: 0.048, blue: 0.036)
        case .plum: return Color(red: 0.045, green: 0.020, blue: 0.060)
        case .slate: return Color(red: 0.040, green: 0.046, blue: 0.056)
        case .wine: return Color(red: 0.110, green: 0.015, blue: 0.040)
        case .ocean: return Color(red: 0.012, green: 0.055, blue: 0.085)
        case .indigo: return Color(red: 0.035, green: 0.028, blue: 0.100)
        case .crimson: return Color(red: 0.130, green: 0.012, blue: 0.025)
        case .rust: return Color(red: 0.100, green: 0.040, blue: 0.012)
        case .teal: return Color(red: 0.012, green: 0.070, blue: 0.065)
        }
    }

    /// A slightly brighter swatch fill so dark tints stay visible in the picker.
    var swatchColor: Color {
        switch self {
        case .charcoal: return Color(red: 0.16, green: 0.16, blue: 0.18)
        case .black: return Color(red: 0.07, green: 0.07, blue: 0.07)
        case .midnight: return Color(red: 0.12, green: 0.18, blue: 0.34)
        case .forest: return Color(red: 0.10, green: 0.28, blue: 0.20)
        case .plum: return Color(red: 0.26, green: 0.12, blue: 0.34)
        case .slate: return Color(red: 0.24, green: 0.27, blue: 0.32)
        case .wine: return Color(red: 0.52, green: 0.09, blue: 0.20)
        case .ocean: return Color(red: 0.09, green: 0.36, blue: 0.50)
        case .indigo: return Color(red: 0.24, green: 0.19, blue: 0.56)
        case .crimson: return Color(red: 0.64, green: 0.11, blue: 0.14)
        case .rust: return Color(red: 0.56, green: 0.27, blue: 0.09)
        case .teal: return Color(red: 0.07, green: 0.42, blue: 0.39)
        }
    }

    static func color(for rawValue: String) -> Color {
        SettingsBackground(rawValue: rawValue)?.color ?? SettingsBackground.charcoal.color
    }
}
