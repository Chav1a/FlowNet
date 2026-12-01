import SwiftUI

/// Settings → Layout → Stream List: every size of the stream list on the left, and on the
/// right the list itself with sample streams, as it will look.
struct StreamListStyleEditor: View {
    let accentColor: Color

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue

    @AppStorage(SettingsKey.streamListTextScale) private var textScale = 100
    @AppStorage(SettingsKey.streamListDetailSize) private var detailSize = StreamListStyle.Step.standard.rawValue
    @AppStorage(SettingsKey.streamListBadgeSize) private var badgeSize = StreamListStyle.Step.standard.rawValue
    @AppStorage(SettingsKey.streamListLogoSize) private var logoSize = StreamListStyle.Step.standard.rawValue
    @AppStorage(SettingsKey.showAddonLogo) private var showAddonLogo = false
    @AppStorage(SettingsKey.streamNuvioBadges) private var nuvioBadges = false
    @AppStorage(SettingsKey.streamBadgePlacement) private var streamBadgePlacement = StreamBadgePlacement.bottom.rawValue
    @AppStorage(SettingsKey.streamListCardSize) private var cardSize = StreamListStyle.CardSize.standard.rawValue
    @AppStorage(SettingsKey.streamListSpacing) private var spacing = StreamListStyle.Spacing.standard.rawValue
    @AppStorage(SettingsKey.streamListWidth) private var width = StreamListStyle.Width.standard.rawValue
    @AppStorage(SettingsKey.streamListHeight) private var height = StreamListStyle.Height.standard.rawValue
    @AppStorage(SettingsKey.streamListEpisodeHeader) private var episodeHeader = true
    @AppStorage(SettingsKey.streamListNameLines) private var nameLines = 2
    @AppStorage(SettingsKey.streamListDescriptionLines) private var descriptionLines = 6
    @AppStorage(SettingsKey.streamListExpandFocused) private var expandFocused = false
    @AppStorage(SettingsKey.streamListHideFileSize) private var hideFileSize = false
    @AppStorage(SettingsKey.streamListHideAddonName) private var hideAddonName = false
    @AppStorage(SettingsKey.streamListHideDescription) private var hideDescription = false
    @AppStorage(SettingsKey.streamListSymbolIcons) private var symbolIcons = false

    @State private var streamBadgeURL = ""
    @State private var streamBadgeImportError: String?
    @State private var isImportingStreamBadges = false
    @State private var streamBadgeSettingsRevision = 0

    private var style: StreamListStyle {
        StreamListStyle(
            textScale: textScale, cardSize: cardSize, width: width,
            nameLines: nameLines, descriptionLines: descriptionLines,
            episodeHeader: episodeHeader, expandFocused: expandFocused,
            hideFileSize: hideFileSize,
            hideAddonName: hideAddonName,
            hideDescription: hideDescription,
            symbolIcons: symbolIcons,
            detailSize: detailSize, badgeSize: badgeSize, logoSize: logoSize,
            spacing: spacing, height: height)
    }

