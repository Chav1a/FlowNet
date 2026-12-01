import SwiftUI

/// Typeface options available for subtitle rendering.
enum SubtitleFontOption: String, CaseIterable, Identifiable {
    case system = "System"
    case rounded = "Rounded"
    case serif = "Serif"
    case monospaced = "Monospaced"
    case trebuchetMS = "Trebuchet MS"
    case helveticaNeue = "Helvetica Neue"
    case futura = "Futura"
    case avenirNext = "Avenir Next"
    case georgia = "Georgia"
    case menlo = "Menlo"
    case courierNew = "Courier New"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .rounded: return "Rounded"
        case .serif: return "Serif"
        case .monospaced: return "Monospace"
        case .trebuchetMS: return "Trebuchet MS"
        case .helveticaNeue: return "Helvetica Neue"
        case .futura: return "Futura"
        case .avenirNext: return "Avenir Next"
        case .georgia: return "Georgia"
        case .menlo: return "Menlo"
        case .courierNew: return "Courier New"
        }
    }

    var mpvFontName: String {
        switch self {
        case .system: return ""
        case .rounded: return "Arial Rounded MT Bold"
        case .serif: return "Times New Roman"
        case .monospaced: return "Courier"
        default: return rawValue
        }
    }
}

/// Screen placement options for subtitles.
enum SubtitleVerticalPosition: String, CaseIterable, Identifiable {
    case bottom = "Bottom"
    case top = "Top"

    var id: String { rawValue }
}

enum SubtitleStyleKey {
    static let fontName = "nuvio.tv.settings.subtitleStyle.fontName"
    static let textSize = "nuvio.tv.settings.subtitleStyle.textSize"
    static let bold = "nuvio.tv.settings.subtitleStyle.bold"
    static let verticalAlignment = "nuvio.tv.settings.subtitleStyle.verticalAlignment"
    static let bottomOffset = "nuvio.tv.settings.subtitleStyle.bottomOffset"
    static let horizontalMargin = "nuvio.tv.settings.subtitleStyle.horizontalMargin"
    static let letterSpacing = "nuvio.tv.settings.subtitleStyle.letterSpacing"
    static let textColor = "nuvio.tv.settings.subtitleStyle.textColor"
    static let textOpacity = "nuvio.tv.settings.subtitleStyle.textOpacity"
    static let outlineEnabled = "nuvio.tv.settings.subtitleStyle.outlineEnabled"
    static let outlineColor = "nuvio.tv.settings.subtitleStyle.outlineColor"
    static let outlineWidth = "nuvio.tv.settings.subtitleStyle.outlineWidth"
    static let backgroundEnabled = "nuvio.tv.settings.subtitleStyle.backgroundEnabled"
    static let backgroundColor = "nuvio.tv.settings.subtitleStyle.backgroundColor"
    static let backgroundOpacity = "nuvio.tv.settings.subtitleStyle.backgroundOpacity"
    static let selectedPresetID = "nuvio.tv.settings.subtitleStyle.selectedPresetID"
    static let customPresets = "nuvio.tv.settings.subtitleStyle.customPresets"

    static let all = [
        fontName, textSize, bold, verticalAlignment, bottomOffset, horizontalMargin, letterSpacing,
        textColor, textOpacity, outlineEnabled, outlineColor, outlineWidth,
        backgroundEnabled, backgroundColor, backgroundOpacity, selectedPresetID, customPresets
    ]
}

enum SubtitleStyleDefaults {
    static let fontName = SubtitleFontOption.system.rawValue
    static let textSize = 100        // percent, 5...220
    static let bold = false
    static let verticalAlignment = SubtitleVerticalPosition.bottom.rawValue
    static let bottomOffset = 20     // Positive raises bottom-aligned captions; negative lowers them.
    // Cancel the base 22-point margin at the minimum without moving text offscreen.
    static let bottomOffsetRange = -22...160
    static let horizontalMargin = 25 // 0...200, left+right inset (mpv default is 25)
    static let letterSpacing = 0     // -8...40, negative squeezes, positive opens the text
    static let textColor = "#FFFFFF"
    static let textOpacity = 100     // percent, 20...100
    static let outlineEnabled = true
    static let outlineColor = "#000000"
    static let outlineWidth = 2      // 1...8 pt
    static let backgroundEnabled = false
    static let backgroundColor = "#000000"
    static let backgroundOpacity = 65
}

