import SwiftUI

struct AppearanceSettingsView: View {
    let accentColor: Color
    let languageFocus: FocusState<LanguagePickerKind?>.Binding
    let onAppLanguage: () -> Void

    @AppStorage(SettingsKey.theme) private var theme = SettingsAccent.white.rawValue
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.font) private var appFont = "Inter"
    /// BCP-47 language tag; empty string means System default (matches Android TV).
    @AppStorage(SettingsKey.language) private var languageTag = ""
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.amoledSurfaces) private var amoledSurfaces = false
    @AppStorage(SettingsKey.cardCornerRadius) private var cardCornerRadius = AppCardStyle.defaultCornerRadiusRaw
    @AppStorage(SettingsKey.liquidGlassCards) private var liquidGlassCards = true
    @AppStorage(SettingsKey.showCalendarTab) private var showCalendarTab = true
    @AppStorage(SettingsKey.useTopNavigation) private var useTopNavigation = false
    @AppStorage(SettingsKey.doubleBackToExit) private var doubleBackToExit = false
    // Kept on this Apple TV, outside profiles and sync (`FlowNetBranding`).
    @AppStorage(FlowNetBranding.appIconKey, store: .standard) private var appIcon = NuvioAppIcon.original.rawValue
    @AppStorage(SettingsKey.showWatchPartyTab) private var showWatchPartyTab = true
    @AppStorage(SettingsKey.nativeIPTVEnabled) private var nativeIPTVEnabled = false
    @AppStorage(SettingsKey.customPosterURLPattern) private var customPosterURLPattern = ""
    @AppStorage(SettingsKey.customPosterEnabledScreens) private var customPosterEnabledScreens = "all"
    @State private var showingCustomPosterSettings = false
    @ObservedObject private var localeManager = AppLocaleManager.shared

    private let cardRadiusOptions = CardCornerRadiusOption.allCases.map(\.rawValue)

    private var customPosterStatusSummary: String {
        let trimmedPattern = customPosterURLPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPattern.isEmpty else {
            return "Not configured"
        }
        let enabledScreens = CustomPosterScreen.fromStorageValue(customPosterEnabledScreens)
        let availableScreens = CustomPosterScreen.tvOSScreens
        let activeCount = availableScreens.filter { enabledScreens.contains($0) }.count
        return "\(activeCount) of \(availableScreens.count) screens active"
    }

    private var accentSwatches: [SettingsSwatch] {
        SettingsAccent.allCases.map { SettingsSwatch(id: $0.rawValue, label: $0.rawValue, color: $0.color) }
    }

    private var backgroundSwatches: [SettingsSwatch] {
        SettingsBackground.allCases.map { SettingsSwatch(id: $0.rawValue, label: $0.rawValue, color: $0.swatchColor) }
    }

    private var appLanguageSummary: String {
        AppLanguage.fromStored(languageTag).nativeDisplayName
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(
                title: L10n.string("settings_poster_card_style", fallback: "Card & Poster Style"),
                subtitle: L10n.string(
                    "settings_poster_description",
                    fallback: "Customize card corner radius and Apple TV liquid glass appearance"
                )
            ) {
                CardStyleLivePreview(
                    customPosterURLPattern: customPosterURLPattern,
                    cornerRadiusOption: CardCornerRadiusOption.from(rawValue: cardCornerRadius),
                    isLiquidGlass: liquidGlassCards
                )
                .id(customPosterURLPattern)

                SettingsOptionRow(
                    title: L10n.string("settings_poster_card_radius", fallback: "Corner Radius"),
                    subtitle: L10n.string(
                        "tvos_card_radius_subtitle",
                        fallback: "Choose sharp, subtle, classic, rounded, or pill card corners"
                    ),
                    selection: $cardCornerRadius,
                    options: cardRadiusOptions,
                    accentColor: accentColor
                )
                .settingsEntryAnchor()
                .onAppear {
                    if CardCornerRadiusOption(rawValue: cardCornerRadius) == nil {
                        cardCornerRadius = CardCornerRadiusOption.from(rawValue: cardCornerRadius).rawValue
                    }
                }

                SettingsToggleRow(
                    title: L10n.string("tvos_liquid_glass_cards", fallback: "Liquid Glass Cards"),
                    subtitle: L10n.string(
                        "tvos_liquid_glass_cards_subtitle",
                        fallback: "Apply Apple TV frosted liquid glass effect, specular reflections, and translucent materials to portrait, landscape, and episode cards"
                    ),
                    isOn: $liquidGlassCards,
                    accentColor: accentColor
                )
            }

            SettingsFeatureSummaryCard(
                featureName: "Custom Poster URL",
                status: customPosterStatusSummary,
                actionSubtitle: "Paste a custom poster URL and choose which screens use it",
                accentColor: accentColor
            ) {
                showingCustomPosterSettings = true
            }

            SettingsGroup(
                title: L10n.string("settings_sidebar_tabs", fallback: "Sidebar"),
                subtitle: L10n.string("settings_sidebar_tabs_subtitle", fallback: "Choose which sections appear in the sidebar")
            ) {
                SettingsToggleRow(
                    title: L10n.string("settings_top_navigation", fallback: "Top Navigation Bar"),
                    subtitle: L10n.string("settings_top_navigation_subtitle", fallback: "Use the Apple TV top tab bar instead of the sidebar"),
                    isOn: $useTopNavigation,
                    accentColor: accentColor
                )
                SettingsToggleRow(
                    title: L10n.string("nav_calendar", fallback: "Calendar"),
                    subtitle: L10n.string(
                        "settings_show_calendar_tab_subtitle",
                        fallback: "Upcoming episodes and releases from your library"
                    ),
                    isOn: $showCalendarTab,
                    accentColor: accentColor
                )
                SettingsToggleRow(
                    title: L10n.string("nav_watch_party", fallback: "Watch Party"),
                    subtitle: L10n.string(
                        "settings_show_watch_party_tab_subtitle",
                        fallback: "Show Watch Party in the sidebar"
                    ),
                    isOn: $showWatchPartyTab,
                    accentColor: accentColor
                )
                SettingsToggleRow(
                    title: L10n.string("nav_live_tv", fallback: "Live TV"),
                    subtitle: L10n.string(
                        "iptv_enable_subtitle",
                        fallback: "Show Live TV in navigation"
                    ),
                    isOn: $nativeIPTVEnabled,
                    accentColor: accentColor
                )
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_double_back_to_exit", fallback: "Press Back Twice to Exit"),
                    subtitle: L10n.string(
                        "tvos_settings_double_back_to_exit_subtitle",
                        fallback: "When Back would leave FlowNet, the first press shows a reminder. Press Back again within 3 seconds to leave."
                    ),
                    isOn: $doubleBackToExit,
                    accentColor: accentColor
                )
                .opacity(useTopNavigation ? 0.46 : 1)
                .disabled(useTopNavigation)
            }

            // Fork (FlowNet TV): App Style, the FlowNet app icon colourways. The inherited styling
            // options it replaces are removed (FORK.md, "App Style").
            SettingsGroup(
                title: L10n.string("flownet_appearance_app_style", fallback: "App Style"),
                subtitle: L10n.string(
                    "flownet_appearance_app_style_subtitle",
                    fallback: "The FlowNet app icon on the Home Screen"
                )
            ) {
                SettingsAppIconRow(
                    selection: $appIcon,
                    accentColor: accentColor,
                    title: L10n.string("tvos_settings_app_icon", fallback: "App Icon"),
                    subtitle: (NuvioAppIcon(rawValue: appIcon) ?? .original).label
                )
                .onChange(of: appIcon) { _, _ in FlowNetBranding.applyIcon() }
            }

            SettingsGroup(
                title: L10n.string("tvos_appearance_focus_outline", fallback: "Focus Outline"),
                subtitle: L10n.string(
                    "tvos_appearance_focus_outline_subtitle",
                    fallback: "Accent color used for focused cards and controls"
                )
            ) {
                SettingsSwatchRow(swatches: accentSwatches, selection: $theme, accentColor: accentColor)
            }

            SettingsGroup(
                title: L10n.string("tvos_appearance_app_background", fallback: "App Background"),
                subtitle: L10n.string(
                    "tvos_appearance_app_background_subtitle",
                    fallback: "Body background color behind every screen"
                )
            ) {
                SettingsSwatchRow(swatches: backgroundSwatches, selection: $bodyColor, accentColor: accentColor)

                SettingsToggleRow(
                    title: L10n.string("appearance_amoled_mode", fallback: "AMOLED Mode"),
                    subtitle: L10n.string(
                        "appearance_amoled_mode_subtitle",
                        fallback: "Force a pure black background, overriding the choice above"
                    ),
                    isOn: $amoled,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("appearance_amoled_surfaces_mode", fallback: "AMOLED Surfaces"),
                    subtitle: L10n.string(
                        "appearance_amoled_surfaces_mode_subtitle",
                        fallback: "Flatten card and row surfaces when AMOLED mode is enabled"
                    ),
                    isOn: $amoledSurfaces,
                    accentColor: accentColor
                )
                .opacity(amoled ? 1 : 0.46)
                .disabled(!amoled)
            }

            SettingsGroup(
                title: L10n.string("appearance_font_and_language", fallback: "Font and Language"),
                subtitle: L10n.string(
                    "appearance_font_and_language_subtitle",
                    fallback: "Choose the typeface and locale used throughout the app"
                )
            ) {
                SettingsChoiceRow(
                    title: L10n.string("appearance_font", fallback: "App Font"),
                    subtitle: L10n.string(
                        "appearance_font_subtitle",
                        fallback: "Choose your preferred font"
                    ),
                    selection: $appFont,
                    options: AppFont.allCases.map(\.rawValue),
                    optionLabels: Dictionary(uniqueKeysWithValues: AppFont.allCases.map { ($0.rawValue, $0.displayName) }),
                    accentColor: accentColor
                )
                .onChange(of: appFont) { _, newValue in
                    AppFontManager.shared.setFont(AppFont.fromStored(newValue), persist: true)
                }

                // Same SettingsActionRow + LanguagePickerWindow pattern as Preferred Audio.
                SettingsActionRow(
                    title: L10n.string("appearance_language", fallback: "App Language"),
                    subtitle: L10n.string(
                        "appearance_language_subtitle",
                        fallback: "Override system language for the entire app"
                    ),
                    value: appLanguageSummary,
                    accentColor: accentColor
                ) {
                    onAppLanguage()
                }
                .focused(languageFocus, equals: .appLanguage)
            }
        }
        .onAppear {
            let resolvedFont = AppFont.fromStored(appFont)
            if appFont != resolvedFont.rawValue {
                appFont = resolvedFont.rawValue
            }
            // Migrate legacy English display names (e.g. "English") to BCP-47 tags.
            let resolved = AppLanguage.fromStored(languageTag)
            if languageTag != resolved.tag {
                languageTag = resolved.tag
            }
            if languageTag != localeManager.language.tag {
                localeManager.applyStoredTag(languageTag)
            }
        }
        .onChange(of: languageTag) { _, newValue in
            localeManager.applyStoredTag(newValue)
        }
        .onChange(of: localeManager.revision) { _, _ in
            // Keep summary in sync when the picker writes via AppLocaleManager.
            let resolved = AppLocaleManager.shared.language
            if languageTag != resolved.tag {
                languageTag = resolved.tag
            }
        }
        .onChange(of: cardCornerRadius) { _, _ in
            ProfileSettings.notifySettingsChanged()
        }
        .onChange(of: theme) { _, _ in
            ProfileSettings.notifySettingsChanged()
        }
        .onChange(of: bodyColor) { _, _ in
            ProfileSettings.notifySettingsChanged()
        }
        .onChange(of: amoled) { _, _ in
            ProfileSettings.notifySettingsChanged()
        }
        .onChange(of: liquidGlassCards) { _, _ in
            ProfileSettings.notifySettingsChanged()
        }
        .onChange(of: customPosterURLPattern) { oldPattern, newPattern in
            if oldPattern != newPattern {
                Task {
                    await PosterArtworkCache.clearAllArtwork()
                }
            }
            ProfileSettings.notifySettingsChanged()
        }
        .onChange(of: customPosterEnabledScreens) { oldScreens, newScreens in
            if oldScreens != newScreens {
                Task {
                    await PosterArtworkCache.clearAllArtwork()
                }
            }
            ProfileSettings.notifySettingsChanged()
        }
        .fullScreenCover(isPresented: $showingCustomPosterSettings) {
            SettingsFeatureSettingsSheet(
                title: "Custom Poster URL",
                subtitle: "Paste a custom poster URL template and choose where custom posters are applied"
            ) {
                CustomPosterSettingsSection(
                    accentColor: accentColor,
                    cornerRadiusOption: CardCornerRadiusOption.from(rawValue: cardCornerRadius),
                    isLiquidGlass: liquidGlassCards
                )
            }
            .defaultAppStorage(ProfileSettings.current)
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }
}