    var body: some View {
        GeometryReader { proxy in
            let previewWidth = max(proxy.size.width - 64 - 640 - 48 - 64, 400)
            ZStack(alignment: .topLeading) {
                Color.nuvioBackground(amoled: amoled, body: bodyColor)
                    .ignoresSafeArea()

                HStack(alignment: .top, spacing: 48) {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 7) {
                                Text(L10n.string("tvos_settings_stream_list", fallback: "Stream List"))
                                    .font(.system(size: 36, weight: .bold))
                                    .foregroundColor(.white)
                                Text(L10n.string("tvos_settings_stream_list_editor_subtitle", fallback: "Every change shows in the preview at once"))
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundColor(.white.opacity(0.62))
                            }
                            .padding(.bottom, 10)

                            rows
                        }
                        .padding(.vertical, 38)
                    }
                    .frame(width: 640)
                    .focusSection()

                    VStack(alignment: .leading, spacing: 14) {
                        Text(L10n.string("tvos_settings_stream_list_preview", fallback: "Live preview · sample streams"))
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white.opacity(0.55))
                        StreamListPreview(style: style, showAddonLogo: showAddonLogo, width: previewWidth)
                            .id("\(streamBadgeSettingsRevision)_\(showAddonLogo)_\(hideAddonName)_\(hideDescription)_\(hideFileSize)_\(nuvioBadges)_\(symbolIcons)")
                    }
                    .padding(.top, 110)
                }
                .padding(.horizontal, 64)
            }
        }
        .onExitCommand { dismiss() }
        .onReceive(NotificationCenter.default.publisher(for: StreamBadgeSettingsStore.changedNotification).receive(on: RunLoop.main)) { _ in
            streamBadgeSettingsRevision &+= 1
        }
    }

    @ViewBuilder
    private var rows: some View {
        let _ = streamBadgeSettingsRevision
        let importedRules = StreamBadgeSettingsStore.snapshot.rules
        let placementBinding = Binding<String>(
            get: { streamBadgePlacement == StreamBadgePlacement.top.rawValue ? "Top" : "Bottom" },
            set: { value in
                let placement: StreamBadgePlacement = value == "Top" ? .top : .bottom
                streamBadgePlacement = placement.rawValue
                StreamBadgeSettingsStore.setPlacement(placement)
            }
        )

        SettingsOptionRow(
            title: L10n.string("tvos_settings_stream_list_text_size", fallback: "Text Size"),
            subtitle: L10n.string("tvos_settings_stream_list_text_size_subtitle", fallback: "Everything in the list, 50 % to 150 %"),
            selection: Binding(
                get: { StreamListStyle.textScaleLabel(textScale) },
                set: { textScale = StreamListStyle.textScale(fromLabel: $0) }),
            options: StreamListStyle.textScales.map(StreamListStyle.textScaleLabel),
            accentColor: accentColor,
            optionLabel: { $0 }
        )

        stepRow(
            title: L10n.string("tvos_settings_stream_list_detail_size", fallback: "Details Size"),
            subtitle: L10n.string("tvos_settings_stream_list_detail_size_subtitle", fallback: "The file name and details against the name"),
            value: $detailSize)

        stepRow(
            title: L10n.string("tvos_settings_stream_list_badge_size", fallback: "Badge Size"),
            subtitle: L10n.string("tvos_settings_stream_list_badge_size_subtitle", fallback: "Imported badges and the file size"),
            value: $badgeSize)

        SettingsOptionRow(
            title: L10n.string("tvos_settings_stream_list_card_size", fallback: "Card Size"),
            subtitle: L10n.string("tvos_settings_stream_list_card_size_subtitle", fallback: "Compact fits more streams on screen"),
            selection: labelBinding($cardSize, StreamListStyle.CardSize.allCases, \.label),
            options: StreamListStyle.CardSize.allCases.map(\.label),
            accentColor: accentColor
        )

        SettingsOptionRow(
            title: L10n.string("tvos_settings_stream_list_spacing", fallback: "Spacing"),
            subtitle: L10n.string("tvos_settings_stream_list_spacing_subtitle", fallback: "Space between the lines of a card"),
            selection: labelBinding($spacing, StreamListStyle.Spacing.allCases, \.label),
            options: StreamListStyle.Spacing.allCases.map(\.label),
            accentColor: accentColor
        )

        SettingsOptionRow(
            title: L10n.string("tvos_settings_stream_list_width", fallback: "List Width"),
            subtitle: L10n.string("tvos_settings_stream_list_width_subtitle", fallback: "Wide narrows the summary, Full leaves it out"),
            selection: labelBinding($width, StreamListStyle.Width.allCases, \.label),
            options: StreamListStyle.Width.allCases.map(\.label),
            accentColor: accentColor
        )

        SettingsOptionRow(
            title: L10n.string("tvos_settings_stream_list_height", fallback: "List Height"),
            subtitle: L10n.string("tvos_settings_stream_list_height_subtitle", fallback: "Tall and Full use more of the screen"),
            selection: labelBinding($height, StreamListStyle.Height.allCases, \.label),
            options: StreamListStyle.Height.allCases.map(\.label),
            accentColor: accentColor
        )

        SettingsToggleRow(
            title: L10n.string("tvos_settings_stream_list_episode_header", fallback: "Episode Info Above the List"),
            subtitle: L10n.string("tvos_settings_stream_list_episode_header_subtitle", fallback: "With Full width: the logo and the episode between the add-ons and the first stream"),
            isOn: $episodeHeader,
            accentColor: accentColor,
            enabled: width == StreamListStyle.Width.full.rawValue
        )

        SettingsOptionRow(
            title: L10n.string("tvos_settings_stream_list_name_lines", fallback: "Name Lines"),
            subtitle: L10n.string("tvos_settings_stream_list_name_lines_subtitle", fallback: "Lines of the stream name before it is cut"),
            selection: Binding(
                get: { StreamListStyle.linesLabel(nameLines) },
                set: { nameLines = StreamListStyle.lines(fromLabel: $0) }),
            options: StreamListStyle.nameLineChoices.map(StreamListStyle.linesLabel),
            accentColor: accentColor
        )

        SettingsOptionRow(
            title: L10n.string("tvos_settings_stream_list_description_lines", fallback: "Description Lines"),
            subtitle: L10n.string("tvos_settings_stream_list_description_lines_subtitle", fallback: "The file name and details under it"),
            selection: Binding(
                get: { StreamListStyle.linesLabel(descriptionLines) },
                set: { descriptionLines = StreamListStyle.lines(fromLabel: $0) }),
            options: StreamListStyle.descriptionLineChoices.map(StreamListStyle.linesLabel),
            accentColor: accentColor
        )

        SettingsToggleRow(
            title: L10n.string("tvos_settings_stream_list_hide_file_size", fallback: "Hide File Size"),
            subtitle: L10n.string("tvos_settings_stream_list_hide_file_size_subtitle", fallback: "Remove file sizes from stream names and descriptions"),
            isOn: $hideFileSize,
            accentColor: accentColor
        )

        SettingsToggleRow(
            title: L10n.string("tvos_settings_stream_list_hide_addon_name", fallback: "Hide Add-on Name"),
            subtitle: L10n.string("tvos_settings_stream_list_hide_addon_name_subtitle", fallback: "Remove add-on names from stream titles and cards"),
            isOn: $hideAddonName,
            accentColor: accentColor
        )

        SettingsToggleRow(
            title: L10n.string("tvos_settings_stream_list_hide_description", fallback: "Hide Description"),
            subtitle: L10n.string("tvos_settings_stream_list_hide_description_subtitle", fallback: "Hide the file name and description details"),
            isOn: $hideDescription,
            accentColor: accentColor
        )

        SettingsToggleRow(
            title: L10n.string("tvos_settings_stream_list_symbol_icons", fallback: "Symbols Instead of Emoji"),
            subtitle: L10n.string("tvos_settings_stream_list_symbol_icons_subtitle", fallback: "Show system symbols in place of the emoji add-ons put in stream details"),
            isOn: $symbolIcons,
            accentColor: accentColor
        )

        SettingsToggleRow(
            title: L10n.string("tvos_settings_stream_list_expand_focused", fallback: "Expand Focused Card (Experimental)"),
            subtitle: L10n.string("tvos_settings_stream_list_expand_focused_subtitle", fallback: "The selected stream shows its whole name and description"),
            isOn: $expandFocused,
            accentColor: accentColor
        )

        SettingsOptionRow(
            title: L10n.string("tvos_settings_badge_placement", fallback: "Badge Placement"),
            subtitle: L10n.string("tvos_settings_badge_placement_subtitle", fallback: "Place imported badges and file sizes above or below the stream details"),
            selection: placementBinding,
            options: ["Top", "Bottom"],
            accentColor: accentColor
        )

        SettingsToggleRow(
            title: L10n.string("tvos_settings_nuvio_badges", fallback: "Nuvio Badges"),
            subtitle: L10n.string("tvos_settings_nuvio_badges_subtitle", fallback: "Draw quality badges with the official Dolby, DTS, HDR10+ and Blu-ray marks and streaming service logos instead of the badge pack's images"),
            isOn: Binding(
                get: { nuvioBadges },
                set: { newValue in
                    nuvioBadges = newValue
                    StreamBadgeSettingsStore.setUseNuvioBadges(newValue)
                }
            ),
            accentColor: accentColor
        )

        SettingsToggleRow(
            title: L10n.string("tvos_settings_addon_logo", fallback: "Add-on Logo"),
            subtitle: L10n.string("tvos_settings_addon_logo_subtitle", fallback: "Show the source add-on logo beside each stream"),
            isOn: Binding(
                get: { showAddonLogo },
                set: { newValue in
                    showAddonLogo = newValue
                    StreamBadgeSettingsStore.setShowAddonLogo(newValue)
                }
            ),
            accentColor: accentColor
        )

        SettingsNativeTextFieldRow(
            title: L10n.string("tvos_settings_badge_pack_url", fallback: "Badge Pack URL"),
            subtitle: streamBadgeImportError ?? L10n.string("tvos_settings_badge_pack_url_subtitle", fallback: "Paste an Android TV-compatible JSON URL; it imports when you press Done (up to 3)"),
            placeholder: "https://…",
            text: $streamBadgeURL,
            fieldWidth: 220,
            subtitleLineLimit: 3,
            onCommit: importStreamBadgePack
        )
        .opacity(isImportingStreamBadges ? 0.55 : 1)
        .disabled(isImportingStreamBadges)

        if importedRules.imports.isEmpty {
            SettingsInfoRow(
                title: L10n.string("tvos_settings_imported_packs", fallback: "Imported Packs"),
                value: L10n.string("action_none", fallback: "None")
            )
        } else {
            ForEach(importedRules.imports) { imported in
                StreamBadgePackSettingsRow(
                    badgePack: imported,
                    accentColor: accentColor,
                    onEnabledChange: { isEnabled in
                        StreamBadgeSettingsStore.setSourceEnabled(
                            imported.sourceUrl,
                            isEnabled: isEnabled
                        )
                    },
                    onDelete: {
                        StreamBadgeSettingsStore.removeSource(imported.sourceUrl)
                    }
                )
            }
        }

        SettingsActionRow(
            title: L10n.string("tvos_settings_stream_list_reset", fallback: "Reset to Defaults"),
            subtitle: L10n.string("tvos_settings_stream_list_reset_subtitle", fallback: "The list as it was, add-on logo off"),
            value: L10n.string("tvos_settings_reset", fallback: "Reset"),
            accentColor: accentColor,
            action: reset
        )
    }

    private func stepRow(title: String, subtitle: String, value: Binding<String>) -> some View {
        SettingsOptionRow(
            title: title,
            subtitle: subtitle,
            selection: labelBinding(value, StreamListStyle.Step.allCases, \.label),
            options: StreamListStyle.Step.allCases.map(\.label),
            accentColor: accentColor
        )
    }

    /// The stored raw value shown as its label.
    private func labelBinding<Option: RawRepresentable>(
        _ stored: Binding<String>,
        _ options: [Option],
        _ label: KeyPath<Option, String>
    ) -> Binding<String> where Option.RawValue == String {
        Binding(
            get: { (options.first { $0.rawValue == stored.wrappedValue } ?? options.first { $0.rawValue == "default" } ?? options[0])[keyPath: label] },
            set: { newLabel in
                if let option = options.first(where: { $0[keyPath: label] == newLabel }) {
                    stored.wrappedValue = option.rawValue
                }
            })
    }

    private func reset() {
        textScale = 100
        detailSize = StreamListStyle.Step.standard.rawValue
        badgeSize = StreamListStyle.Step.standard.rawValue
        logoSize = StreamListStyle.Step.standard.rawValue
        showAddonLogo = false
        StreamBadgeSettingsStore.setShowAddonLogo(false)
        nuvioBadges = false
        StreamBadgeSettingsStore.setUseNuvioBadges(false)
        streamBadgePlacement = StreamBadgePlacement.bottom.rawValue
        StreamBadgeSettingsStore.setPlacement(.bottom)
        cardSize = StreamListStyle.CardSize.standard.rawValue
        spacing = StreamListStyle.Spacing.standard.rawValue
        width = StreamListStyle.Width.standard.rawValue
        height = StreamListStyle.Height.standard.rawValue
        episodeHeader = true
        nameLines = 2
        descriptionLines = 6
        expandFocused = false
        hideFileSize = false
        hideAddonName = false
        hideDescription = false
        symbolIcons = false
    }

    private func importStreamBadgePack() {
        importStreamBadgePack(from: streamBadgeURL, clearDraft: true)
    }

    private func importStreamBadgePack(from rawURL: String, clearDraft: Bool) {
        let url = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isImportingStreamBadges, !url.isEmpty else { return }
        isImportingStreamBadges = true
        streamBadgeImportError = nil
        Task { @MainActor in
            do {
                _ = try await StreamBadgeSettingsStore.importRules(from: url)
                if clearDraft {
                    streamBadgeURL = ""
                }
            } catch {
                streamBadgeImportError = error.localizedDescription
            }
            isImportingStreamBadges = false
        }
    }
}

