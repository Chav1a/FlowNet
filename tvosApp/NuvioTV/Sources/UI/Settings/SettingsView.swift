import SwiftUI

enum AppFocusOutline {
    static var color: Color {
        let theme = ProfileSettings.current.string(forKey: SettingsKey.theme)
            ?? SettingsAccent.white.rawValue
        return SettingsAccent.color(for: theme)
    }
    static let width: CGFloat = 4
    static let emphasizedWidth: CGFloat = 6
}

enum SettingsCategory: String, CaseIterable, Identifiable {
    case account = "Account & Profiles"
    case appearance = "Appearance"
    case layout = "Layout & Discovery"
    case integrations = "Integrations"
    case playback = "Playback"
    case subtitles = "Subtitle Style"
    case advanced = "Advanced"
    case about = "About"

    var id: String { rawValue }

    /// Localized category title. `rawValue` stays English for stable identity.
    var title: String {
        switch self {
        case .account:
            return L10n.string("settings_account", fallback: "Account")
        case .appearance:
            return L10n.string("appearance_title", fallback: "Appearance")
        case .layout:
            return L10n.string("settings_layout", fallback: "Layout")
        case .integrations:
            return L10n.string("settings_integration", fallback: "Integrations")
        case .playback:
            return L10n.string("settings_playback", fallback: "Playback")
        case .subtitles:
            return L10n.string("tvos_settings_subtitle_style", fallback: "Subtitle Style")
        case .advanced:
            return L10n.string("settings_advanced", fallback: "Advanced")
        case .about:
            return L10n.string("about_title", fallback: "About")
        }
    }

    var subtitle: String {
        switch self {
        case .account:
            return L10n.string(
                "settings_account_subtitle",
                fallback: "Account and sync status"
            )
        case .appearance:
            return L10n.string(
                "appearance_subtitle",
                fallback: "Choose your color theme, font and language"
            )
        case .layout:
            return L10n.string(
                "settings_layout_subtitle",
                fallback: "Home structure and poster styles"
            )
        case .integrations:
            return L10n.string(
                "settings_integrations_section_subtitle",
                fallback: "Manage available integrations"
            )
        case .playback:
            return L10n.string(
                "settings_playback_subtitle",
                fallback: "Player, subtitles, and auto-play"
            )
        case .subtitles:
            return L10n.string(
                "tvos_settings_subtitle_style_subtitle",
                fallback: "How subtitles look on every video you watch"
            )
        case .advanced:
            return L10n.string(
                "settings_advanced_subtitle",
                fallback: "Performance, navigation, cache, and diagnostics"
            )
        case .about:
            return L10n.string(
                "about_subtitle",
                fallback: "App information, updates, and legal links"
            )
        }
    }

    var iconName: String {
        switch self {
        case .account: return "person.crop.circle"
        case .appearance: return "paintpalette"
        case .layout: return "rectangle.grid.2x2"
        case .integrations: return "link"
        case .playback: return "play.circle"
        case .subtitles: return "captions.bubble"
        case .advanced: return "wrench.and.screwdriver"
        case .about: return "info.circle"
        }
    }
}

enum LanguagePickerKind: Hashable {
    case appLanguage
    case audio
    case subtitles
}

struct SettingsView: View {
    @Binding var selectedCategory: SettingsCategory
    let activeProfile: Profile?
    let accountEmail: String?
    let isAuthenticated: Bool
    let sessionNeedsReauthentication: Bool
    let onChangeProfileName: ((String, String) -> Void)?
    let onChangeProfileAvatar: ((String, String) -> Void)?
    let onChangeProfileBackground: ((String, String?, String?) -> Void)?
    let onChangeProfilePin: ((String, String?, String?) async -> Bool)?
    let onVerifyProfilePin: ((String, String) async -> Bool)?
    let onSignIn: (() -> Void)?
    let onSignOut: (() -> Void)?
    let onSwitchProfile: (() -> Void)?
    /// Fork (FlowNet TV): deletes a Local Account profile.
    var onDeleteProfile: ((String) -> Void)? = nil
    /// Fork (FlowNet TV): Change Account in a Nuvio Account.
    var onChangeAccount: (() -> Void)? = nil