private struct CustomPosterSettingsSection: View {
    let accentColor: Color
    let cornerRadiusOption: CardCornerRadiusOption
    let isLiquidGlass: Bool

    @AppStorage(SettingsKey.customPosterURLPattern) private var customPosterURLPattern = ""
    @AppStorage(SettingsKey.customPosterEnabledScreens) private var customPosterEnabledScreens = "all"
    @State private var customPosterURLDraft = ""

    private var hasConfiguredURL: Bool {
        !customPosterURLPattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            SettingsGroup(
                title: "Poster URL",
                subtitle: "Leave blank to use provider artwork. Supports {id}, {id_type}, {typed_id}, {type}, {shape}, and ID types ({imdb_id}, {tmdb_id}, {tvdb_id}, etc.)."
            ) {
                CardStyleLivePreview(
                    customPosterURLPattern: customPosterURLPattern,
                    cornerRadiusOption: cornerRadiusOption,
                    isLiquidGlass: isLiquidGlass
                )
                .id(customPosterURLPattern)

                SettingsTextFieldRow(
                    title: "Custom Poster URL",
                    subtitle: "Paste a custom poster URL template (e.g. RPDB, Top Posters, or Pictorium)",
                    placeholder: "https://example.com/poster?id={id}&id_type={id_type}&type={type}",
                    text: $customPosterURLDraft,
                    fieldWidth: 560,
                    onCommit: {
                        let committedPattern = CustomPosterURLResolver.sanitizePattern(customPosterURLDraft)
                        customPosterURLDraft = committedPattern
                        customPosterURLPattern = committedPattern
                    }
                )
                .settingsEntryAnchor()

                if hasConfiguredURL {
                    SettingsActionRow(
                        title: "Clear Custom Poster URL",
                        subtitle: "Remove the custom poster URL and return to provider artwork",
                        value: "Clear",
                        accentColor: accentColor
                    ) {
                        customPosterURLDraft = ""
                        customPosterURLPattern = ""
                    }
                }
            }

            SettingsGroup(
                title: "Where to Apply",
                subtitle: "Choose which screens use custom poster artwork"
            ) {
                ForEach(CustomPosterScreen.tvOSScreens) { screen in
                    SettingsToggleRow(
                        title: "Apply to \(screen.title)",
                        subtitle: "Use custom poster artwork on \(screen.title.lowercased()) cards.",
                        isOn: customPosterScreenBinding(for: screen),
                        accentColor: accentColor
                    )
                }
            }
        }
        .onAppear {
            customPosterURLDraft = customPosterURLPattern
        }
        .onChange(of: customPosterURLPattern) { _, newPattern in
            customPosterURLDraft = newPattern
        }
    }

    private func customPosterScreenBinding(for screen: CustomPosterScreen) -> Binding<Bool> {
        Binding(
            get: {
                CustomPosterScreen.fromStorageValue(customPosterEnabledScreens).contains(screen)
            },
            set: { isEnabled in
                var screens = CustomPosterScreen.fromStorageValue(customPosterEnabledScreens)
                if isEnabled {
                    screens.insert(screen)
                } else {
                    screens.remove(screen)
                }
                customPosterEnabledScreens = CustomPosterScreen.storageValue(for: screens)
            }
        )
    }
}

