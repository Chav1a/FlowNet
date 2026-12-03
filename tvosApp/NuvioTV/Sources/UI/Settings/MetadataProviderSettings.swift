import SwiftUI

struct TmdbOptionsSheet: View {
    let accentColor: Color
    let profileID: String?

    private var credentialStore: UserDefaults { ProfileSettings.store(for: profileID) }
    private var credentialScope: String { profileID ?? "default" }

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.tmdbEnabled) private var tmdbEnabled = false
    @State private var tmdbApiKey = ""
    @AppStorage(SettingsKey.tmdbLanguage) private var tmdbLanguage = "en"
    @AppStorage(SettingsKey.tmdbFollowAppLanguage) private var tmdbFollowAppLanguage = true
    @AppStorage(SettingsKey.tmdbUseTrailers) private var tmdbUseTrailers = true
    @AppStorage(SettingsKey.tmdbUseArtwork) private var tmdbUseArtwork = true
    @AppStorage(SettingsKey.tmdbUseBasicInfo) private var tmdbUseBasicInfo = true
    @AppStorage(SettingsKey.tmdbUseDetails) private var tmdbUseDetails = true
    @AppStorage(SettingsKey.tmdbUseCredits) private var tmdbUseCredits = true
    @AppStorage(SettingsKey.tmdbUseProductions) private var tmdbUseProductions = true
    @AppStorage(SettingsKey.tmdbUseNetworks) private var tmdbUseNetworks = true
    @AppStorage(SettingsKey.tmdbUseEpisodes) private var tmdbUseEpisodes = true
    @AppStorage(SettingsKey.tmdbUseSeasonPosters) private var tmdbUseSeasonPosters = true
    @AppStorage(SettingsKey.tmdbUseMoreLikeThis) private var tmdbUseMoreLikeThis = true
    @AppStorage(SettingsKey.tmdbUseCollections) private var tmdbUseCollections = true
    @AppStorage(SettingsKey.tmdbApplyToHome) private var tmdbApplyToHome = false

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("TMDB")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)

                        Text(L10n.string("settings_tmdb_setup_hint", fallback: "Set up TMDB, then choose the metadata features to use."))
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.white.opacity(0.62))
                    }

                    SettingsGroup(
                        title: L10n.string("settings_tmdb_setup_title", fallback: "TMDB Setup"),
                        subtitle: L10n.string("settings_tmdb_setup_subtitle", fallback: "Create an API key at themoviedb.org/settings/api")
                    ) {
                        SettingsNativeTextFieldRow(
                            title: L10n.string("settings_tmdb_api_key", fallback: "TMDB API Key"),
                            subtitle: L10n.string("flownet_settings_tmdb_api_key_subtitle", fallback: "Paste the key from TMDB. Stored in this profile on this Apple TV."),
                            placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                            text: $tmdbApiKey,
                            isSecure: true,
                            onCommit: {
                                normalizeTmdbApiKey()
                            }
                        )

                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_enable", fallback: "Enable TMDB"),
                            subtitle: L10n.string("settings_tmdb_enable_subtitle", fallback: "Use TMDB to enrich add-on metadata"),
                            isOn: $tmdbEnabled,
                            accentColor: accentColor,
                            isAvailable: tmdbHasApiKey
                        )
                    }

                    SettingsGroup(
                        title: L10n.string("settings_tmdb_section_localization", fallback: "Localization"),
                        subtitle: L10n.string(
                            "settings_tmdb_preferred_language_description",
                            fallback: "TMDB metadata language for titles, descriptions, and enabled fields"
                        )
                    ) {
                        SettingsChoiceRow(
                            title: L10n.string("settings_tmdb_preferred_language", fallback: "Language"),
                            subtitle: L10n.string(
                                "tmdb_language_subtitle",
                                fallback: "TMDB metadata language for titles and descriptions"
                            ),
                            selection: tmdbLanguageSelection,
                            options: tmdbLanguageOptions,
                            accentColor: accentColor
                        )
                        .opacity(tmdbHasApiKey ? 1 : 0.46)
                        .disabled(!tmdbHasApiKey)
                    }

                    SettingsGroup(
                        title: L10n.string("settings_tmdb_section_modules", fallback: "Modules"),
                        subtitle: L10n.string(
                            "settings_tmdb_modules_description",
                            fallback: "Choose which TMDB features are used"
                        )
                    ) {
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_home_enrichment", fallback: "Home Screen Enrichment"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_home_enrichment_description",
                                fallback: "Apply TMDB metadata translations and artwork to Home catalogs"
                            ),
                            isOn: $tmdbApplyToHome,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_trailers", fallback: "Trailers"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_trailers_description",
                                fallback: "Trailer candidates from TMDB videos"
                            ),
                            isOn: $tmdbUseTrailers,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_artwork", fallback: "Artwork"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_artwork_description",
                                fallback: "Artwork images from TMDB"
                            ),
                            isOn: $tmdbUseArtwork,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_basic_info", fallback: "Basic Info"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_basic_info_description",
                                fallback: "Description, genres, and rating from TMDB"
                            ),
                            isOn: $tmdbUseBasicInfo,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_details", fallback: "Details"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_details_description",
                                fallback: "Runtime, status, country, and language from TMDB"
                            ),
                            isOn: $tmdbUseDetails,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_credits", fallback: "Credits"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_credits_description",
                                fallback: "Cast, director, and writer from TMDB"
                            ),
                            isOn: $tmdbUseCredits,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_production_companies", fallback: "Productions"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_production_companies_description",
                                fallback: "Production companies from TMDB"
                            ),
                            isOn: $tmdbUseProductions,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_networks", fallback: "Networks"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_networks_description",
                                fallback: "Networks with logos from TMDB"
                            ),
                            isOn: $tmdbUseNetworks,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_episodes", fallback: "Episodes"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_episodes_description",
                                fallback: "Episode titles, overviews, thumbnails, and runtime from TMDB"
                            ),
                            isOn: $tmdbUseEpisodes,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_season_posters", fallback: "Season Posters"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_season_posters_description",
                                fallback: "Use TMDB season posters for series"
                            ),
                            isOn: $tmdbUseSeasonPosters,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_more_like_this", fallback: "More Like This"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_more_like_this_description",
                                fallback: "TMDB recommendations on the details page"
                            ),
                            isOn: $tmdbUseMoreLikeThis,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                        SettingsToggleRow(
                            title: L10n.string("settings_tmdb_module_collections", fallback: "Collections"),
                            subtitle: L10n.string(
                                "settings_tmdb_module_collections_description",
                                fallback: "TMDB movie collections in release order"
                            ),
                            isOn: $tmdbUseCollections,
                            accentColor: accentColor,
                            isAvailable: tmdbControlsEnabled
                        )
                    }
                }
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
            .focusSection()
        }
        .onAppear(perform: loadTmdbApiKey)
        .onReceive(NotificationCenter.default.publisher(for: ProviderCredentialStore.changedNotification).receive(on: RunLoop.main)) { _ in
            loadTmdbApiKey()
        }
        .onExitCommand { dismiss() }
    }

    private var tmdbLanguageOptions: [String] {
        let manualLanguages = AppLanguage.pickerLanguages
            .filter { $0 != .system }
            .map(\.nativeDisplayName)
        return [automaticTmdbLanguageLabel] + manualLanguages
    }

    private var tmdbHasApiKey: Bool {
        !tmdbApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var tmdbControlsEnabled: Bool {
        tmdbEnabled && tmdbHasApiKey
    }

    private func normalizeTmdbApiKey() {
        guard profileID == ProfileSettings.activeProfileID else { return }
        let normalized = tmdbApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ProviderCredentialStore.set(
            normalized.isEmpty ? nil : normalized,
            forKey: SettingsKey.tmdbApiKey,
            in: credentialStore,
            profileScope: credentialScope
        ) else {
            tmdbApiKey = ProviderCredentialStore.string(
                forKey: SettingsKey.tmdbApiKey,
                in: credentialStore,
                profileScope: credentialScope
            ) ?? ""
            return
        }
        tmdbApiKey = normalized
        if normalized.isEmpty {
            tmdbEnabled = false
        }
    }

    private func loadTmdbApiKey() {
        guard profileID == ProfileSettings.activeProfileID else { return }
        tmdbApiKey = ProviderCredentialStore.string(
            forKey: SettingsKey.tmdbApiKey,
            in: credentialStore,
            profileScope: credentialScope
        ) ?? ""
    }

    private var tmdbLanguageSelection: Binding<String> {
        Binding(
            get: {
                if TmdbMetadataLanguage.followsApp(in: ProfileSettings.current) {
                    return automaticTmdbLanguageLabel
                }
                let language = AppLanguage.fromStored(tmdbLanguage)
                return (language == .system ? AppLanguage.english : language).nativeDisplayName
            },
            set: { displayName in
                if displayName == automaticTmdbLanguageLabel {
                    tmdbFollowAppLanguage = true
                    return
                }
                let language = AppLanguage.pickerLanguages.first {
                    $0 != .system && $0.nativeDisplayName == displayName
                } ?? .english
                tmdbLanguage = language.tag
                tmdbFollowAppLanguage = false
            }
        )
    }

    private var automaticTmdbLanguageLabel: String {
        L10n.string("tvos_settings_option_auto", fallback: "Auto") + " — "
            + L10n.string("appearance_language", fallback: "App Language")
    }
}