    init(
        selectedCategory: Binding<SettingsCategory>,
        activeProfile: Profile? = nil,
        accountEmail: String? = nil,
        isAuthenticated: Bool = false,
        sessionNeedsReauthentication: Bool = false,
        onChangeProfileName: ((String, String) -> Void)? = nil,
        onChangeProfileAvatar: ((String, String) -> Void)? = nil,
        onChangeProfileBackground: ((String, String?, String?) -> Void)? = nil,
        onChangeProfilePin: ((String, String?, String?) async -> Bool)? = nil,
        onVerifyProfilePin: ((String, String) async -> Bool)? = nil,
        onSignIn: (() -> Void)? = nil,
        onSignOut: (() -> Void)? = nil,
        onSwitchProfile: (() -> Void)? = nil,
        onDeleteProfile: ((String) -> Void)? = nil,
        onChangeAccount: (() -> Void)? = nil
    ) {
        self.onDeleteProfile = onDeleteProfile
        self.onChangeAccount = onChangeAccount
        self._selectedCategory = selectedCategory
        self.activeProfile = activeProfile
        self.accountEmail = accountEmail
        self.isAuthenticated = isAuthenticated
        self.sessionNeedsReauthentication = sessionNeedsReauthentication
        self.onChangeProfileName = onChangeProfileName
        self.onChangeProfileAvatar = onChangeProfileAvatar
        self.onChangeProfileBackground = onChangeProfileBackground
        self.onChangeProfilePin = onChangeProfilePin
        self.onVerifyProfilePin = onVerifyProfilePin
        self.onSignIn = onSignIn
        self.onSignOut = onSignOut
        self.onSwitchProfile = onSwitchProfile
    }