/// Curated swatch palette shared by the text-color and outline-color pickers.
enum SubtitlePalette {
    static let colors: [String] = [
        "#FFFFFF", "#F2C94C", "#56CCF2", "#EB5757", "#6FCF97",
        "#9B51E0", "#F2994A", "#27AE60", "#2F80ED", "#000000"
    ]
}

/// Snapshot of the persisted subtitle appearance. Read by the player to style
/// every libmpv session and by the settings live preview. Defaults mirror
/// `SubtitleStyleDefaults` so a fresh install renders white, outlined captions.
struct SubtitleStyle: Codable, Equatable, Hashable, Sendable {
    var fontName: String = SubtitleStyleDefaults.fontName
    var textSize: Int = SubtitleStyleDefaults.textSize
    var bold: Bool = SubtitleStyleDefaults.bold
    var verticalAlignment: String = SubtitleStyleDefaults.verticalAlignment
    var bottomOffset: Int = SubtitleStyleDefaults.bottomOffset
    var horizontalMargin: Int = SubtitleStyleDefaults.horizontalMargin
    var letterSpacing: Int = SubtitleStyleDefaults.letterSpacing
    var textColorHex: String = SubtitleStyleDefaults.textColor
    var textOpacity: Int = SubtitleStyleDefaults.textOpacity
    var outlineEnabled: Bool = SubtitleStyleDefaults.outlineEnabled
    var outlineColorHex: String = SubtitleStyleDefaults.outlineColor
    var outlineWidth: Int = SubtitleStyleDefaults.outlineWidth
    var backgroundEnabled: Bool = SubtitleStyleDefaults.backgroundEnabled
    var backgroundColorHex: String = SubtitleStyleDefaults.backgroundColor
    var backgroundOpacity: Int = SubtitleStyleDefaults.backgroundOpacity

    func applyToDefaults(_ defaults: UserDefaults = ProfileSettings.current) {
        defaults.set(fontName, forKey: SubtitleStyleKey.fontName)
        defaults.set(textSize, forKey: SubtitleStyleKey.textSize)
        defaults.set(bold, forKey: SubtitleStyleKey.bold)
        defaults.set(verticalAlignment, forKey: SubtitleStyleKey.verticalAlignment)
        defaults.set(bottomOffset, forKey: SubtitleStyleKey.bottomOffset)
        defaults.set(horizontalMargin, forKey: SubtitleStyleKey.horizontalMargin)
        defaults.set(letterSpacing, forKey: SubtitleStyleKey.letterSpacing)
        defaults.set(textColorHex, forKey: SubtitleStyleKey.textColor)
        defaults.set(textOpacity, forKey: SubtitleStyleKey.textOpacity)
        defaults.set(outlineEnabled, forKey: SubtitleStyleKey.outlineEnabled)
        defaults.set(outlineColorHex, forKey: SubtitleStyleKey.outlineColor)
        defaults.set(outlineWidth, forKey: SubtitleStyleKey.outlineWidth)
        defaults.set(backgroundEnabled, forKey: SubtitleStyleKey.backgroundEnabled)
        defaults.set(backgroundColorHex, forKey: SubtitleStyleKey.backgroundColor)
        defaults.set(backgroundOpacity, forKey: SubtitleStyleKey.backgroundOpacity)
    }

    func matches(_ other: SubtitleStyle) -> Bool {
        fontName == other.fontName
            && textSize == other.textSize
            && bold == other.bold
            && verticalAlignment == other.verticalAlignment
            && bottomOffset == other.bottomOffset
            && horizontalMargin == other.horizontalMargin
            && letterSpacing == other.letterSpacing
            && textColorHex.caseInsensitiveCompare(other.textColorHex) == .orderedSame
            && textOpacity == other.textOpacity
            && outlineEnabled == other.outlineEnabled
            && outlineColorHex.caseInsensitiveCompare(other.outlineColorHex) == .orderedSame
            && outlineWidth == other.outlineWidth
            && backgroundEnabled == other.backgroundEnabled
            && backgroundColorHex.caseInsensitiveCompare(other.backgroundColorHex) == .orderedSame
            && backgroundOpacity == other.backgroundOpacity
    }