private struct RatingProviderRowItem: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let isAddon: Bool
    var isEnabled: Bool
}

private struct RatingProviderOrderRow: View {
    let item: RatingProviderRowItem
    let accentColor: Color
    let canToggle: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onToggle: () -> Void
    let onMove: (Bool) -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onToggle) {
                SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(item.isEnabled ? .white : .white.opacity(0.46))
                            .lineLimit(1)
                        Text(item.subtitle)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white.opacity(item.isEnabled ? 0.56 : 0.36))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 20)

                    Text(item.isEnabled ? L10n.string("settings_fusion_badge_url_active", fallback: "Active") : L10n.string("tvos_settings_disabled", fallback: "Disabled"))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(item.isEnabled ? accentColor : .white.opacity(0.35))
                        .lineLimit(1)
                }
            }
            .buttonStyle(PosterCardButtonStyle())
            .disabled(!canToggle)
            .focused($isFocused)
            .focusEffectDisabledIfAvailable()
            .entryLockable()

            AddonReorderButton(systemImage: "chevron.up", disabled: !canMoveUp) { onMove(true) }
            AddonReorderButton(systemImage: "chevron.down", disabled: !canMoveDown) { onMove(false) }
        }
    }
}

struct MdbListOptionsSheet: View {
    let accentColor: Color
    let profileID: String?

