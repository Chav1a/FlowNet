import SwiftUI

/// Settings > Integrations > Surprise Me.
struct SurpriseMeOptionsSheet: View {
    let accentColor: Color
    let profileID: String?

    private var profileScope: String { profileID ?? "default" }

    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.showSurpriseMeTab) private var showTab = false
    @AppStorage(SettingsKey.surpriseMeUseTMDB) private var useTMDB = true
    @AppStorage(SettingsKey.surpriseMeUseTrackers) private var useTrackers = true
    @AppStorage(SettingsKey.surpriseMeContent) private var content = SurpriseMeContent.all.rawValue
    @AppStorage(SettingsKey.surpriseMeAIProvider) private var provider = SurpriseMeAIProvider.off.rawValue
    @AppStorage(SettingsKey.surpriseMeAIModel) private var model = ""
    @AppStorage(SettingsKey.tmdbEnabled) private var tmdbEnabled = false
    @State private var apiKey = ""
    @State private var confirmingTab = false
    @State private var confirmingAI = false
    @State private var previousProvider = SurpriseMeAIProvider.off.rawValue
    @AppStorage(SettingsKey.aiCatalogMovies) private var aiCatalogMovies = false
    @AppStorage(SettingsKey.aiCatalogSeries) private var aiCatalogSeries = false
    @AppStorage(SettingsKey.aiCatalogAnimeMovies) private var aiCatalogAnimeMovies = false
    @AppStorage(SettingsKey.aiCatalogAnimeSeries) private var aiCatalogAnimeSeries = false
    @ObservedObject private var aiCatalogStore = AIHomeCatalogStore.shared

    private var aiCatalogsAvailable: Bool {
        selectedProvider != .off && !SurpriseMeAIKeyStore.apiKey(for: selectedProvider, profileScope: profileScope).isEmpty && tmdbReady
    }

    private var aiCatalogStatus: String {
        if aiCatalogStore.isBuilding {
            return L10n.string("ai_catalog_status_building", fallback: "Building your rows…")
        }
        guard let builtAt = aiCatalogStore.cache?.builtAt else {
            return L10n.string("ai_catalog_status_never", fallback: "Not built yet")
        }
        let formatter = RelativeDateTimeFormatter()
        return L10n.format(
            "ai_catalog_status_built",
            fallback: "Updated %@",
            formatter.localizedString(for: builtAt, relativeTo: Date())
        )
    }

    private var selectedProvider: SurpriseMeAIProvider { SurpriseMeAIProvider(rawValue: provider) ?? .off }
    private var tmdbReady: Bool { tmdbEnabled && TmdbDetailsService.isAvailableForSurpriseMe }
    private var usesSubtitleKey: Bool {
        apiKey.isEmpty && !SurpriseMeAIKeyStore.apiKey(for: selectedProvider, profileScope: profileScope).isEmpty
    }

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor).ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(L10n.string("nav_surprise_me", fallback: "Surprise Me"))
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)
                        Text(L10n.string(
                            "surprise_me_sheet_description",
                            fallback: "A tab that suggests movies and series you haven't seen, chosen for your tastes. It learns from this profile's watch history, library and Continue Watching."
                        ))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.62))
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    SettingsGroup(
                        title: L10n.string("surprise_me_group_tab", fallback: "Tab"),
                        subtitle: L10n.string("surprise_me_group_tab_subtitle", fallback: "Adds Surprise Me to the sidebar or top bar")
                    ) {
                        SettingsToggleRow(
                            title: L10n.string("surprise_me_show_tab", fallback: "Show Surprise Me"),
                            subtitle: L10n.string("surprise_me_show_tab_subtitle", fallback: "Off by default. You are asked before it turns on."),
                            isOn: Binding(
                                get: { showTab },
                                set: { isOn in if isOn { confirmingTab = true } else { setOption(false, key: SettingsKey.showSurpriseMeTab) } }
                            ),
                            accentColor: accentColor
                        )
                    }

                    SettingsGroup(
                        title: L10n.string("surprise_me_group_sources", fallback: "Where suggestions come from"),
                        subtitle: L10n.string("surprise_me_group_sources_subtitle", fallback: "Anything you already watched is always left out")
                    ) {
                        SettingsOptionRow(
                            title: L10n.string("surprise_me_content", fallback: "Suggest"),
                            subtitle: L10n.string(
                                "surprise_me_content_subtitle",
                                fallback: "With both, you get more of what you watch most"
                            ),
                            selection: option($content, key: SettingsKey.surpriseMeContent),
                            options: SurpriseMeContent.allCases.map(\.rawValue),
                            accentColor: accentColor,
                            optionLabel: { SurpriseMeContent(rawValue: $0)?.label ?? $0 }
                        )
                        SettingsToggleRow(
                            title: L10n.string("surprise_me_use_trackers", fallback: "Learn from connected trackers"),
                            subtitle: L10n.string(
                                "surprise_me_use_trackers_subtitle",
                                fallback: "Refresh Trakt, Simkl, MDBList and WeTrakr history when the tab opens, at most every 30 minutes"
                            ),
                            isOn: option($useTrackers, key: SettingsKey.surpriseMeUseTrackers),
                            accentColor: accentColor
                        )
                        SettingsToggleRow(
                            title: L10n.string("surprise_me_use_tmdb", fallback: "Find titles on TMDB"),
                            subtitle: tmdbReady
                                ? L10n.string("surprise_me_use_tmdb_subtitle", fallback: "Add TMDB's recommendations for your favourite titles and well-rated ones in your favourite genres, not only your Home catalogs")
                                : L10n.string("surprise_me_use_tmdb_unavailable", fallback: "Turn on TMDB with an API key in Integrations > Metadata Providers to use this"),
                            isOn: option($useTMDB, key: SettingsKey.surpriseMeUseTMDB),
                            accentColor: accentColor,
                            isAvailable: tmdbReady
                        )
                    }

                    SettingsGroup(
                        title: L10n.string("surprise_me_group_ai", fallback: "AI (optional)"),
                        subtitle: L10n.string(
                            "surprise_me_group_ai_subtitle",
                            fallback: "With your own key, an AI learns your taste from your whole history, chooses among the titles found and suggests others, and says why. Its own suggestions are checked on TMDB, so it never shows something that doesn't exist or that you've already watched."
                        )
                    ) {
                        SettingsOptionRow(
                            title: L10n.string("surprise_me_ai_provider", fallback: "AI Provider"),
                            subtitle: selectedProvider == .off
                                ? L10n.string("surprise_me_ai_provider_off", fallback: "Off: Surprise Me chooses on its own")
                                : selectedProvider.keyHint,
                            selection: Binding(
                                get: { provider },
                                set: { newValue in
                                    let oldProvider = provider
                                    guard setOption(newValue, key: SettingsKey.surpriseMeAIProvider) else { return }
                                    if newValue != SurpriseMeAIProvider.off.rawValue, oldProvider == SurpriseMeAIProvider.off.rawValue {
                                        previousProvider = oldProvider
                                        confirmingAI = true
                                    }
                                    setOption("", key: SettingsKey.surpriseMeAIModel)
                                    loadKey(for: SurpriseMeAIProvider(rawValue: newValue) ?? .off)
                                }
                            ),
                            options: SurpriseMeAIProvider.allCases.map(\.rawValue),
                            accentColor: accentColor
                        )

                        if selectedProvider != .off {
                            let keyProvider = selectedProvider
                            SettingsNativeTextFieldRow(
                                title: L10n.format("settings_ai_subtitles_provider_api_key_title", fallback: "%@ API Key", selectedProvider.rawValue),
                                subtitle: usesSubtitleKey
                                    ? L10n.string("surprise_me_ai_uses_subtitle_key", fallback: "Using the key saved for AI Subtitles. Enter one here to use a different key.")
                                    : selectedProvider.keyHint,
                                placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                                text: Binding(
                                    get: { apiKey },
                                    set: { value in
                                        guard keyProvider == selectedProvider else { return }
                                        apiKey = value
                                        SurpriseMeAIKeyStore.save(value, for: keyProvider, profileScope: profileScope)
                                    }
                                ),
                                isSecure: true
                            )
                            // A list of models known to work, never a text field. With a
                            // single model the row only shows which one is used.
                            let models = selectedProvider.suggestedModels
                            SettingsOptionRow(
                                title: L10n.string("surprise_me_ai_model", fallback: "Model"),
                                subtitle: models.count > 1
                                    ? L10n.string("surprise_me_ai_model_choose", fallback: "Choose which model suggests titles")
                                    : L10n.string("surprise_me_ai_model_only", fallback: "The only model available for this provider"),
                                selection: Binding(
                                    get: { SurpriseMeAIConfiguration.normalizedModel(model, for: selectedProvider) },
                                    set: { setOption($0, key: SettingsKey.surpriseMeAIModel) }
                                ),
                                options: models.map(\.id),
                                accentColor: accentColor,
                                optionLabel: { id in models.first { $0.id == id }?.name ?? id }
                            )
                            .disabled(models.count <= 1)
                            .opacity(models.count <= 1 ? 0.6 : 1)
                            Text(L10n.string(
                                "surprise_me_ai_privacy",
                                fallback: "When you press Surprise Me, the provider you chose receives, with your key: the titles and years of up to 120 movies and shows you watched, 60 you saved and 20 you're watching, your genre shares, which suggestions you opened or skipped this session, and the candidate titles. The AI learns your taste from all of it, picks from the candidates and can suggest other movies and series, which are shown only if TMDB confirms they exist and you haven't watched them. Your key stays in this Apple TV's Keychain and never syncs."
                            ))
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(.white.opacity(0.56))
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    SettingsGroup(
                        title: L10n.string("ai_catalog_group", fallback: "For You rows"),
                        subtitle: aiCatalogsAvailable
                            ? L10n.string(
                                "ai_catalog_group_subtitle",
                                fallback: "Rows at the top of Home that your AI builds from everything you watched and saved. Up to 30 titles each, checked on TMDB, refreshed once a day or after 10 new titles."
                            )
                            : L10n.string(
                                "ai_catalog_group_unavailable",
                                fallback: "Needs an AI provider with a key above, and TMDB with an API key in Integrations."
                            )
                    ) {
                        SettingsToggleRow(
                            title: L10n.string("ai_catalog_movies_toggle", fallback: "Movies for you"),
                            subtitle: L10n.string("ai_catalog_movies_toggle_subtitle", fallback: "A row of movies picked for you"),
                            isOn: option($aiCatalogMovies, key: SettingsKey.aiCatalogMovies),
                            accentColor: accentColor,
                            isAvailable: aiCatalogsAvailable
                        )
                        SettingsToggleRow(
                            title: L10n.string("ai_catalog_series_toggle", fallback: "Series for you"),
                            subtitle: L10n.string("ai_catalog_series_toggle_subtitle", fallback: "A row of series picked for you"),
                            isOn: option($aiCatalogSeries, key: SettingsKey.aiCatalogSeries),
                            accentColor: accentColor,
                            isAvailable: aiCatalogsAvailable
                        )
                        SettingsToggleRow(
                            title: L10n.string("ai_catalog_anime_movies_toggle", fallback: "Anime movies for you"),
                            subtitle: L10n.string("ai_catalog_anime_movies_toggle_subtitle", fallback: "A row of anime films picked for you"),
                            isOn: option($aiCatalogAnimeMovies, key: SettingsKey.aiCatalogAnimeMovies),
                            accentColor: accentColor,
                            isAvailable: aiCatalogsAvailable
                        )
                        SettingsToggleRow(
                            title: L10n.string("ai_catalog_anime_series_toggle", fallback: "Anime series for you"),
                            subtitle: L10n.string("ai_catalog_anime_series_toggle_subtitle", fallback: "A row of anime series picked for you"),
                            isOn: option($aiCatalogAnimeSeries, key: SettingsKey.aiCatalogAnimeSeries),
                            accentColor: accentColor,
                            isAvailable: aiCatalogsAvailable
                        )
                        if aiCatalogsAvailable, aiCatalogMovies || aiCatalogSeries || aiCatalogAnimeMovies || aiCatalogAnimeSeries {
                            SettingsActionRow(
                                title: L10n.string("ai_catalog_refresh", fallback: "Refresh now"),
                                subtitle: aiCatalogStatus,
                                value: aiCatalogStore.isBuilding ? "…" : L10n.string("ai_catalog_refresh_action", fallback: "Refresh"),
                                accentColor: accentColor
                            ) {
                                if profileID == ProfileSettings.activeProfileID {
                                    aiCatalogStore.refreshIfNeeded(force: true)
                                }
                            }
                        }
                    }
                }
                .frame(width: 1_000, alignment: .leading)
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
            .focusSection()
        }
        .onAppear { loadKey(for: selectedProvider) }
        .onChange(of: aiCatalogMovies) { _, _ in catalogSettingsChanged() }
        .onChange(of: aiCatalogSeries) { _, _ in catalogSettingsChanged() }
        .onChange(of: aiCatalogAnimeMovies) { _, _ in catalogSettingsChanged() }
        .onChange(of: aiCatalogAnimeSeries) { _, _ in catalogSettingsChanged() }
        .onChange(of: provider) { _, _ in catalogSettingsChanged() }
        .alert(
            L10n.string("surprise_me_consent_title", fallback: "Turn on Surprise Me?"),
            isPresented: $confirmingTab
        ) {
            Button(L10n.string("surprise_me_consent_confirm", fallback: "Turn On")) { setOption(true, key: SettingsKey.showSurpriseMeTab) }
            Button(L10n.string("action_cancel", fallback: "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.string(
                "flownet_surprise_me_consent_message",
                fallback: "Surprise Me learns your tastes from this profile's watch history, library and Continue Watching, including what your connected trackers (Trakt, Simkl, MDBList, WeTrakr) report, and suggests movies and series you haven't seen. Your tastes are worked out on this Apple TV from this profile's own data. Nothing is shared with anyone else unless you add an AI key below. A Surprise Me tab will be added to the menu."
            ))
        }
        .alert(
            L10n.string("surprise_me_ai_consent_title", fallback: "Use AI for Surprise Me?"),
            isPresented: $confirmingAI
        ) {
            Button(L10n.string("surprise_me_consent_confirm", fallback: "Turn On")) {}
            Button(L10n.string("action_cancel", fallback: "Cancel"), role: .cancel) {
                setOption(previousProvider, key: SettingsKey.surpriseMeAIProvider)
                loadKey(for: SurpriseMeAIProvider(rawValue: previousProvider) ?? .off)
            }
        } message: {
            Text(L10n.string(
                "surprise_me_ai_consent_message",
                fallback: "Each time Surprise Me asks the AI, the titles of what you watched, saved and are watching (up to 200), your genre shares, how you reacted to this session's suggestions and a list of candidate titles are sent to the AI provider with your API key. Requests use your provider's quota."
            ))
        }
    }

    private func option<Value>(_ binding: Binding<Value>, key: String) -> Binding<Value> {
        Binding(get: { binding.wrappedValue }, set: { setOption($0, key: key) })
    }

    @discardableResult
    private func setOption<Value>(_ value: Value, key: String) -> Bool {
        SurpriseMe.saveOption(value, forKey: key, profileID: profileID)
    }

    private func catalogSettingsChanged() {
        guard profileID == ProfileSettings.activeProfileID else { return }
        aiCatalogStore.settingsChanged()
    }

    private func loadKey(for provider: SurpriseMeAIProvider) {
        apiKey = SurpriseMeAIKeyStore.ownKey(for: provider, profileScope: profileScope)
    }
}