    static var current: SubtitleStyle {
        let defaults = ProfileSettings.current
        func intValue(_ key: String, _ fallback: Int) -> Int {
            defaults.object(forKey: key) == nil ? fallback : defaults.integer(forKey: key)
        }
        func boolValue(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
        }
        func stringValue(_ key: String, _ fallback: String) -> String {
            defaults.string(forKey: key) ?? fallback
        }
        return SubtitleStyle(
            fontName: stringValue(SubtitleStyleKey.fontName, SubtitleStyleDefaults.fontName),
            textSize: min(220, max(5, intValue(SubtitleStyleKey.textSize, SubtitleStyleDefaults.textSize))),
            bold: boolValue(SubtitleStyleKey.bold, SubtitleStyleDefaults.bold),
            verticalAlignment: stringValue(SubtitleStyleKey.verticalAlignment, SubtitleStyleDefaults.verticalAlignment),
            bottomOffset: min(SubtitleStyleDefaults.bottomOffsetRange.upperBound,
                              max(SubtitleStyleDefaults.bottomOffsetRange.lowerBound,
                                  intValue(SubtitleStyleKey.bottomOffset, SubtitleStyleDefaults.bottomOffset))),
            horizontalMargin: intValue(SubtitleStyleKey.horizontalMargin, SubtitleStyleDefaults.horizontalMargin),
            letterSpacing: intValue(SubtitleStyleKey.letterSpacing, SubtitleStyleDefaults.letterSpacing),
            textColorHex: stringValue(SubtitleStyleKey.textColor, SubtitleStyleDefaults.textColor),
            textOpacity: intValue(SubtitleStyleKey.textOpacity, SubtitleStyleDefaults.textOpacity),
            outlineEnabled: boolValue(SubtitleStyleKey.outlineEnabled, SubtitleStyleDefaults.outlineEnabled),
            outlineColorHex: stringValue(SubtitleStyleKey.outlineColor, SubtitleStyleDefaults.outlineColor),
            outlineWidth: min(8, max(1, intValue(SubtitleStyleKey.outlineWidth, SubtitleStyleDefaults.outlineWidth))),
            backgroundEnabled: boolValue(SubtitleStyleKey.backgroundEnabled, SubtitleStyleDefaults.backgroundEnabled),
            backgroundColorHex: stringValue(SubtitleStyleKey.backgroundColor, SubtitleStyleDefaults.backgroundColor),
            backgroundOpacity: intValue(SubtitleStyleKey.backgroundOpacity, SubtitleStyleDefaults.backgroundOpacity)
        )
    }

    func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        switch fontName {
        case "Rounded":
            return .system(size: size, weight: weight, design: .rounded)
        case "Serif":
            return .system(size: size, weight: weight, design: .serif)
        case "Monospace", "Monospaced":
            return .system(size: size, weight: weight, design: .monospaced)
        case "Helvetica Neue", "Trebuchet MS", "Futura", "Avenir Next", "Georgia", "Menlo", "Courier New":
            return .custom(fontName, size: size).weight(weight)
        default:
            // A family from Custom Fonts: by its regular face, a family name alone isn't a font name.
            if let face = SubtitleFontFaces.regularFaceName(family: fontName) {
                return .custom(face, size: size).weight(weight)
            }
            return .system(size: size, weight: weight, design: .default)
        }
    }

    var mpvFontName: String {
        switch fontName {
        case "System": return ""
        case "Rounded": return "Arial Rounded MT Bold"
        case "Serif": return "Times New Roman"
        case "Monospace", "Monospaced": return "Courier"
        default: return fontName
        }
    }

    // MARK: libmpv property mapping

    /// `sub-scale` — relative subtitle text size.
    var subScale: Double { min(max(Double(textSize) / 100.0, 0.05), 3.0) }
    /// Shared vertical margin for mpv and host-rendered captions. Negative
    /// adjustments reduce the existing 22-point base margin down to zero.
    var subMarginY: Int {
        22 + min(max(bottomOffset, SubtitleStyleDefaults.bottomOffsetRange.lowerBound),
                 SubtitleStyleDefaults.bottomOffsetRange.upperBound)
    }
    /// `sub-margin-x` — left+right screen inset in scaled pixels.
    var subMarginX: Int { min(max(horizontalMargin, 0), 200) }
    /// `sub-spacing` — extra letter spacing; negative squeezes, positive opens.
    var subSpacing: Int { min(max(letterSpacing, -8), 40) }
    /// `sub-outline-size` — 0 collapses the border entirely.
    var subOutlineSize: Double {
        guard outlineEnabled else { return 0.0 }
        return Double(min(max(outlineWidth, 1), 8)) * 1.5
    }
    /// `sub-color` — `#AARRGGBB`, alpha carries Text Opacity.
    var subColor: String { Self.mpvColor(hex: textColorHex, opacity: textOpacity) }
    /// `sub-outline-color` — always fully opaque.
    var subOutlineColor: String { Self.mpvColor(hex: outlineColorHex, opacity: 100) }
    /// `sub-back-color` — used by libmpv's background-box border style.
    var subBackgroundColor: String { Self.mpvColor(hex: backgroundColorHex, opacity: backgroundOpacity) }

    /// mpv expects colors as `#AARRGGBB`. Opacity is a 0–100 percentage.
    static func mpvColor(hex: String, opacity: Int) -> String {
        let raw = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let rgb = raw.count >= 6 ? String(raw.prefix(6)) : "FFFFFF"
        let alpha = Int((Double(min(max(opacity, 0), 100)) / 100.0 * 255.0).rounded())
        return String(format: "#%02X%@", alpha, rgb.uppercased())
    }
}

