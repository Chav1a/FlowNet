import SwiftUI

/// Thin wrapper used by the Settings sidebar tab.
struct SubtitleStyleSettingsView: View {
    let accentColor: Color
    var body: some View { SubtitleStyleEditor(accentColor: accentColor) }
}

/// A single row in the subtitle presets reorder panel matching the Add-ons manager design.
private struct SubtitlePresetSettingsRow: View {
    let preset: SubtitleStylePreset
    let isActive: Bool
    let accentColor: Color
    var canMoveUp: Bool = false
    var canMoveDown: Bool = false
    var canDelete: Bool = true
    var onSelect: (() -> Void)? = nil
    var onRename: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var onMove: ((Bool) -> Void)? = nil

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 14) {
            rowButton

            if let onRename {
                AddonReorderButton(systemImage: "pencil", disabled: false, action: onRename)
            }

            if let onDelete {
                AddonReorderButton(systemImage: "trash", disabled: !canDelete, action: onDelete)
            }

            if let onMove {
                AddonReorderButton(systemImage: "chevron.up", disabled: !canMoveUp) {
                    onMove(true)
                }
                AddonReorderButton(systemImage: "chevron.down", disabled: !canMoveDown) {
                    onMove(false)
                }
            }
        }
    }

    private var rowButton: some View {
        Button(action: { onSelect?() }) {
            SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                Image(systemName: "captions.bubble.fill")
                    .font(.system(size: 24))
                    .foregroundColor(isActive ? accentColor : .white.opacity(0.4))
                    .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(preset.name)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(isActive ? .white : .white.opacity(0.88))
                            .lineLimit(1)
                        if isActive {
                            Text(L10n.string("settings_fusion_badge_url_active", fallback: "Active"))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(accentColor)
                        }
                    }

                    Text(subtitleText)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white.opacity(isActive ? 0.6 : 0.38))
                        .lineLimit(1)
                }

                Spacer(minLength: 20)

                Text(isActive ? L10n.string("settings_fusion_badge_url_active", fallback: "Active") : L10n.string("common_load", fallback: "Load"))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(isActive ? accentColor : .white.opacity(0.42))
                    .lineLimit(1)
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .entryLockable()
    }

    private var subtitleText: String {
        var parts: [String] = []
        parts.append(preset.style.fontName)
        parts.append("\(Int(preset.style.textSize))%")
        if preset.style.backgroundEnabled {
            parts.append(L10n.string("subtitle_bg_card", fallback: "Background"))
        } else if preset.style.outlineEnabled {
            parts.append(L10n.string("subtitle_outline", fallback: "Outline"))
        }
        return parts.joined(separator: " · ")
    }
}

/// The reorder and preset management panel presented inside SettingsFeatureSettingsSheet.
private struct SubtitlePresetsSettingsSection: View {
    let accentColor: Color
    let style: SubtitleStyle
    let onSelectPreset: (SubtitleStylePreset) -> Void
    var onChange: (() -> Void)? = nil

    @State private var renamingPresetID: String?
    @State private var renamingText = ""
    @State private var newPresetNameDraft = ""
    @State private var presets: [SubtitleStylePreset] = SubtitleStylePresetStore.shared.allPresets()