// MARK: - Card Style Live Preview

private struct CardStyleLivePreview: View {
    let customPosterURLPattern: String
    let cornerRadiusOption: CardCornerRadiusOption
    let isLiquidGlass: Bool

    @State private var selectedTitle = PreviewTitle.random()
    @State private var loadedMetadata: NuvioMeta?
    @State private var hasAppeared = false

    private struct PreviewTitle: Identifiable {
        let id: String
        let name: String
        let tmdbId: Int

        static let samples = [
            PreviewTitle(id: "tt1375666", name: "Inception", tmdbId: 27_205),
            PreviewTitle(id: "tt0816692", name: "Interstellar", tmdbId: 157_336),
            PreviewTitle(id: "tt15239678", name: "Dune: Part Two", tmdbId: 693_134)
        ]

        static func random() -> PreviewTitle {
            samples.randomElement() ?? samples[0]
        }

        var fallbackMetadata: NuvioMeta {
            NuvioMeta(
                id: id,
                name: name,
                posterUrl: "https://images.metahub.space/poster/small/\(id)/img",
                imdbId: id,
                tmdbId: tmdbId,
                type: "movie"
            )
        }
    }

    private var portraitRadius: CGFloat { cornerRadiusOption.radius }

    private var previewMetadata: NuvioMeta {
        loadedMetadata ?? selectedTitle.fallbackMetadata
    }