// MARK: - Subtitle Style Presets (Apple TV Built-in & Custom)

struct SubtitleStylePreset: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: String
    var name: String
    var isBuiltIn: Bool
    var style: SubtitleStyle

    init(id: String, name: String, isBuiltIn: Bool = false, style: SubtitleStyle) {
        self.id = id
        self.name = name
        self.isBuiltIn = isBuiltIn
        self.style = style
    }
}

extension SubtitleStylePreset {
    static let transparentBackground = SubtitleStylePreset(
        id: "appletv.transparentBackground",
        name: L10n.string("subtitle_style_transparent_bg", fallback: "Transparent Background"),
        isBuiltIn: true,
        style: SubtitleStyle(
            fontName: "System",
            textSize: 100,
            bold: false,
            verticalAlignment: "Bottom",
            bottomOffset: 20,
            horizontalMargin: 25,
            letterSpacing: 0,
            textColorHex: "#FFFFFF",
            textOpacity: 100,
            outlineEnabled: false,
            outlineColorHex: "#000000",
            outlineWidth: 2,
            backgroundEnabled: true,
            backgroundColorHex: "#000000",
            backgroundOpacity: 55
        )
    )

    static let largeText = SubtitleStylePreset(
        id: "appletv.largeText",
        name: L10n.string("subtitle_style_large_text", fallback: "Large Text"),
        isBuiltIn: true,
        style: SubtitleStyle(
            fontName: "System",
            textSize: 135,
            bold: true,
            verticalAlignment: "Bottom",
            bottomOffset: 20,
            horizontalMargin: 25,
            letterSpacing: 0,
            textColorHex: "#FFFFFF",
            textOpacity: 100,
            outlineEnabled: false,
            outlineColorHex: "#000000",
            outlineWidth: 2,
            backgroundEnabled: true,
            backgroundColorHex: "#000000",
            backgroundOpacity: 60
        )
    )

    static let classic = SubtitleStylePreset(
        id: "appletv.classic",
        name: L10n.string("subtitle_style_classic", fallback: "Classic"),
        isBuiltIn: true,
        style: SubtitleStyle(
            fontName: "System",
            textSize: 100,
            bold: false,
            verticalAlignment: "Bottom",
            bottomOffset: 20,
            horizontalMargin: 25,
            letterSpacing: 0,
            textColorHex: "#FFFFFF",
            textOpacity: 100,
            outlineEnabled: true,
            outlineColorHex: "#000000",
            outlineWidth: 2,
            backgroundEnabled: false,
            backgroundColorHex: "#000000",
            backgroundOpacity: 0
        )
    )