    private var activePreset: SubtitleStylePreset? {
        SubtitleStylePresetStore.shared.activePreset(for: style)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(
                title: L10n.string("subtitle_style_presets", fallback: "Presets"),
                subtitle: L10n.string("subtitle_style_presets_subtitle", fallback: "Create new presets, reorder them, or tap a style to load and edit it.")
            ) {
                SettingsNativeTextFieldRow(
                    title: L10n.string("subtitle_style_preset_name", fallback: "New Preset Name"),
                    subtitle: L10n.string("subtitle_style_preset_name_desc", fallback: "Custom name for creating a new preset"),
                    placeholder: SubtitleStylePresetStore.shared.suggestedCustomPresetName(),
                    text: $newPresetNameDraft
                )
                .settingsEntryAnchor()

                SettingsActionRow(
                    title: L10n.string("subtitle_style_save_preset", fallback: "Save Current Style as New Preset"),
                    subtitle: L10n.string("subtitle_style_save_preset_desc", fallback: "Create a new preset with current appearance settings"),
                    value: L10n.string("common_save", fallback: "Create"),
                    accentColor: accentColor,
                    action: {
                        let name = newPresetNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        let newPreset = SubtitleStylePresetStore.shared.saveCurrentAsPreset(name: name.isEmpty ? nil : name)
                        newPresetNameDraft = ""
                        refreshPresets()
                        onSelectPreset(newPreset)
                        onChange?()
                    }
                )

                ForEach(Array(presets.enumerated()), id: \.element.id) { index, preset in
                    let isActive = activePreset?.id == preset.id

                    VStack(alignment: .leading, spacing: 12) {
                        SubtitlePresetSettingsRow(
                            preset: preset,
                            isActive: isActive,
                            accentColor: accentColor,
                            canMoveUp: index > 0,
                            canMoveDown: index < presets.count - 1,
                            canDelete: presets.count > 1,
                            onSelect: {
                                if isActive {
                                    if renamingPresetID == preset.id {
                                        renamingPresetID = nil
                                        renamingText = ""
                                    } else {
                                        renamingPresetID = preset.id
                                        renamingText = preset.name
                                    }
                                } else {
                                    onSelectPreset(preset)
                                    renamingPresetID = nil
                                    renamingText = ""
                                }
                            },
                            onRename: {
                                if renamingPresetID == preset.id {
                                    renamingPresetID = nil
                                    renamingText = ""
                                } else {
                                    renamingPresetID = preset.id
                                    renamingText = preset.name
                                }
                            },
                            onDelete: {
                                if renamingPresetID == preset.id {
                                    renamingPresetID = nil
                                    renamingText = ""
                                }
                                SubtitleStylePresetStore.shared.deleteCustomPreset(id: preset.id)
                                refreshPresets()
                                if activePreset?.id == preset.id,
                                   let remaining = presets.first {
                                    onSelectPreset(remaining)
                                }
                                onChange?()
                            },
                            onMove: { up in
                                if renamingPresetID == preset.id {
                                    renamingPresetID = nil
                                    renamingText = ""
                                }
                                SubtitleStylePresetStore.shared.movePreset(at: index, up: up)
                                refreshPresets()
                                onChange?()
                            }
                        )

                        if renamingPresetID == preset.id {
                            HStack(spacing: 14) {
                                SettingsTextFieldRow(
                                    title: L10n.string("subtitle_style_rename_preset", fallback: "Rename Style"),
                                    subtitle: L10n.string("subtitle_style_rename_preset_desc", fallback: "Enter a new name for this style"),
                                    placeholder: preset.name,
                                    text: $renamingText,
                                    fieldWidth: 500,
                                    onCommit: { commitRename(for: preset.id) }
                                )
                                AddonReorderButton(systemImage: "checkmark", disabled: false) {
                                    commitRename(for: preset.id)
                                }
                                AddonReorderButton(systemImage: "xmark", disabled: false) {
                                    renamingPresetID = nil
                                    renamingText = ""
                                }
                            }
                            .padding(.leading, 20)
                        }
                    }
                }

                SettingsActionRow(
                    title: L10n.string("subtitle_style_reset_all_presets", fallback: "Reset All Styles to Defaults"),
                    subtitle: L10n.string("subtitle_style_reset_all_presets_desc", fallback: "Restore the 6 built-in Apple TV subtitle styles"),
                    value: L10n.string("common_reset", fallback: "Reset"),
                    accentColor: .red,
                    action: {
                        SubtitleStylePresetStore.shared.resetToDefaults()
                        refreshPresets()
                        if let first = presets.first {
                            onSelectPreset(first)
                        }
                        renamingPresetID = nil
                        renamingText = ""
                        onChange?()
                    }
                )
            }
        }
        .onAppear {
            refreshPresets()
        }
        .onReceive(NotificationCenter.default.publisher(for: SubtitleStylePresetStore.presetsChangedNotification).receive(on: RunLoop.main)) { _ in
            refreshPresets()
        }
    }

    private func refreshPresets() {
        withAnimation(.easeInOut(duration: 0.2)) {
            presets = SubtitleStylePresetStore.shared.allPresets()
        }
    }

    private func commitRename(for presetID: String) {
        let trimmed = renamingText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            SubtitleStylePresetStore.shared.renameCustomPreset(id: presetID, newName: trimmed)
            refreshPresets()
            onChange?()
        }
        renamingPresetID = nil
        renamingText = ""
    }
}