    @State private var presentedLanguagePicker: LanguagePickerKind?
    @State private var presentedProfilePinMode: ProfilePinSheetMode?
    @FocusState private var focusedCategory: SettingsCategory?
    @FocusState private var focusedLanguagePreference: LanguagePickerKind?
    /// Whether focus has entered the current category's detail pane at least once.
    /// The entry lock (land on the first row) only fires on the first entry; after
    /// that, re-entry stays unlocked so the detail's own focus restoration can
    /// return to the last row instead of being blocked by the lock.
    @State private var detailVisited = false
    @AppStorage(SettingsKey.theme) private var theme = SettingsAccent.white.rawValue
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.font) private var appFont = "Inter"
    /// BCP-47 app UI language tag; empty string means System default.
    @AppStorage(SettingsKey.language) private var appLanguageTag = ""
    @AppStorage(SettingsKey.audioLanguage) private var audioLanguage = "System"
    @AppStorage(SettingsKey.subtitleLanguages) private var subtitleLanguages = ""
    @AppStorage(SettingsKey.subtitleLanguage) private var subtitleLanguage = "System"
    @AppStorage(SettingsKey.subtitleLanguageSecondary) private var subtitleLanguageSecondary = "None"
    @AppStorage(SettingsKey.subtitleLanguageTertiary) private var subtitleLanguageTertiary = "None"

    private let pickerLanguages = SubtitleLanguagePreferences.settingsOptions
    /// Display labels for the app-language panel (System first, then native endonyms).
    private var appLanguagePickerOptions: [String] {
        AppLanguage.pickerLanguages.map { language in
            language == .system ? "System" : language.nativeDisplayName
        }
    }

    private var accentColor: Color {
        SettingsAccent.color(for: theme)
    }

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                categoryGrid
                    .focusSection()
                    .defaultFocusIfAvailable($focusedCategory, selectedCategory)
                    .onChange(of: focusedCategory) { _, newValue in
                        // focusedCategory goes nil exactly when focus leaves the
                        // sidebar for the detail pane — record that so re-entry is
                        // no longer locked to the first row.
                        if newValue == nil { detailVisited = true }
                    }
                    .onChange(of: selectedCategory) { oldCat, newCat in
                        TVHomeDebugTrace.log("settings.selectedCategory changed from \(oldCat.rawValue) to \(newCat.rawValue)")
                        // A newly opened category should lock to its first row again.
                        detailVisited = false
                    }

                Group {
                    if selectedCategory == .subtitles {
                        VStack(alignment: .leading, spacing: 28) {
                            selectedCategoryHeader
                            SubtitleStyleSettingsView(accentColor: accentColor)
                        }
                        .padding(.leading, 44)
                        .padding(.trailing, 72)
                        // No bottom padding: the scrolling controls run all the way
                        // to the screen edge (the preview above stays pinned), so the
                        // list isn't cut short with dead space below it.
                        .padding(.top, 56)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 28) {
                                selectedCategoryHeader
                                selectedCategoryContent
                            }
                            .padding(.leading, 44)
                            .padding(.trailing, 72)
                            .padding(.vertical, 56)
                            // No TVTopBarScrollAnchor here: this ScrollView is rebuilt for every
                            // category (.id below), and moving the top bar's content scroll view
                            // to each new instance left the bar hidden and the header clipped
                            // after scrolling down and back up.
                        }
                        // Every category shares this one ScrollView, so without a
                        // per-category identity SwiftUI reuses it and carries the
                        // previous category's scroll offset into the next one.
                        // (Subtitles looked right only because it lives in the
                        // other branch, which is rebuilt on the way in.)
                        .id(selectedCategory)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .focusSection()
                // Lock every detail row except the first while focus is still in
                // the sidebar and this category hasn't been entered yet, so the
                // first right-press lands on the first row regardless of which pill
                // it came from. Cleared once focus enters so re-entry isn't blocked.
                .environment(\.settingsEntryLocked, focusedCategory != nil && !detailVisited)
                // Back from a setting returns focus to its selected category;
                // Back from the category list remains handled by the TabView.
                .onExitCommand {
                    focusedCategory = selectedCategory
                }
            }
            .disabled(presentedLanguagePicker != nil || presentedProfilePinMode != nil)
            .allowsHitTesting(presentedLanguagePicker == nil && presentedProfilePinMode == nil)

            if let picker = presentedLanguagePicker {
                LanguagePickerWindow(
                    title: languagePickerTitle(picker),
                    subtitle: languagePickerSubtitle(picker),
                    systemImage: languagePickerSystemImage(picker),
                    selection: languagePickerSelection(picker),
                    languages: picker == .appLanguage ? appLanguagePickerOptions : (picker == .audio ? SubtitleLanguagePreferences.audioSettingsOptions : pickerLanguages),
                    allowsMultiple: picker == .subtitles,
                    accentColor: accentColor
                ) {
                    dismissLanguagePicker(picker)
                }
                .id(picker)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(1)
            }

            if let mode = presentedProfilePinMode, let profile = activeProfile {
                ProfilePinManagementView(
                    mode: mode,
                    profileName: ProfileDisplayName.resolve(
                        profile: profile,
                        settingsName: profile.name
                    ),
                    onVerify: { pin in
                        await onVerifyProfilePin?(profile.id, pin) == true
                    },
                    onSave: { pin, currentPin in
                        await onChangeProfilePin?(profile.id, pin, currentPin) == true
                    },
                    onDismiss: {
                        presentedProfilePinMode = nil
                    }
                )
                .transition(.opacity)
                .zIndex(2)
                .onExitCommand {
                    presentedProfilePinMode = nil
                }
            }
        }
        .background(Color.nuvioBackground(amoled: amoled, body: bodyColor).ignoresSafeArea())
        .animation(.easeOut(duration: 0.16), value: presentedLanguagePicker != nil)
        .animation(.easeInOut(duration: 0.18), value: presentedProfilePinMode != nil)
        .onAppear {
            TVHomeDebugTrace.log("settings.appear category=\(selectedCategory.rawValue)")
        }
        .onDisappear {
            TVHomeDebugTrace.log("settings.disappear")
            NuvioSyncManager.current?.flushPendingPushes()
        }
    }

    private var audioLanguageSelection: Binding<[String]> {
        Binding(
            get: {
                (SubtitleLanguagePreferences.supportedLanguages.contains(audioLanguage) || audioLanguage.caseInsensitiveCompare("Original") == .orderedSame)
                    ? [audioLanguage]
                    : []
            },
            set: { selection in
                audioLanguage = selection.first ?? "System"
            }
        )
    }

    private var subtitleLanguageSelection: Binding<[String]> {
        Binding(
            get: {
                SubtitleLanguagePreferences.ordered(
                    encoded: subtitleLanguages,
                    primary: subtitleLanguage,
                    secondary: subtitleLanguageSecondary,
                    tertiary: subtitleLanguageTertiary
                )
            },
            set: { selection in
                let ordered = SubtitleLanguagePreferences.ordered(selection)
                subtitleLanguages = SubtitleLanguagePreferences.encode(ordered)

                // Mirror the first three choices for older synced app builds.
                subtitleLanguage = ordered.indices.contains(0) ? ordered[0] : "System"
                subtitleLanguageSecondary = ordered.indices.contains(1) ? ordered[1] : "None"
                subtitleLanguageTertiary = ordered.indices.contains(2) ? ordered[2] : "None"
            }
        )
    }

    /// Single-select binding for app UI language. Empty selection = System (same
    /// contract LanguagePickerWindow uses for Preferred Audio).
    private var appLanguageSelection: Binding<[String]> {
        Binding(
            get: {
                let language = AppLanguage.fromStored(appLanguageTag)
                return language == .system ? [] : [language.nativeDisplayName]
            },
            set: { selection in
                let choice = selection.first
                let language: AppLanguage
                if choice == nil || choice == "System" {
                    language = .system
                } else if let match = AppLanguage.pickerLanguages.first(where: {
                    $0 != .system && $0.nativeDisplayName == choice
                }) {
                    language = match
                } else {
                    language = .system
                }
                appLanguageTag = language.tag
                AppLocaleManager.shared.setLanguage(language, persist: true)
            }
        )
    }

    private func languagePickerTitle(_ picker: LanguagePickerKind) -> String {
        switch picker {
        case .appLanguage:
            return L10n.string("appearance_language", fallback: "App Language")
        case .audio:
            return L10n.string("tvos_playback_preferred_audio", fallback: "Preferred Audio")
        case .subtitles:
            return L10n.string("tvos_playback_preferred_subtitle", fallback: "Preferred Subtitle")
        }
    }

    private func languagePickerSubtitle(_ picker: LanguagePickerKind) -> String {
        switch picker {
        case .appLanguage:
            return L10n.string(
                "appearance_language_subtitle",
                fallback: "Override system language"
            )
        case .audio:
            return L10n.string(
                "tvos_playback_choose_audio",
                fallback: "Choose the default audio language."
            )
        case .subtitles:
            return L10n.string(
                "tvos_playback_choose_subtitle",
                fallback: "Choose any languages in priority order. System shows every language in the player."
            )
        }
    }

    private func languagePickerSystemImage(_ picker: LanguagePickerKind) -> String {
        switch picker {
        case .appLanguage: return "globe"
        case .audio: return "speaker.wave.2.fill"
        case .subtitles: return "captions.bubble.fill"
        }
    }

    private func languagePickerSelection(_ picker: LanguagePickerKind) -> Binding<[String]> {
        switch picker {
        case .appLanguage: return appLanguageSelection
        case .audio: return audioLanguageSelection
        case .subtitles: return subtitleLanguageSelection
        }
    }

    private func dismissLanguagePicker(_ picker: LanguagePickerKind) {
        presentedLanguagePicker = nil
        DispatchQueue.main.async {
            focusedLanguagePreference = picker
        }
    }

    private var categoryGrid: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(L10n.string("nav_settings", fallback: "Settings"))
                .font(.system(size: 42, weight: .bold))
                .foregroundColor(.white)
                .padding(.leading, 10)

            VStack(alignment: .leading, spacing: 14) {
                ForEach(SettingsCategory.allCases) { category in
                    let isSelectedCategory = selectedCategory == category
                    let isFocusedCategory = focusedCategory == category
                    // Fixes "left out of the detail pane flashes the wrong pill":
                    // while focus is in the detail pane (focusedCategory == nil), only
                    // the open category stays focusable. A left-press is directional
                    // and tvOS lands on the geometric nearest *focusable* pill, so
                    // with a single candidate it goes straight to the open one — no
                    // wrong pill ever receives focus, so none can flash. All pills
                    // become focusable again the moment focus is back in the sidebar,
                    // so up/down still moves between every category. Disabling is safe
                    // visually here: PosterCardButtonStyle ignores isEnabled, so a
                    // non-focusable pill looks identical to a focusable one.
                    let isFocusable = isSelectedCategory || focusedCategory != nil

                    SettingsCategoryPill(
                        title: category.title,
                        iconName: category.iconName,
                        isSelected: isSelectedCategory,
                        isFocused: isFocusedCategory,
                        accentColor: accentColor
                    ) {
                        selectedCategory = category
                    }
                    .focused($focusedCategory, equals: category)
                    .disabled(!isFocusable)
                }
            }
        }
        .padding(.leading, 58)
        .padding(.trailing, 22)
        .padding(.top, 58)
        .frame(width: 510)
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private var selectedCategoryHeader: some View {
        SettingsDetailHeader(
            title: selectedCategory.title,
            subtitle: selectedCategory.subtitle,
            iconName: selectedCategory.iconName,
            accentColor: accentColor
        )
    }

    @ViewBuilder
    private var selectedCategoryContent: some View {
        switch selectedCategory {
        case .account:
            AccountSettingsView(
                accentColor: accentColor,
                activeProfile: activeProfile,
                accountEmail: accountEmail,
                isAuthenticated: isAuthenticated,
                sessionNeedsReauthentication: sessionNeedsReauthentication,
                onChangeProfileName: onChangeProfileName,
                onChangeProfileAvatar: onChangeProfileAvatar,
                onChangeProfileBackground: onChangeProfileBackground,
                onChangeProfilePin: onChangeProfilePin,
                onVerifyProfilePin: onVerifyProfilePin,
                onSignIn: onSignIn,
                onSignOut: onSignOut,
                onSwitchProfile: onSwitchProfile,
                onPresentPin: { mode in
                    presentedProfilePinMode = mode
                },
                onDeleteProfile: onDeleteProfile,
                onChangeAccount: onChangeAccount
            )
        case .appearance:
            AppearanceSettingsView(
                accentColor: accentColor,
                languageFocus: $focusedLanguagePreference,
                onAppLanguage: {
                    focusedLanguagePreference = .appLanguage
                    presentedLanguagePicker = .appLanguage
                }
            )
        case .layout:
            LayoutDiscoverySettingsView(accentColor: accentColor)
        case .integrations:
            IntegrationSettingsView(
                accentColor: accentColor,
                profileID: activeProfile?.id
            )
                .id(activeProfile?.id ?? "none")
        case .playback:
            PlaybackSettingsView(
                accentColor: accentColor,
                languageFocus: $focusedLanguagePreference,
                onAudioLanguage: {
                    focusedLanguagePreference = .audio
                    presentedLanguagePicker = .audio
                },
                onSubtitleLanguages: {
                    focusedLanguagePreference = .subtitles
                    presentedLanguagePicker = .subtitles
                }
            )
        case .subtitles:
            SubtitleStyleSettingsView(accentColor: accentColor)
        case .advanced:
            AdvancedSettingsView(accentColor: accentColor)
        case .about:
            AboutSettingsView(accentColor: accentColor)
        }
    }
}