    static let outlineText = SubtitleStylePreset(
        id: "appletv.outlineText",
        name: L10n.string("subtitle_style_outline_text", fallback: "Outline Text"),
        isBuiltIn: true,
        style: SubtitleStyle(
            fontName: "System",
            textSize: 105,
            bold: true,
            verticalAlignment: "Bottom",
            bottomOffset: 20,
            horizontalMargin: 25,
            letterSpacing: 0,
            textColorHex: "#F2C94C",
            textOpacity: 100,
            outlineEnabled: true,
            outlineColorHex: "#000000",
            outlineWidth: 4,
            backgroundEnabled: false,
            backgroundColorHex: "#000000",
            backgroundOpacity: 0
        )
    )

    static let yellowOnBlack = SubtitleStylePreset(
        id: "appletv.yellowOnBlack",
        name: L10n.string("subtitle_style_yellow_on_black", fallback: "Yellow on Black"),
        isBuiltIn: true,
        style: SubtitleStyle(
            fontName: "System",
            textSize: 100,
            bold: true,
            verticalAlignment: "Bottom",
            bottomOffset: 20,
            horizontalMargin: 25,
            letterSpacing: 0,
            textColorHex: "#F2C94C",
            textOpacity: 100,
            outlineEnabled: false,
            outlineColorHex: "#000000",
            outlineWidth: 2,
            backgroundEnabled: true,
            backgroundColorHex: "#000000",
            backgroundOpacity: 75
        )
    )

    static let solidBlack = SubtitleStylePreset(
        id: "appletv.solidBlack",
        name: L10n.string("subtitle_style_solid_black", fallback: "Solid Black"),
        isBuiltIn: true,
        style: SubtitleStyle(
            fontName: "System",
            textSize: 100,
            bold: false,
            verticalAlignment: "Bottom",
            bottomOffset: 20,
            horizontalMargin: 25,
            letterSpacing: 0,
            textColorHex: "#FFFFFF",
            textOpacity: 100,
            outlineEnabled: false,
            outlineColorHex: "#000000",
            outlineWidth: 2,
            backgroundEnabled: true,
            backgroundColorHex: "#000000",
            backgroundOpacity: 100
        )
    )

    static let appleTVPresets: [SubtitleStylePreset] = [
        .transparentBackground,
        .largeText,
        .classic,
        .outlineText,
        .yellowOnBlack,
        .solidBlack
    ]
}

final class SubtitleStylePresetStore: @unchecked Sendable {
    static let shared = SubtitleStylePresetStore()

    static let presetsChangedNotification = Notification.Name("SubtitleStylePresetStore.presetsChangedNotification")
    private static let defaultsSeededKey = "nuvio.subtitle_presets.defaults_seeded.v1"

    func savedPresetID(defaults: UserDefaults = ProfileSettings.current) -> String? {
        defaults.string(forKey: SubtitleStyleKey.selectedPresetID)
    }

    func savePresets(_ presets: [SubtitleStylePreset], defaults: UserDefaults = ProfileSettings.current) {
        if let encoded = try? JSONEncoder().encode(presets) {
            defaults.set(encoded, forKey: SubtitleStyleKey.customPresets)
        }
        NotificationCenter.default.post(name: Self.presetsChangedNotification, object: nil)
    }

    func allPresets(defaults: UserDefaults = ProfileSettings.current) -> [SubtitleStylePreset] {
        if !defaults.bool(forKey: Self.defaultsSeededKey) {
            var seeded = SubtitleStylePreset.appleTVPresets
            if let data = defaults.data(forKey: SubtitleStyleKey.customPresets),
               let existing = try? JSONDecoder().decode([SubtitleStylePreset].self, from: data) {
                for item in existing where !seeded.contains(where: { $0.id == item.id }) {
                    seeded.append(item)
                }
            }
            savePresets(seeded, defaults: defaults)
            defaults.set(true, forKey: Self.defaultsSeededKey)
            return seeded
        }

        guard let data = defaults.data(forKey: SubtitleStyleKey.customPresets),
              let presets = try? JSONDecoder().decode([SubtitleStylePreset].self, from: data) else {
            return SubtitleStylePreset.appleTVPresets
        }
        return presets
    }

    func customPresets(defaults: UserDefaults = ProfileSettings.current) -> [SubtitleStylePreset] {
        allPresets(defaults: defaults)
    }