/// The full subtitle-appearance editor: a live preview plus every control.
/// Reused by the Settings tab and by the in-player styling panel. `onChange`
/// fires after any value changes so the player can re-apply the style to mpv
/// live while you watch.
struct SubtitleStyleEditor: View {
    let accentColor: Color
    var onChange: (() -> Void)? = nil

    @ObservedObject private var fontLibrary = SubtitleFontLibrary.shared
    @State private var showingCustomFonts = false
    @State private var showingPresetsSheet = false
    @State private var presetsRevision = 0
    @State private var isApplyingPreset = false
    @AppStorage(SubtitleStyleKey.fontName) private var fontName = SubtitleStyleDefaults.fontName
    @AppStorage(SubtitleStyleKey.textSize) private var textSize = SubtitleStyleDefaults.textSize
    @AppStorage(SubtitleStyleKey.bold) private var bold = SubtitleStyleDefaults.bold
    @AppStorage(SubtitleStyleKey.verticalAlignment) private var verticalAlignment = SubtitleStyleDefaults.verticalAlignment
    @AppStorage(SubtitleStyleKey.bottomOffset) private var bottomOffset = SubtitleStyleDefaults.bottomOffset
    @AppStorage(SubtitleStyleKey.horizontalMargin) private var horizontalMargin = SubtitleStyleDefaults.horizontalMargin
    @AppStorage(SubtitleStyleKey.letterSpacing) private var letterSpacing = SubtitleStyleDefaults.letterSpacing
    @AppStorage(SubtitleStyleKey.textColor) private var textColor = SubtitleStyleDefaults.textColor
    @AppStorage(SubtitleStyleKey.textOpacity) private var textOpacity = SubtitleStyleDefaults.textOpacity
    @AppStorage(SubtitleStyleKey.outlineEnabled) private var outlineEnabled = SubtitleStyleDefaults.outlineEnabled
    @AppStorage(SubtitleStyleKey.outlineColor) private var outlineColor = SubtitleStyleDefaults.outlineColor
    @AppStorage(SubtitleStyleKey.outlineWidth) private var outlineWidth = SubtitleStyleDefaults.outlineWidth
    @AppStorage(SubtitleStyleKey.backgroundEnabled) private var backgroundEnabled = SubtitleStyleDefaults.backgroundEnabled
    @AppStorage(SubtitleStyleKey.backgroundColor) private var backgroundColor = SubtitleStyleDefaults.backgroundColor
    @AppStorage(SubtitleStyleKey.backgroundOpacity) private var backgroundOpacity = SubtitleStyleDefaults.backgroundOpacity

    private var style: SubtitleStyle {
        SubtitleStyle(
            fontName: fontName,
            textSize: min(220, max(5, textSize)),
            bold: bold,
            verticalAlignment: verticalAlignment,
            bottomOffset: bottomOffset,
            horizontalMargin: horizontalMargin,
            letterSpacing: letterSpacing,
            textColorHex: textColor,
            textOpacity: textOpacity,
            outlineEnabled: outlineEnabled,
            outlineColorHex: outlineColor,
            outlineWidth: min(8, max(1, outlineWidth)),
            backgroundEnabled: backgroundEnabled,
            backgroundColorHex: backgroundColor,
            backgroundOpacity: backgroundOpacity
        )
    }