/// Mirrors installed add-ons: selecting a pack enables or disables it, while
/// the adjacent trash button removes the downloaded rules altogether.
private struct StreamBadgePackSettingsRow: View {
    let badgePack: StreamBadgeImport
    let accentColor: Color
    let onEnabledChange: (Bool) -> Void
    let onDelete: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 14) {
            Button(action: { onEnabledChange(!badgePack.isActive) }) {
                SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                    Image(systemName: "tag.fill")
                        .font(.system(size: 25, weight: .semibold))
                        .foregroundColor(badgePack.isActive ? accentColor : .white.opacity(0.38))
                        .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(packName)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(badgePack.isActive ? .white : .white.opacity(0.46))
                            .lineLimit(1)

                        Text("\(badgePack.enabledFilterCount) badge rules · \(badgePack.sourceUrl)")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white.opacity(badgePack.isActive ? 0.56 : 0.36))
                            .lineLimit(2)
                    }

                    Spacer(minLength: 20)

                    Text(badgePack.isActive ? "Active" : "Disabled")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(badgePack.isActive ? .white.opacity(0.7) : .white.opacity(0.42))
                        .lineLimit(1)
                }
            }
            .buttonStyle(PosterCardButtonStyle())
            .focused($isFocused)
            .focusEffectDisabledIfAvailable()
            .entryLockable()

            AddonReorderButton(systemImage: "trash", disabled: false, action: onDelete)
        }
    }

    private var packName: String {
        if badgePack.sourceUrl.caseInsensitiveCompare(StreamBadgeSettingsStore.goldBadgePackURL) == .orderedSame {
            return "Gold Badge Pack"
        }
        let filename = URL(string: badgePack.sourceUrl)?
            .deletingPathExtension()
            .lastPathComponent
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .capitalized ?? ""
        return filename.isEmpty ? "Badge Pack" : filename
    }
}