    private var customPortraitArtworkURL: String? {
        CustomPosterURLResolver.resolve(
            pattern: customPosterURLPattern,
            meta: previewMetadata,
            shape: "poster"
        )
    }

    private var originalLandscapeArtworkURL: String? {
        previewMetadata.backgroundUrl ?? previewMetadata.landscapePosterUrl ?? previewMetadata.posterUrl
    }

    private var customLandscapeArtworkURL: String? {
        CustomPosterURLResolver.resolve(
            pattern: customPosterURLPattern,
            meta: previewMetadata,
            shape: "landscape"
        )
    }

    private var previewTitle: String {
        loadedMetadata?.name ?? selectedTitle.name
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("PORTRAIT")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white.opacity(0.55))
                        .tracking(1.2)

                    CachedPosterArtwork(
                        urlString: customPortraitArtworkURL ?? previewMetadata.posterUrl,
                        fallbackURLString: customPortraitArtworkURL == nil ? nil : previewMetadata.posterUrl,
                        width: 140,
                        height: 210,
                        maximumWidth: 140
                    ) {
                        Rectangle().fill(Color.white.opacity(0.07))
                    }
                    .frame(width: 140, height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: portraitRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: portraitRadius, style: .continuous)
                            .strokeBorder(
                                isLiquidGlass
                                    ? LinearGradient(
                                        colors: [Color.white.opacity(0.55), Color.white.opacity(0.20), Color.white.opacity(0.35)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                    : LinearGradient(colors: [Color.clear], startPoint: .top, endPoint: .bottom),
                                lineWidth: 1.5
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: portraitRadius, style: .continuous)
                            .stroke(AppFocusOutline.color, lineWidth: AppFocusOutline.width)
                    )

                    Text(previewTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.78))
                        .lineLimit(1)
                        .frame(width: 140, alignment: .leading)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("LANDSCAPE")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white.opacity(0.55))
                        .tracking(1.2)

                    CachedPosterArtwork(
                        urlString: customLandscapeArtworkURL ?? originalLandscapeArtworkURL,
                        fallbackURLString: customLandscapeArtworkURL == nil ? nil : originalLandscapeArtworkURL,
                        width: 373,
                        height: 210,
                        maximumWidth: 373
                    ) {
                        Rectangle().fill(Color.white.opacity(0.07))
                    }
                    .frame(width: 373, height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: portraitRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: portraitRadius, style: .continuous)
                            .strokeBorder(
                                isLiquidGlass
                                    ? LinearGradient(
                                        colors: [Color.white.opacity(0.55), Color.white.opacity(0.20), Color.white.opacity(0.35)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                    : LinearGradient(colors: [Color.clear], startPoint: .top, endPoint: .bottom),
                                lineWidth: 1.5
                            )
                    )

                    Text(previewTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.78))
                        .lineLimit(1)
                        .frame(width: 373, alignment: .leading)
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.78), value: cornerRadiusOption)
        .animation(.spring(response: 0.32, dampingFraction: 0.78), value: isLiquidGlass)
        .task(id: selectedTitle.id) {
            loadedMetadata = nil
            do {
                let metadata = try await CinemetaCatalogRepository().getMetadata(id: selectedTitle.id, type: "movie")
                guard !Task.isCancelled else { return }
                loadedMetadata = metadata
            } catch {
                // Keep the seeded title, IDs, and portrait fallback when Cinemeta is unavailable.
            }
        }
        .onAppear {
            if hasAppeared {
                selectedTitle = PreviewTitle.random()
                loadedMetadata = nil
            }
            hasAppeared = true
        }
    }
}