    func activePreset(for style: SubtitleStyle, defaults: UserDefaults = ProfileSettings.current) -> SubtitleStylePreset? {
        let presets = allPresets(defaults: defaults)
        if let exact = presets.first(where: { $0.style.matches(style) }) {
            return exact
        }
        if let savedID = savedPresetID(defaults: defaults),
           let saved = presets.first(where: { $0.id == savedID }) {
            return saved
        }
        return nil
    }

    func activePresetTitle(for style: SubtitleStyle, defaults: UserDefaults = ProfileSettings.current) -> String {
        let presets = allPresets(defaults: defaults)
        if let exact = presets.first(where: { $0.style.matches(style) }) {
            return exact.name
        }
        if let savedID = savedPresetID(defaults: defaults),
           let saved = presets.first(where: { $0.id == savedID }) {
            return saved.name
        }
        return L10n.string("subtitle_style_custom", fallback: "Custom")
    }

    func applyPreset(_ preset: SubtitleStylePreset, defaults: UserDefaults = ProfileSettings.current) {
        defaults.set(preset.id, forKey: SubtitleStyleKey.selectedPresetID)
        preset.style.applyToDefaults(defaults)
    }

    func suggestedCustomPresetName(defaults: UserDefaults = ProfileSettings.current) -> String {
        let existing = allPresets(defaults: defaults)
        let nextIndex = existing.count + 1
        return "\(L10n.string("subtitle_style_custom", fallback: "Custom Style")) \(nextIndex)"
    }

    @discardableResult
    func saveCurrentAsPreset(name: String? = nil, defaults: UserDefaults = ProfileSettings.current) -> SubtitleStylePreset {
        var existing = allPresets(defaults: defaults)
        let resolvedName: String
        if let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            resolvedName = name
        } else {
            resolvedName = suggestedCustomPresetName(defaults: defaults)
        }
        let newPreset = SubtitleStylePreset(
            id: "custom-\(UUID().uuidString)",
            name: resolvedName,
            isBuiltIn: false,
            style: SubtitleStyle.current
        )
        existing.append(newPreset)
        savePresets(existing, defaults: defaults)
        defaults.set(newPreset.id, forKey: SubtitleStyleKey.selectedPresetID)
        return newPreset
    }

    func updateCustomPresetStyle(
        id: String,
        style: SubtitleStyle,
        newName: String? = nil,
        defaults: UserDefaults = ProfileSettings.current
    ) {
        var existing = allPresets(defaults: defaults)
        guard let index = existing.firstIndex(where: { $0.id == id }) else { return }
        existing[index].style = style
        if let newName = newName?.trimmingCharacters(in: .whitespacesAndNewlines), !newName.isEmpty {
            existing[index].name = newName
        }
        savePresets(existing, defaults: defaults)
        defaults.set(id, forKey: SubtitleStyleKey.selectedPresetID)
        style.applyToDefaults(defaults)
    }

    func renameCustomPreset(id: String, newName: String, defaults: UserDefaults = ProfileSettings.current) {
        var existing = allPresets(defaults: defaults)
        guard let index = existing.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        existing[index].name = trimmed
        savePresets(existing, defaults: defaults)
    }

    func deleteCustomPreset(id: String, defaults: UserDefaults = ProfileSettings.current) {
        var existing = allPresets(defaults: defaults)
        existing.removeAll { $0.id == id }
        savePresets(existing, defaults: defaults)
        if savedPresetID(defaults: defaults) == id {
            if let first = existing.first {
                applyPreset(first, defaults: defaults)
            } else {
                defaults.removeObject(forKey: SubtitleStyleKey.selectedPresetID)
            }
        }
    }

    func movePreset(at index: Int, up: Bool, defaults: UserDefaults = ProfileSettings.current) {
        var existing = allPresets(defaults: defaults)
        let targetIndex = up ? index - 1 : index + 1
        guard existing.indices.contains(index), existing.indices.contains(targetIndex) else { return }
        existing.swapAt(index, targetIndex)
        savePresets(existing, defaults: defaults)
    }

    func resetToDefaults(defaults: UserDefaults = ProfileSettings.current) {
        defaults.removeObject(forKey: Self.defaultsSeededKey)
        defaults.removeObject(forKey: SubtitleStyleKey.customPresets)
        let seeded = allPresets(defaults: defaults)
        if let first = seeded.first {
            applyPreset(first, defaults: defaults)
        }
    }
}