    /// Concatenation of every value; `.onChange` on it fires `onChange` once per edit.
    private var changeToken: String {
        "\(fontName)|\(textSize)|\(bold)|\(verticalAlignment)|\(bottomOffset)|\(horizontalMargin)|\(letterSpacing)|\(textColor)|\(textOpacity)|\(outlineEnabled)|\(outlineColor)|\(outlineWidth)|\(backgroundEnabled)|\(backgroundColor)|\(backgroundOpacity)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SubtitlePreviewCard(style: style)

            ScrollView {
                controls
                    // Generous trailing room so the last rows can scroll clear of
                    // the scroll view's bottom clip edge — without it, focusing the
                    // final stepper leaves its +/- controls sliced off the bottom.
                    .padding(.bottom, 140)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .focusSection()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: changeToken) { _, _ in
            guard !isApplyingPreset else { return }
            let targetID = SubtitleStylePresetStore.shared.savedPresetID()
                ?? SubtitleStylePresetStore.shared.activePreset(for: style)?.id
                ?? SubtitleStylePresetStore.shared.allPresets().first?.id
            if let targetID {
                SubtitleStylePresetStore.shared.updateCustomPresetStyle(id: targetID, style: style)
            }
            onChange?()
        }
        .sheet(isPresented: $showingCustomFonts) {
            CustomSubtitleFontsSheet(accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .onReceive(NotificationCenter.default.publisher(for: SubtitleStylePresetStore.presetsChangedNotification).receive(on: RunLoop.main)) { _ in
            presetsRevision &+= 1
        }
        .fullScreenCover(isPresented: $showingPresetsSheet) {
            SettingsFeatureSettingsSheet(
                title: L10n.string("subtitle_style_presets", fallback: "Presets"),
                subtitle: L10n.string("subtitle_style_presets_sheet_subtitle", fallback: "Reorder, rename, or delete saved subtitle styles")
            ) {
                SubtitlePresetsSettingsSection(
                    accentColor: accentColor,
                    style: style,
                    onSelectPreset: { preset in
                        applyPreset(preset)
                    },
                    onChange: onChange
                )
            }
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }

    private var controls: some View {
        _ = presetsRevision
        let allPresets = SubtitleStylePresetStore.shared.allPresets()

        return VStack(alignment: .leading, spacing: 22) {
            SettingsFeatureSummaryCard(
                featureName: L10n.string("subtitle_style_presets", fallback: "Presets"),
                status: "\(SubtitleStylePresetStore.shared.activePresetTitle(for: style)) · \(settingsCountSummary(allPresets.count, singular: "preset", plural: "presets"))",
                actionSubtitle: L10n.string("subtitle_style_presets_subtitle", fallback: "Create, reorder, rename, or delete preset styles"),
                accentColor: accentColor,
                isEntryAnchor: true
            ) {
                showingPresetsSheet = true
            }

            SettingsGroup(title: L10n.string("tvos_settings_text", fallback: "Text"), subtitle: L10n.string("tvos_settings_size_weight_spacing_color_and_opacity_of_4755001d", fallback: "Size, weight, spacing, color, and opacity of the caption text")) {
                SettingsOptionRow(
                    title: L10n.string("subtitle_font", fallback: "Font"),
                    subtitle: L10n.string("subtitle_font_desc", fallback: "Typeface used for subtitles"),
                    selection: $fontName,
                    options: SubtitleFontOption.allCases.map(\.rawValue) + fontLibrary.familyNames,
                    accentColor: accentColor,
                    optionLabel: { name in
                        // Fonts from Custom Fonts are marked as uploaded.
                        SubtitleFontOption(rawValue: name) == nil && fontLibrary.familyNames.contains(name)
                            ? name + " · " + L10n.string("player_subtitle_font_uploaded", fallback: "Uploaded")
                            : L10n.optionLabel(name)
                    }
                )

                SettingsActionRow(
                    title: L10n.string("subtitle_custom_fonts", fallback: "Custom Fonts"),
                    subtitle: L10n.string(
                        "subtitle_custom_fonts_desc",
                        fallback: "Your own fonts, sent from a phone or computer or downloaded from a link"
                    ),
                    value: fontLibrary.fonts.isEmpty ? "" : "\(fontLibrary.fonts.count)",
                    accentColor: accentColor
                ) {
                    showingCustomFonts = true
                }

                SettingsStepperRow(
                    title: L10n.string("tvos_settings_text_size", fallback: "Text Size"),
                    subtitle: L10n.string("tvos_settings_relative_subtitle_text_size", fallback: "Relative subtitle text size"),
                    value: $textSize,
                    range: 5...220,
                    step: 5,
                    suffix: "%",
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("subtitle_bold", fallback: "Bold"),
                    subtitle: L10n.string("tvos_settings_use_a_heavier_caption_weight", fallback: "Use a heavier caption weight"),
                    isOn: $bold,
                    accentColor: accentColor
                )

                SettingsStepperRow(
                    title: L10n.string("tvos_settings_letter_spacing", fallback: "Letter Spacing"),
                    subtitle: L10n.string("tvos_settings_squeeze_the_text_together_or_open_it_up", fallback: "Squeeze the text together or open it up"),
                    value: $letterSpacing,
                    range: -8...40,
                    step: 2,
                    suffix: "",
                    accentColor: accentColor
                )

                SubtitleColorRow(
                    title: L10n.string("subtitle_style_text_color", fallback: "Text Color"),
                    subtitle: L10n.string("tvos_settings_caption_fill_color", fallback: "Caption fill color"),
                    selection: $textColor,
                    accentColor: accentColor
                )

                SettingsStepperRow(
                    title: L10n.string("subtitle_style_text_opacity", fallback: "Text Opacity"),
                    subtitle: L10n.string("tvos_settings_caption_transparency", fallback: "Caption transparency"),
                    value: $textOpacity,
                    range: 20...100,
                    step: 5,
                    suffix: "%",
                    accentColor: accentColor
                )
            }

            SettingsGroup(title: L10n.string("tvos_settings_position", fallback: "Position"), subtitle: L10n.string("tvos_settings_where_captions_sit_on_screen", fallback: "Where captions sit on screen")) {
                SettingsOptionRow(
                    title: L10n.string("subtitle_position", fallback: "Screen Position"),
                    subtitle: L10n.string("subtitle_position_desc", fallback: "Place captions at the bottom or top of the screen"),
                    selection: $verticalAlignment,
                    options: SubtitleVerticalPosition.allCases.map(\.rawValue),
                    accentColor: accentColor
                )

                SettingsStepperRow(
                    title: L10n.string("tvos_settings_vertical_position", fallback: "Vertical Position"),
                    subtitle: L10n.string("subtitle_vertical_position_adjustment_desc", fallback: "Increase to move captions away from the screen edge; decrease to move them closer"),
                    value: $bottomOffset,
                    range: SubtitleStyleDefaults.bottomOffsetRange,
                    step: 4,
                    suffix: "",
                    accentColor: accentColor
                )

                SettingsStepperRow(
                    title: L10n.string("tvos_settings_horizontal_margin", fallback: "Horizontal Margin"),
                    subtitle: L10n.string("tvos_settings_inset_captions_in_from_the_left_and_right_edges", fallback: "Inset captions in from the left and right edges"),
                    value: $horizontalMargin,
                    range: 0...200,
                    step: 5,
                    suffix: "",
                    accentColor: accentColor
                )
            }

            SettingsGroup(title: L10n.string("subtitle_outline", fallback: "Outline"), subtitle: L10n.string("tvos_settings_border_drawn_around_the_text_for_readability", fallback: "Border drawn around the text for readability")) {
                SettingsToggleRow(
                    title: L10n.string("subtitle_outline", fallback: "Outline"),
                    subtitle: L10n.string("tvos_settings_draw_a_border_around_the_text_for_readability", fallback: "Draw a border around the text for readability"),
                    isOn: $outlineEnabled,
                    accentColor: accentColor
                )

                SubtitleColorRow(
                    title: L10n.string("subtitle_outline_color", fallback: "Outline Color"),
                    subtitle: L10n.string("tvos_settings_border_color_drawn_around_the_text", fallback: "Border color drawn around the text"),
                    selection: $outlineColor,
                    accentColor: accentColor
                )
                .opacity(outlineEnabled ? 1 : 0.46)
                .disabled(!outlineEnabled)

                SettingsStepperRow(
                    title: L10n.string("subtitle_outline_width", fallback: "Outline Thickness"),
                    subtitle: L10n.string("subtitle_outline_width_desc", fallback: "Width of the text stroke border"),
                    value: $outlineWidth,
                    range: 1...6,
                    step: 1,
                    suffix: "pt",
                    accentColor: accentColor
                )
                .opacity(outlineEnabled ? 1 : 0.46)
                .disabled(!outlineEnabled)
            }

            SettingsGroup(
                title: L10n.string("subtitle_background", fallback: "Background"),
                subtitle: L10n.string(
                    "tvos_settings_subtitle_background_subtitle",
                    fallback: "A backdrop behind captions for improved readability"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("subtitle_background", fallback: "Background"),
                    subtitle: L10n.string(
                        "tvos_settings_subtitle_background_toggle",
                        fallback: "Draw a padded box behind subtitle text"
                    ),
                    isOn: $backgroundEnabled,
                    accentColor: accentColor
                )

                SubtitleColorRow(
                    title: L10n.string("subtitle_background_color", fallback: "Background Color"),
                    subtitle: L10n.string(
                        "tvos_settings_subtitle_background_color_subtitle",
                        fallback: "Color of the subtitle backdrop"
                    ),
                    selection: $backgroundColor,
                    accentColor: accentColor
                )
                .opacity(backgroundEnabled ? 1 : 0.46)
                .disabled(!backgroundEnabled)

                SettingsStepperRow(
                    title: L10n.string("subtitle_background_opacity", fallback: "Background Opacity"),
                    subtitle: L10n.string(
                        "tvos_settings_subtitle_background_opacity_subtitle",
                        fallback: "Transparency of the subtitle backdrop"
                    ),
                    value: $backgroundOpacity,
                    range: 10...100,
                    step: 5,
                    suffix: "%",
                    accentColor: accentColor
                )
                .opacity(backgroundEnabled ? 1 : 0.46)
                .disabled(!backgroundEnabled)
            }

            SettingsGroup(title: L10n.string("subtitle_style_reset", fallback: "Reset"), subtitle: L10n.string("tvos_settings_restore_the_default_subtitle_appearance", fallback: "Restore the default subtitle appearance")) {
                SettingsActionRow(
                    title: L10n.string("subtitle_reset_defaults", fallback: "Reset Defaults"),
                    subtitle: L10n.string("tvos_settings_clears_every_value_on_this_screen", fallback: "Clears every value on this screen"),
                    value: L10n.string("subtitle_style_reset", fallback: "Reset"),
                    accentColor: accentColor,
                    action: resetDefaults
                )
            }
        }
    }

    private func applyPreset(_ preset: SubtitleStylePreset) {
        isApplyingPreset = true
        fontName = preset.style.fontName
        textSize = preset.style.textSize
        bold = preset.style.bold
        verticalAlignment = preset.style.verticalAlignment
        bottomOffset = preset.style.bottomOffset
        horizontalMargin = preset.style.horizontalMargin
        letterSpacing = preset.style.letterSpacing
        textColor = preset.style.textColorHex
        textOpacity = preset.style.textOpacity
        outlineEnabled = preset.style.outlineEnabled
        outlineColor = preset.style.outlineColorHex
        outlineWidth = preset.style.outlineWidth
        backgroundEnabled = preset.style.backgroundEnabled
        backgroundColor = preset.style.backgroundColorHex
        backgroundOpacity = preset.style.backgroundOpacity
        SubtitleStylePresetStore.shared.applyPreset(preset)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            isApplyingPreset = false
        }
        onChange?()
    }

    private func resetDefaults() {
        fontName = SubtitleStyleDefaults.fontName
        textSize = SubtitleStyleDefaults.textSize
        bold = SubtitleStyleDefaults.bold
        verticalAlignment = SubtitleStyleDefaults.verticalAlignment
        bottomOffset = SubtitleStyleDefaults.bottomOffset
        horizontalMargin = SubtitleStyleDefaults.horizontalMargin
        letterSpacing = SubtitleStyleDefaults.letterSpacing
        textColor = SubtitleStyleDefaults.textColor
        textOpacity = SubtitleStyleDefaults.textOpacity
        outlineEnabled = SubtitleStyleDefaults.outlineEnabled
        outlineColor = SubtitleStyleDefaults.outlineColor
        outlineWidth = SubtitleStyleDefaults.outlineWidth
        backgroundEnabled = SubtitleStyleDefaults.backgroundEnabled
        backgroundColor = SubtitleStyleDefaults.backgroundColor
        backgroundOpacity = SubtitleStyleDefaults.backgroundOpacity
    }
}

/// Faux video frame that renders sample captions with the live style so the
/// user sees the result before pressing play.
private struct SubtitlePreviewCard: View {
    let style: SubtitleStyle

    private let sampleText = "The quick brown fox jumps over the lazy dog"

    private var fontSize: CGFloat {
        min(max(CGFloat(style.textSize) / 100.0 * 40.0, 2), 92)
    }

    private var isTopAligned: Bool {
        style.verticalAlignment.caseInsensitiveCompare("Top") == .orderedSame
    }

    private var previewVerticalPadding: CGFloat {
        22 + CGFloat(style.subMarginY - 22) * 0.7
    }

    private var previewHorizontalPadding: CGFloat {
        16 + CGFloat(min(max(style.horizontalMargin, 0), 200)) / 200.0 * 130.0
    }

    private var previewTracking: CGFloat {
        CGFloat(style.subSpacing) * 0.6
    }

    private var outlineWidth: CGFloat {
        guard style.outlineEnabled else { return 0 }
        let configured = max(1, CGFloat(style.outlineWidth) * 0.8)
        return min(configured, max(0.5, fontSize * 0.3))
    }

    private var outlineOffsets: [CGPoint] {
        let w = outlineWidth
        return [
            CGPoint(x: -w, y: 0), CGPoint(x: w, y: 0),
            CGPoint(x: 0, y: -w), CGPoint(x: 0, y: w),
            CGPoint(x: -w, y: -w), CGPoint(x: w, y: -w),
            CGPoint(x: -w, y: w), CGPoint(x: w, y: w)
        ]
    }

    var body: some View {
        // Decorative backdrop only. The 320pt Circle's intrinsic size was warping
        // where `ZStack(.bottom)` placed the caption, dropping it below the card's
        // clipped 220pt bottom. Keeping the caption as a bottom/top *overlay* pins it to
        // the real 220pt frame instead, so its vertical padding is honored.
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.14, blue: 0.24),
                    Color(red: 0.05, green: 0.06, blue: 0.11),
                    .black
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            Circle()
                .fill(Color.white.opacity(0.06))
                .frame(width: 320, height: 320)
                .blur(radius: 60)
                .offset(x: -180, y: -70)
        }
        .frame(height: 220)
        .frame(maxWidth: .infinity)
        .overlay(alignment: isTopAligned ? .top : .bottom) {
            styledSubtitle
                .frame(maxWidth: .infinity)
                .padding(.horizontal, previewHorizontalPadding)
                .padding(isTopAligned ? .top : .bottom, previewVerticalPadding)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .overlay(alignment: .topLeading) {
            Text(L10n.string("tvos_settings_preview", fallback: "PREVIEW"))
                .font(.system(size: 14, weight: .black))
                .tracking(2)
                .foregroundColor(.white.opacity(0.5))
                .padding(18)
        }
    }

    @ViewBuilder
    private var styledSubtitle: some View {
        if style.backgroundEnabled {
            styledSubtitleText
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Color(hex: style.backgroundColorHex)
                        .opacity(Double(min(max(style.backgroundOpacity, 0), 100)) / 100),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
        } else {
            styledSubtitleText
        }
    }

    private var styledSubtitleText: some View {
        let font = style.font(size: fontSize, weight: style.bold ? .heavy : .semibold)
        let fill = Color(hex: style.textColorHex).opacity(Double(min(max(style.textOpacity, 0), 100)) / 100.0)
        let outline = Color(hex: style.outlineColorHex)
        return ZStack {
            if style.outlineEnabled && outlineWidth > 0 {
                ForEach(Array(outlineOffsets.enumerated()), id: \.offset) { _, point in
                    Text(sampleText)
                        .font(font)
                        .foregroundColor(outline)
                        .offset(x: point.x, y: point.y)
                }
            }
            Text(sampleText)
                .font(font)
                .foregroundColor(fill)
        }
        .tracking(previewTracking)
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .shadow(color: .black.opacity(0.5), radius: 3, x: 0, y: 1)
        .animation(.easeOut(duration: 0.12), value: fontSize)
    }
}

struct SubtitleColorRow: View {
    let title: String
    let subtitle: String
    @Binding var selection: String
    let accentColor: Color
    var colors: [String] = SubtitlePalette.colors

    var body: some View {
        HStack(spacing: 20) {
            SettingsRowText(title: title, subtitle: subtitle)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 12) {
                ForEach(colors, id: \.self) { hex in
                    SubtitleColorSwatchButton(
                        hex: hex,
                        isSelected: selection.caseInsensitiveCompare(hex) == .orderedSame,
                        accentColor: accentColor
                    ) {
                        selection = hex
                    }
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 74)
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsGlass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), isProminent: false)
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
    }
}

private struct SubtitleColorSwatchButton: View {
    let hex: String
    let isSelected: Bool
    let accentColor: Color
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color(hex: hex))
                .frame(width: 40, height: 40)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                )
                .overlay(
                    Circle()
                        .strokeBorder(ringColor, lineWidth: isFocused ? AppFocusOutline.width : (isSelected ? 4 : 0))
                        .padding(-4)
                )
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .entryLockable()
        .scaleEffect(isFocused ? 1.18 : 1.0)
        .zIndex(isFocused ? 1 : 0)
        .animation(.easeOut(duration: 0.14), value: isFocused)
    }

    private var ringColor: Color {
        if isFocused { return AppFocusOutline.color }
        return isSelected ? accentColor : .clear
    }
}