private struct SettingsCategoryPill: View {
    let title: String
    let iconName: String
    let isSelected: Bool
    let isFocused: Bool
    let accentColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 22) {
                Image(systemName: iconName)
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundColor(iconColor)
                    .frame(width: 48, height: 48)

                Text(title)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(textColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 26)
            .frame(width: 430, height: 92, alignment: .leading)
            .modifier(SettingsCategoryPillBackground(isSelected: isSelected, isFocused: isFocused))
            .overlay(
                Capsule()
                    .strokeBorder(borderColor, lineWidth: isFocused ? AppFocusOutline.width : 1)
            )
            .animation(.easeOut(duration: 0.14), value: isSelected)
        }
        .buttonStyle(PosterCardButtonStyle())
        .focusEffectDisabledIfAvailable()
        .scaleEffect(isFocused ? 1.06 : 1.0)
        .zIndex(isFocused ? 1 : 0)
        .animation(.easeOut(duration: 0.14), value: isFocused)
    }

    private var iconColor: Color {
        if isFocused { return .black }
        return isSelected ? .white.opacity(0.90) : .white.opacity(0.78)
    }

    private var textColor: Color {
        if isFocused { return .black }
        return isSelected ? .white.opacity(0.96) : .white.opacity(0.82)
    }

    private var borderColor: Color {
        if isFocused {
            return .clear
        }
        return Color.white.opacity(isSelected ? 0.14 : 0.07)
    }
}

private struct SettingsCategoryPillBackground: ViewModifier {
    let isSelected: Bool
    let isFocused: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isFocused {
            content.background(Color.white, in: Capsule())
        } else if isSelected {
            content.background(Color.white.opacity(0.14), in: Capsule())
        } else {
            content.background(Color.white.opacity(0.06), in: Capsule())
        }
    }
}

#if DEBUG
private struct SettingsViewPreviewHost: View {
    @State private var selectedCategory: SettingsCategory = .account

    var body: some View {
        SettingsView(selectedCategory: $selectedCategory)
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsViewPreviewHost()
    }
}
#endif