    private var credentialStore: UserDefaults { ProfileSettings.store(for: profileID) }
    private var credentialScope: String { profileID ?? "default" }

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.mdbListEnabled) private var mdbListEnabled = false
    @State private var mdbListApiKey = ""
    @AppStorage(SettingsKey.mdbListUseImdb) private var mdbListUseImdb = true
    @AppStorage(SettingsKey.mdbListUseTmdb) private var mdbListUseTmdb = true
    @AppStorage(SettingsKey.mdbListUseTomatoes) private var mdbListUseTomatoes = true
    @AppStorage(SettingsKey.mdbListUseMetacritic) private var mdbListUseMetacritic = true
    @AppStorage(SettingsKey.mdbListUseTrakt) private var mdbListUseTrakt = true
    @AppStorage(SettingsKey.mdbListUseLetterboxd) private var mdbListUseLetterboxd = true
    @AppStorage(SettingsKey.mdbListUseAudience) private var mdbListUseAudience = true
    @AppStorage(SettingsKey.mdbListUseMyAnimeList) private var mdbListUseMyAnimeList = true
    @AppStorage(SettingsKey.mdbListUseTvdb) private var mdbListUseTvdb = true
    @State private var addonRatingSources: [AddonRatingSourceSummary] = []
    @State private var ratingProviderRows: [RatingProviderRowItem] = []

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.string("settings_mdblist_title", fallback: "MDBList"))
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)

                        Text(L10n.string(
                            "settings_mdblist_header_subtitle",
                            fallback: "Set up MDBList, then choose the rating badges to show."
                        ))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.62))
                    }

                    SettingsGroup(
                        title: L10n.string("settings_mdblist_setup_title", fallback: "MDBList Setup"),
                        subtitle: L10n.string("settings_mdblist_setup_subtitle", fallback: "Create a free API key at mdblist.com/preferences")
                    ) {
                        SettingsNativeTextFieldRow(
                            title: L10n.string("settings_mdblist_api_key", fallback: "MDBList API Key"),
                            subtitle: L10n.string("flownet_settings_mdblist_api_key_subtitle", fallback: "Optional with a connected account. Stored in this profile on this Apple TV."),
                            placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                            text: $mdbListApiKey,
                            isSecure: true,
                            onCommit: {
                                normalizeMdbListApiKey()
                            }
                        )

                        SettingsToggleRow(
                            title: L10n.string("settings_mdblist_enable_ratings", fallback: "Enable MDBList Ratings"),
                            subtitle: L10n.string("settings_mdblist_enable_ratings_subtitle", fallback: "Show ratings from IMDb, TMDB, Rotten Tomatoes, and more"),
                            isOn: $mdbListEnabled,
                            accentColor: accentColor,
                            isAvailable: mdbListHasCredential
                        )
                    }

                    SettingsGroup(
                        title: L10n.string("settings_mdblist_rating_providers_title", fallback: "Rating Providers & Order"),
                        subtitle: L10n.string("settings_mdblist_rating_providers_order_subtitle", fallback: "Reorder and choose rating badges shown on Details and episodes")
                    ) {
                        if ratingProviderRows.isEmpty {
                            SettingsInfoRow(title: L10n.string("tvos_settings_no_ratings", fallback: "No rating providers found"), value: "")
                        } else {
                            ForEach(Array(ratingProviderRows.enumerated()), id: \.element.id) { index, item in
                                RatingProviderOrderRow(
                                    item: item,
                                    accentColor: accentColor,
                                    canToggle: item.isAddon || item.id == AniListMetaBuilder.ratingSource || item.id == AniListMetaBuilder.kitsuRatingSource ? true : mdbListControlsEnabled,
                                    canMoveUp: index > 0,
                                    canMoveDown: index < ratingProviderRows.count - 1,
                                    onToggle: { toggleProvider(item) },
                                    onMove: { up in moveProvider(index, up: up) }
                                )
                            }
                        }
                    }

                    if !addonRatingSources.isEmpty {
                        SettingsGroup(
                            title: L10n.string("settings_addon_rating_custom_icons_title", fallback: "Add-on Custom Icons"),
                            subtitle: L10n.string("settings_addon_rating_custom_icons_subtitle", fallback: "Optional image URL overrides for add-on badges")
                        ) {
                            ForEach($addonRatingSources) { $source in
                                SettingsNativeTextFieldRow(
                                    title: L10n.format("settings_addon_rating_custom_icon_format", fallback: "%@ Custom Icon URL", source.name),
                                    subtitle: L10n.format("settings_addon_rating_provider_from", fallback: "%@ (from %@)", source.name, source.addonName),
                                    placeholder: source.manifestIcon ?? L10n.string("debrid_not_set", fallback: "Not set"),
                                    text: Binding(
                                        get: { source.userIconOverride ?? "" },
                                        set: { newValue in
                                            AddonRatingsService.setIconOverride(for: source.source, urlString: newValue)
                                            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                                            source = AddonRatingSourceSummary(
                                                source: source.source,
                                                name: source.name,
                                                addonName: source.addonName,
                                                manifestIcon: source.manifestIcon,
                                                userIconOverride: trimmed.isEmpty ? nil : trimmed,
                                                max: source.max,
                                                isEnabled: source.isEnabled,
                                                episodes: source.episodes
                                            )
                                        }
                                    )
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
            .focusSection()
        }
        .onAppear {
            loadMdbListApiKey()
            buildRatingProviderRows()
        }
        .onReceive(NotificationCenter.default.publisher(for: ProviderCredentialStore.changedNotification).receive(on: RunLoop.main)) { _ in
            loadMdbListApiKey()
        }
        .task {
            addonRatingSources = await AddonRatingsService.availableRatingSources()
            buildRatingProviderRows()
        }
        .onChange(of: mdbListApiKey) { _, _ in
            buildRatingProviderRows()
        }
        .onChange(of: mdbListEnabled) { _, _ in
            buildRatingProviderRows()
        }
        .onExitCommand { dismiss() }
    }

    private func buildRatingProviderRows() {
        let builtInDefs: [(id: String, title: String, subtitle: String, isEnabled: Bool)] = [
            ("imdb", L10n.string("settings_rating_provider_imdb", fallback: "IMDb"), L10n.string("settings_rating_provider_imdb_subtitle", fallback: "IMDb user rating"), mdbListUseImdb),
            ("tmdb", L10n.string("settings_rating_provider_tmdb", fallback: "TMDB"), L10n.string("settings_rating_provider_tmdb_subtitle", fallback: "The Movie Database rating"), mdbListUseTmdb),
            ("tomatoes", L10n.string("settings_rating_provider_rotten_tomatoes", fallback: "Rotten Tomatoes"), L10n.string("settings_rating_provider_rotten_tomatoes_subtitle", fallback: "Tomatometer score"), mdbListUseTomatoes),
            ("metacritic", L10n.string("settings_rating_provider_metacritic", fallback: "Metacritic"), L10n.string("settings_rating_provider_metacritic_subtitle", fallback: "Metacritic score"), mdbListUseMetacritic),
            ("trakt", L10n.string("settings_rating_provider_trakt", fallback: "Trakt"), L10n.string("settings_rating_provider_trakt_subtitle", fallback: "Trakt rating"), mdbListUseTrakt),
            ("letterboxd", L10n.string("settings_rating_provider_letterboxd", fallback: "Letterboxd"), L10n.string("settings_rating_provider_letterboxd_subtitle", fallback: "Letterboxd rating"), mdbListUseLetterboxd),
            ("audience", L10n.string("settings_rating_provider_audience_score", fallback: "Audience Score"), L10n.string("settings_rating_provider_audience_score_subtitle", fallback: "Audience score"), mdbListUseAudience),
            ("myanimelist", L10n.string("settings_rating_provider_myanimelist", fallback: "MyAnimeList"), L10n.string("settings_rating_provider_myanimelist_subtitle", fallback: "MyAnimeList score"), mdbListUseMyAnimeList),
            ("tvdb", L10n.string("settings_rating_provider_tvdb", fallback: "TVDB"), L10n.string("settings_rating_provider_tvdb_subtitle", fallback: "TheTVDB community rating"), mdbListUseTvdb)
        ]

        var items: [RatingProviderRowItem] = builtInDefs.map { def in
            RatingProviderRowItem(
                id: def.id,
                title: def.title,
                subtitle: def.subtitle,
                isAddon: false,
                isEnabled: def.isEnabled
            )
        }

        // AniList's own score (Settings → AniList → AniList Score), switched here like the others
        // but without MDBList; listed whether or not AniList is on.
        items.append(
            RatingProviderRowItem(
                id: AniListMetaBuilder.ratingSource,
                title: "AniList",
                subtitle: L10n.string("settings_rating_provider_anilist_subtitle", fallback: "AniList average score"),
                isAddon: false,
                isEnabled: AddonRatingsService.isSourceEnabled(AniListMetaBuilder.ratingSource)
            )
        )

        // Kitsu's own score (Settings → Kitsu → Kitsu Score), like AniList's.
        items.append(
            RatingProviderRowItem(
                id: AniListMetaBuilder.kitsuRatingSource,
                title: "Kitsu",
                subtitle: L10n.string("settings_rating_provider_kitsu_subtitle", fallback: "Kitsu average score"),
                isAddon: false,
                isEnabled: AddonRatingsService.isSourceEnabled(AniListMetaBuilder.kitsuRatingSource)
            )
        )

        for source in addonRatingSources {
            items.append(
                RatingProviderRowItem(
                    id: source.source.lowercased(),
                    title: source.name,
                    subtitle: L10n.format("settings_addon_rating_provider_from", fallback: "%@ (from %@)", source.name, source.addonName),
                    isAddon: true,
                    isEnabled: source.isEnabled
                )
            )
        }

        ratingProviderRows = AddonRatingsService.sortRatings(items, by: { $0.id }, includesDisabled: true)
    }

    private func toggleProvider(_ item: RatingProviderRowItem) {
        let newEnabled = !item.isEnabled
        if let idx = ratingProviderRows.firstIndex(where: { $0.id == item.id }) {
            ratingProviderRows[idx].isEnabled = newEnabled
        }
        if item.isAddon || item.id == AniListMetaBuilder.ratingSource || item.id == AniListMetaBuilder.kitsuRatingSource {
            AddonRatingsService.setSourceEnabled(item.id, enabled: newEnabled)
            if item.id == AniListMetaBuilder.ratingSource || item.id == AniListMetaBuilder.kitsuRatingSource {
                // Shown rows filter it out; let them redraw.
                NotificationCenter.default.post(name: AddonRatingsService.ratingOrderChangedNotification, object: nil)
            }
            if let idx = addonRatingSources.firstIndex(where: { $0.source.lowercased() == item.id }) {
                addonRatingSources[idx].isEnabled = newEnabled
            }
        } else {
            switch item.id {
            case "imdb": mdbListUseImdb = newEnabled
            case "tmdb": mdbListUseTmdb = newEnabled
            case "tomatoes": mdbListUseTomatoes = newEnabled
            case "metacritic": mdbListUseMetacritic = newEnabled
            case "trakt": mdbListUseTrakt = newEnabled
            case "letterboxd": mdbListUseLetterboxd = newEnabled
            case "audience": mdbListUseAudience = newEnabled
            case "myanimelist": mdbListUseMyAnimeList = newEnabled
            case "tvdb": mdbListUseTvdb = newEnabled
            default: break
            }
        }
    }

    private func moveProvider(_ index: Int, up: Bool) {
        let target = up ? index - 1 : index + 1
        guard ratingProviderRows.indices.contains(index), ratingProviderRows.indices.contains(target) else { return }
        ratingProviderRows.swapAt(index, target)
        AddonRatingsService.setRatingOrder(ratingProviderRows.map(\.id))
    }

    /// A key, or the connected MDBList account: either one can fetch ratings.
    private var mdbListHasCredential: Bool {
        guard profileID == ProfileSettings.activeProfileID, !ProfileRetirement.isRetired(credentialScope) else { return false }
        return !mdbListApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || MdbListRuntimeSession.isAuthenticated(in: credentialStore, profileScope: credentialScope)
    }

    private var mdbListControlsEnabled: Bool {
        mdbListEnabled && mdbListHasCredential
    }

    private func normalizeMdbListApiKey() {
        guard profileID == ProfileSettings.activeProfileID else { return }
        let normalized = mdbListApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ProviderCredentialStore.set(
            normalized.isEmpty ? nil : normalized,
            forKey: SettingsKey.mdbListApiKey,
            in: credentialStore,
            profileScope: credentialScope
        ) else {
            mdbListApiKey = ProviderCredentialStore.string(
                forKey: SettingsKey.mdbListApiKey,
                in: credentialStore,
                profileScope: credentialScope
            ) ?? ""
            return
        }
        mdbListApiKey = normalized
        if !mdbListHasCredential {
            mdbListEnabled = false
        }
    }

    private func loadMdbListApiKey() {
        guard profileID == ProfileSettings.activeProfileID else { return }
        mdbListApiKey = ProviderCredentialStore.string(
            forKey: SettingsKey.mdbListApiKey,
            in: credentialStore,
            profileScope: credentialScope
        ) ?? ""
    }
}
