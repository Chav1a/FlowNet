import SwiftUI

/// Settings → Integrations → Anime Integrations: AniList and MyAnimeList, each in its own window.
struct AnimeIntegrationsSheet: View {
    let accentColor: Color

    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.aniListEnabled) private var aniListEnabled = false
    @AppStorage(SettingsKey.malEnabled) private var malEnabled = false
    @AppStorage(SettingsKey.kitsuEnabled) private var kitsuEnabled = false
    @State private var showingAniList = false
    @State private var showingMAL = false
    @State private var showingKitsu = false

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.string("settings_anime_integrations", fallback: "Anime Integrations"))
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)
                        Text(L10n.string(
                            "settings_anime_integrations_header",
                            fallback: "MyAnimeList's titles open as the AniList titles they map to, so both share details, episodes, streams and the ids add-ons are asked with."
                        ))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.62))
                    }

                    SettingsGroup(
                        title: L10n.string("settings_anime_integrations_services", fallback: "Services"),
                        subtitle: L10n.string("settings_anime_integrations_services_subtitle", fallback: "Open one to set it up")
                    ) {
                        SettingsActionRow(
                            title: "AniList",
                            subtitle: L10n.string("settings_anilist_integration_subtitle", fallback: "Anime catalogs, search and details straight from AniList, with AniList ids for add-ons"),
                            value: status(on: aniListEnabled, name: aniListEnabled ? AniListAccount.login?.viewerName : nil),
                            accentColor: accentColor
                        ) {
                            showingAniList = true
                        }
                        .sheet(isPresented: $showingAniList) {
                            AniListOptionsSheet(accentColor: accentColor)
                                .modifier(ClearPresentationBackgroundIfAvailable())
                        }

                        SettingsActionRow(
                            title: "MyAnimeList",
                            subtitle: L10n.string("settings_mal_integration_subtitle", fallback: "MAL catalogs and lists, MAL scores of series and episodes, watched episodes written to MAL"),
                            value: status(on: malEnabled, name: malEnabled ? MALAccount.login?.userName : nil),
                            accentColor: accentColor
                        ) {
                            showingMAL = true
                        }
                        .sheet(isPresented: $showingMAL) {
                            MALOptionsSheet(accentColor: accentColor)
                                .modifier(ClearPresentationBackgroundIfAvailable())
                        }

                        SettingsActionRow(
                            title: "Kitsu",
                            subtitle: L10n.string("settings_kitsu_integration_subtitle", fallback: "Kitsu catalogs, search and titles, your Kitsu library, watched episodes written to Kitsu"),
                            value: status(on: kitsuEnabled, name: kitsuEnabled ? KitsuAccount.login?.userName : nil),
                            accentColor: accentColor
                        ) {
                            showingKitsu = true
                        }
                        .sheet(isPresented: $showingKitsu) {
                            KitsuOptionsSheet(accentColor: accentColor)
                                .modifier(ClearPresentationBackgroundIfAvailable())
                        }
                    }
                }
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
        }
    }

    private func status(on: Bool, name: String?) -> String {
        guard on else { return L10n.string("tvos_common_off", fallback: "Off") }
        guard let name else { return L10n.string("tvos_common_on", fallback: "On") }
        return L10n.format("settings_anime_on_as", fallback: "On · %@", name)
    }
}

/// Settings → Anime Integrations → Kitsu.
private struct KitsuOptionsSheet: View {
    let accentColor: Color

    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.kitsuEnabled) private var enabled = false
    @AppStorage(SettingsKey.kitsuSearch) private var search = true
    @AppStorage(SettingsKey.kitsuAdult) private var adult = false
    @AppStorage(SettingsKey.kitsuScrobble) private var scrobble = true
    @AppStorage(SettingsKey.kitsuDetailsButton) private var detailsButton = true
    @AppStorage(SettingsKey.kitsuFindInMenu) private var findInMenu = true
    @AppStorage(SettingsKey.kitsuScore) private var kitsuScoreSetting: Bool?
    @AppStorage(SettingsKey.aniListOtherAddons) private var convertsIDs = true
    @AppStorage(SettingsKey.aniListTitleLanguage) private var titleLanguage = AniListSettings.TitleLanguage.romaji.rawValue
    @AppStorage(SettingsKey.aniListSeasonMode) private var seasonMode = AniListSettings.SeasonMode.merged.rawValue
    @AppStorage(SettingsKey.aniListEpisodeDetails) private var episodeDetails = true
    @State private var showingCatalogs = false
    @State private var user = ""
    @State private var password = ""
    @State private var accountName: String? = KitsuAccount.login?.userName
    @State private var loggingIn = false
    @State private var loginMessage: String?
    @State private var titlesStatus = ""
    @State private var serviceStatus = ""
    @State private var testResult: String?
    @State private var testing = false
    @State private var cacheCleared = false

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Kitsu")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)
                        Text(L10n.string(
                            "settings_kitsu_header_subtitle",
                            fallback: "Catalogs, titles and cast from Kitsu's API; search through the Anime Kitsu add-on's title index (Kitsu's own search when it doesn't answer); your library when logged in."
                        ))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.62))
                    }

                    SettingsGroup(
                        title: "Kitsu",
                        subtitle: L10n.string("settings_kitsu_setup_subtitle", fallback: "Asked from this Apple TV, with answers kept for a while")
                    ) {
                        SettingsToggleRow(
                            title: L10n.string("settings_kitsu_enable", fallback: "Enable Kitsu"),
                            subtitle: L10n.string("settings_kitsu_enable_subtitle", fallback: "Kitsu catalogs, search and titles (kitsu:ID)"),
                            isOn: $enabled,
                            accentColor: accentColor
                        )

                        SettingsToggleRow(
                            title: L10n.string("settings_kitsu_score", fallback: "Kitsu Score"),
                            subtitle: L10n.string(
                                "settings_kitsu_score_subtitle",
                                fallback: "Kitsu's average score beside the other ratings, for anime from Cinemeta, AniList and MyAnimeList too. Works with Kitsu off; order it in Rating Providers & Order"
                            ),
                            isOn: Binding(get: { kitsuScoreSetting ?? enabled }, set: { kitsuScoreSetting = $0 }),
                            accentColor: accentColor
                        )
                    }

                    titlesGroup

                    accountGroup

                    statusGroup
                }
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
        }
        .task { await refreshStatus() }
        .onChange(of: enabled) { _, _ in AniListSettings.notifyHomeChanged() }
        .onChange(of: adult) { _, _ in AniListSettings.notifyHomeChanged() }
        .onChange(of: search) { _, _ in AniListSettings.notifyHomeChanged() }
        .sheet(isPresented: $showingCatalogs) {
            AnimeCatalogPickerSheet(
                title: L10n.string("settings_kitsu_catalogs", fallback: "Kitsu Catalogs"),
                subtitle: L10n.string(
                    "settings_anime_catalogs_header",
                    fallback: "Each catalog switched on is a row on Home. Order, rename or hide the rows in Layout."
                ),
                accentColor: accentColor,
                load: { KitsuCatalogs.sections(loggedIn: KitsuAccount.isLoggedIn, adult: KitsuSettings.showsAdult) },
                read: { KitsuCatalogs.chosen() },
                write: { KitsuCatalogs.save($0) }
            )
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }

    // Split out of `body` so the compiler can check each part in time.
    @ViewBuilder
    private var titlesGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_kitsu_section_titles", fallback: "Kitsu Titles"),
            subtitle: L10n.string("settings_kitsu_section_titles_subtitle", fallback: "Kitsu's titles with Kitsu's own data, as AniList's are with AniList's")
        ) {
            SettingsActionRow(
                title: L10n.string("settings_kitsu_catalogs", fallback: "Kitsu Catalogs"),
                subtitle: L10n.string("settings_kitsu_catalogs_subtitle", fallback: "Trending, airing, popular, top rated, seasons, types, genres and your lists as Home rows"),
                value: L10n.format("settings_anime_catalogs_count", fallback: "%d on", KitsuCatalogs.chosen().count),
                accentColor: accentColor
            ) {
                showingCatalogs = true
            }

            SettingsToggleRow(
                title: L10n.string("settings_kitsu_search", fallback: "Search Kitsu"),
                subtitle: L10n.string("settings_kitsu_search_subtitle", fallback: "Anime from Kitsu among the search results"),
                isOn: $search,
                accentColor: accentColor,
                isAvailable: enabled
            )

            SettingsToggleRow(
                title: L10n.string("settings_anilist_convert_ids", fallback: "Convert IDs for Other Add-ons"),
                subtitle: L10n.string(
                    "settings_kitsu_convert_ids_subtitle",
                    fallback: "Add-ons without kitsu ids get anilist:ID:episode, mal:ID:episode, or the IMDb id with TheTVDB's season and episode. Shared with AniList"
                ),
                isOn: $convertsIDs,
                accentColor: accentColor,
                isAvailable: enabled
            )

            SettingsToggleRow(
                title: L10n.string("settings_kitsu_find_in_menu", fallback: "Find on Kitsu"),
                subtitle: L10n.string(
                    "settings_kitsu_find_in_menu_subtitle",
                    fallback: "In a card's long-press menu: an anime from Cinemeta or TMDB, or an AniList or MyAnimeList title, opens as the Kitsu title it maps to"
                ),
                isOn: $findInMenu,
                accentColor: accentColor,
                isAvailable: enabled
            )

            SettingsChoiceRow(
                title: L10n.string("settings_anilist_title_language", fallback: "Title Language"),
                subtitle: L10n.string("settings_mal_shared_subtitle", fallback: "Shared with AniList"),
                selection: labelBinding($titleLanguage, AniListSettings.TitleLanguage.allCases, \.label),
                options: AniListSettings.TitleLanguage.allCases.map(\.label),
                accentColor: accentColor
            )

            SettingsChoiceRow(
                title: L10n.string("settings_anilist_seasons", fallback: "Seasons"),
                subtitle: L10n.string(
                    "settings_kitsu_seasons_subtitle",
                    fallback: "One Title: a series with a tab per Kitsu entry, joined by Kitsu's prequels and sequels. Each Entry: every season on its own. Shared with AniList"
                ),
                selection: labelBinding($seasonMode, AniListSettings.SeasonMode.allCases, \.label),
                options: AniListSettings.SeasonMode.allCases.map(\.label),
                accentColor: accentColor
            )

            SettingsToggleRow(
                title: L10n.string("settings_anilist_episode_details", fallback: "Episode Titles and Pictures"),
                subtitle: L10n.string("settings_kitsu_episode_details_subtitle", fallback: "From api.ani.zip through the AniList entry it maps to. Shared with AniList"),
                isOn: $episodeDetails,
                accentColor: accentColor,
                isAvailable: enabled
            )

            SettingsToggleRow(
                title: L10n.string("settings_anilist_adult", fallback: "Adult Titles"),
                subtitle: L10n.string("settings_kitsu_adult_subtitle", fallback: "Show titles Kitsu rates as adult"),
                isOn: $adult,
                accentColor: accentColor,
                isAvailable: enabled
            )
        }
        .opacity(enabled ? 1 : 0.46)
        .disabled(!enabled)
    }

    @ViewBuilder
    private var accountGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_anilist_section_account", fallback: "Account"),
            subtitle: L10n.string("settings_kitsu_section_account_subtitle", fallback: "Your Kitsu lists on Home, \"+\" in details, and what you watch written to Kitsu")
        ) {
            if let name = accountName {
                SettingsActionRow(
                    title: L10n.format("settings_anilist_logged_in", fallback: "Logged in as %@", name),
                    subtitle: L10n.string("settings_kitsu_logged_in_subtitle", fallback: "Your password isn't kept; the login is renewed by itself"),
                    value: L10n.string("settings_anilist_log_out", fallback: "Log Out"),
                    accentColor: accentColor
                ) {
                    KitsuAccount.logOut()
                    accountName = nil
                }

                SettingsToggleRow(
                    title: L10n.string("settings_kitsu_scrobble", fallback: "Write Watched Episodes"),
                    subtitle: L10n.string("settings_kitsu_scrobble_subtitle", fallback: "Watching, and Completed after the last episode"),
                    isOn: $scrobble,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("settings_kitsu_details_button", fallback: "Kitsu Button in Details"),
                    subtitle: L10n.string("settings_kitsu_details_button_subtitle", fallback: "Your status and score of the title in your Kitsu library"),
                    isOn: $detailsButton,
                    accentColor: accentColor
                )
            } else {
                SettingsTextFieldRow(
                    title: L10n.string("settings_kitsu_user", fallback: "Email or Name"),
                    subtitle: L10n.string("settings_kitsu_user_subtitle", fallback: "Your Kitsu account (kitsu.app)"),
                    placeholder: "name@example.com",
                    text: $user
                )

                SettingsTextFieldRow(
                    title: L10n.string("settings_kitsu_password", fallback: "Password"),
                    subtitle: L10n.string("settings_kitsu_password_subtitle", fallback: "Used once to log in, never kept"),
                    placeholder: "••••••••",
                    text: $password,
                    isSecure: true
                )

                SettingsActionRow(
                    title: L10n.string("settings_kitsu_log_in", fallback: "Log In"),
                    subtitle: loginMessage ?? L10n.string("settings_kitsu_log_in_subtitle", fallback: "Kitsu takes an app's login only with your email and password"),
                    value: loggingIn ? "…" : L10n.string("settings_kitsu_log_in_action", fallback: "Log In"),
                    accentColor: accentColor
                ) {
                    guard !loggingIn, !user.isEmpty, !password.isEmpty else { return }
                    loggingIn = true
                    loginMessage = nil
                    let name = user
                    let secret = password
                    Task {
                        do {
                            let login = try await KitsuAccount.logIn(user: name, password: secret)
                            accountName = login.userName
                            password = ""
                        } catch {
                            loginMessage = error.localizedDescription
                        }
                        loggingIn = false
                    }
                }
            }
        }
        .opacity(enabled ? 1 : 0.46)
        .disabled(!enabled)
    }

    @ViewBuilder
    private var statusGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_anilist_section_status", fallback: "Status"),
            subtitle: L10n.string("settings_kitsu_section_status_subtitle", fallback: "Where Kitsu's titles came from: Kitsu or a saved answer")
        ) {
            SettingsActionRow(
                title: L10n.string("settings_mal_status_titles", fallback: "Last Title or Search"),
                subtitle: titlesStatus,
                value: L10n.string("settings_anilist_status_refresh", fallback: "Refresh"),
                accentColor: accentColor
            ) {
                Task { await refreshStatus() }
            }

            SettingsActionRow(
                title: L10n.string("settings_kitsu_status_service", fallback: "Kitsu"),
                subtitle: serviceStatus,
                value: L10n.string("settings_anilist_status_refresh", fallback: "Refresh"),
                accentColor: accentColor
            ) {
                Task { await refreshStatus() }
            }

            SettingsActionRow(
                title: L10n.string("settings_anilist_test", fallback: "Test Connection"),
                subtitle: testResult ?? L10n.string("settings_kitsu_test_subtitle", fallback: "Search the Anime Kitsu index and Kitsu for Frieren now, past the saved answers"),
                value: testing ? "…" : L10n.string("settings_anilist_test_action", fallback: "Test"),
                accentColor: accentColor
            ) {
                guard !testing else { return }
                testing = true
                Task {
                    testResult = await KitsuSource.testConnection()
                    await refreshStatus()
                    testing = false
                }
            }

            SettingsActionRow(
                title: L10n.string("settings_anilist_clear_cache", fallback: "Clear Saved Answers"),
                subtitle: L10n.string("settings_kitsu_clear_cache_subtitle", fallback: "Ask Kitsu again for everything (AniList's and MAL's saved answers too)"),
                value: cacheCleared ? L10n.string("settings_anilist_cleared", fallback: "Cleared") : L10n.string("settings_anilist_clear", fallback: "Clear"),
                accentColor: accentColor
            ) {
                Task {
                    await AniListService.clearCache()
                    cacheCleared = true
                    AniListSettings.notifyHomeChanged()
                }
            }
        }
        .opacity(enabled ? 1 : 0.46)
    }

    @MainActor
    private func refreshStatus() async {
        titlesStatus = KitsuSettings.isEnabled ? AniListDiagnostics.text(.kitsu) : "Off"
        serviceStatus = await KitsuSource.statusText()
    }

    private func labelBinding<Option: RawRepresentable>(
        _ stored: Binding<String>,
        _ options: [Option],
        _ label: KeyPath<Option, String>
    ) -> Binding<String> where Option.RawValue == String {
        Binding(
            get: { (options.first { $0.rawValue == stored.wrappedValue } ?? options[0])[keyPath: label] },
            set: { newLabel in
                if let option = options.first(where: { $0[keyPath: label] == newLabel }) {
                    stored.wrappedValue = option.rawValue
                }
            })
    }
}

/// Settings → Anime Integrations → MyAnimeList.
private struct MALOptionsSheet: View {
    let accentColor: Color

    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.malEnabled) private var enabled = false
    @AppStorage(SettingsKey.malClientID) private var clientID = ""
    @AppStorage(SettingsKey.malEpisodeRatings) private var episodeRatingsSetting: Bool?
    @AppStorage(SettingsKey.malSeriesScore) private var seriesScoreSetting: Bool?
    @AppStorage(SettingsKey.malReviews) private var reviewsSetting: Bool?
    @AppStorage(SettingsKey.malScrobble) private var scrobble = true
    @AppStorage(SettingsKey.malAdult) private var adult = false
    @AppStorage(SettingsKey.malDetailsButton) private var detailsButton = true
    @AppStorage(SettingsKey.malPlusStatus) private var plusStatus = MALSettings.PlusStatus.planToWatch.rawValue
    @AppStorage(SettingsKey.malTitles) private var malTitles = true
    @AppStorage(SettingsKey.malSearch) private var malSearch = true
    @AppStorage(SettingsKey.aniListOtherAddons) private var convertsIDs = true
    @AppStorage(SettingsKey.malFindInMenu) private var findInMenu = true
    @AppStorage(SettingsKey.aniListTitleLanguage) private var titleLanguage = AniListSettings.TitleLanguage.romaji.rawValue
    @AppStorage(SettingsKey.aniListSeasonMode) private var seasonMode = AniListSettings.SeasonMode.merged.rawValue
    @AppStorage(SettingsKey.aniListEpisodeDetails) private var episodeDetails = true
    @State private var malTitlesStatus = ""
    @State private var malServiceStatus = ""
    @State private var malTestResult: String?
    @State private var malTesting = false
    @State private var malCacheCleared = false
    @State private var accountName: String? = MALAccount.login?.userName
    /// The `state` and PKCE verifier of the QR code's address, so the Apple TV takes only its own login.
    @State private var loginState = UUID().uuidString.replacingOccurrences(of: "-", with: "")
    @State private var verifier = MALAccount.makeVerifier()
    @State private var phoneLogin: AniListLoginServer.State?
    @State private var showingCatalogs = false
    /// Bumped when the Client ID is entered: the field writes it without redrawing this window,
    /// so the QR code showed only after leaving and coming back.
    @State private var clientIDRevision = 0

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("MyAnimeList")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)
                        Text(L10n.string(
                            "settings_mal_header_subtitle",
                            fallback: "Catalogs, search, details and scores from Tenrai, a free API over MyAnimeList (MAL's own API with your Client ID when Tenrai doesn't answer); your lists and what you watch through your own MAL API client."
                        ))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.62))
                    }

                    SettingsGroup(
                        title: "MyAnimeList",
                        subtitle: L10n.string("settings_mal_setup_subtitle", fallback: "Asked from this Apple TV, with answers kept for a while")
                    ) {
                        SettingsToggleRow(
                            title: L10n.string("settings_mal_enable", fallback: "Enable MyAnimeList"),
                            subtitle: L10n.string("settings_mal_enable_subtitle", fallback: "MAL catalogs, lists and scores"),
                            isOn: $enabled,
                            accentColor: accentColor
                        )
                    }

                    malTitlesGroup

                    ratingsGroup

                    homeGroup

                    accountGroup

                    malStatusGroup
                }
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
        }
        .task { await refreshMALStatus() }
        .onChange(of: enabled) { _, _ in AniListSettings.notifyHomeChanged() }
        .onChange(of: adult) { _, _ in AniListSettings.notifyHomeChanged() }
        .onChange(of: malTitles) { _, _ in AniListSettings.notifyHomeChanged() }
        .onChange(of: malSearch) { _, _ in AniListSettings.notifyHomeChanged() }
        .onChange(of: titleLanguage) { _, _ in AniListSettings.notifyHomeChanged() }
        .sheet(isPresented: $showingCatalogs) {
            AnimeCatalogPickerSheet(
                title: L10n.string("settings_mal_catalogs", fallback: "MAL Catalogs"),
                subtitle: L10n.string(
                    "settings_anime_catalogs_header",
                    fallback: "Each catalog switched on is a row on Home. Order, rename or hide the rows in Layout."
                ),
                accentColor: accentColor,
                load: { MALCatalogs.sections(loggedIn: MALAccount.isLoggedIn, adult: MALSettings.showsAdult) },
                read: { MALCatalogs.chosen() },
                write: { MALCatalogs.save($0) }
            )
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }

    // Split out of `body` so the compiler can check each part in time.
    @ViewBuilder
    private var malTitlesGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_mal_section_titles", fallback: "MyAnimeList Titles"),
            subtitle: L10n.string("settings_mal_section_titles_subtitle", fallback: "MAL's titles with MAL's own data, as AniList's are with AniList's")
        ) {
            SettingsToggleRow(
                title: L10n.string("settings_mal_titles", fallback: "MAL Titles"),
                subtitle: L10n.string(
                    "settings_mal_titles_subtitle",
                    fallback: "MAL catalogs and search open MAL's titles (mal:ID): seasons, episodes, cast and recommendations from MyAnimeList; add-ons with the mal prefix are asked with mal:ID:episode. Off: they open as the AniList titles they map to"
                ),
                isOn: $malTitles,
                accentColor: accentColor
            )

            SettingsToggleRow(
                title: L10n.string("settings_mal_search", fallback: "Search MAL"),
                subtitle: L10n.string("settings_mal_search_subtitle", fallback: "Anime from MyAnimeList among the search results"),
                isOn: $malSearch,
                accentColor: accentColor,
                isAvailable: malTitles
            )

            SettingsToggleRow(
                title: L10n.string("settings_mal_find_in_menu", fallback: "Find on MyAnimeList"),
                subtitle: L10n.string(
                    "settings_mal_find_in_menu_subtitle",
                    fallback: "In a card's long-press menu: an anime from Cinemeta or TMDB, or an AniList title, opens as the MyAnimeList title it maps to"
                ),
                isOn: $findInMenu,
                accentColor: accentColor,
                isAvailable: malTitles
            )

            SettingsToggleRow(
                title: L10n.string("settings_anilist_convert_ids", fallback: "Convert IDs for Other Add-ons"),
                subtitle: L10n.string(
                    "settings_mal_convert_ids_subtitle",
                    fallback: "Add-ons without mal ids get anilist:ID:episode, kitsu:ID:episode, or the IMDb id with TheTVDB's season and episode. An episode that can't be placed isn't asked by IMDb. Shared with AniList"
                ),
                isOn: $convertsIDs,
                accentColor: accentColor,
                isAvailable: malTitles
            )

            SettingsHelpText(
                title: L10n.string("settings_mal_ids_title", fallback: "MAL IDs or Converted IDs?"),
                paragraphs: [
                    L10n.string("settings_mal_ids_1", fallback: "**Add-ons that take mal: ids get exactly what you opened.** Every season, part, OVA and movie has its own MAL entry, and episodes are numbered the way MAL numbers them, so nothing has to be guessed."),
                    L10n.string("settings_mal_ids_2", fallback: "**Converted ids are for add-ons that don't know MAL.** They get the AniList entry the MAL entry maps to, then a Kitsu, AniDB, IMDb or TMDB id with season and episode, from the offline tables. That can miss brand-new seasons or number split seasons differently. An episode that can't be placed isn't asked at all rather than asked wrong."),
                    L10n.string("settings_mal_ids_3", fallback: "**Recommended:** prefer add-ons that take mal: or anilist: ids, and keep conversion on for the rest.")
                ]
            )
            .opacity(malTitles ? 1 : 0.46)

            SettingsChoiceRow(
                title: L10n.string("settings_anilist_title_language", fallback: "Title Language"),
                subtitle: L10n.string("settings_mal_shared_subtitle", fallback: "Shared with AniList"),
                selection: malLabelBinding($titleLanguage, AniListSettings.TitleLanguage.allCases, \.label),
                options: AniListSettings.TitleLanguage.allCases.map(\.label),
                accentColor: accentColor
            )
            .opacity(malTitles ? 1 : 0.46)
            .disabled(!malTitles)

            SettingsChoiceRow(
                title: L10n.string("settings_anilist_seasons", fallback: "Seasons"),
                subtitle: L10n.string(
                    "settings_mal_seasons_subtitle",
                    fallback: "One Title: a series with a tab per MAL entry, joined by MAL's prequels and sequels. Each Entry: every season on its own. Shared with AniList"
                ),
                selection: malLabelBinding($seasonMode, AniListSettings.SeasonMode.allCases, \.label),
                options: AniListSettings.SeasonMode.allCases.map(\.label),
                accentColor: accentColor
            )
            .opacity(malTitles ? 1 : 0.46)
            .disabled(!malTitles)

            SettingsToggleRow(
                title: L10n.string("settings_anilist_episode_details", fallback: "Episode Titles and Pictures"),
                subtitle: L10n.string("settings_mal_episode_details_subtitle", fallback: "From api.ani.zip by MAL id, with backgrounds and logos from TheTVDB, TMDB or Metahub. Shared with AniList"),
                isOn: $episodeDetails,
                accentColor: accentColor,
                isAvailable: malTitles
            )
        }
        .opacity(enabled ? 1 : 0.46)
        .disabled(!enabled)
    }

    // Split out of `body` so the compiler can check each part in time.
    @ViewBuilder
    private var malStatusGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_anilist_section_status", fallback: "Status"),
            subtitle: L10n.string("settings_mal_section_status_subtitle", fallback: "Where MAL's titles came from: Tenrai, a saved answer or MAL's own API")
        ) {
            SettingsActionRow(
                title: L10n.string("settings_mal_status_titles", fallback: "Last Title or Search"),
                subtitle: malTitlesStatus,
                value: L10n.string("settings_anilist_status_refresh", fallback: "Refresh"),
                accentColor: accentColor
            ) {
                Task { await refreshMALStatus() }
            }

            SettingsActionRow(
                title: L10n.string("settings_mal_status_service", fallback: "Tenrai and MAL API"),
                subtitle: malServiceStatus,
                value: L10n.string("settings_anilist_status_refresh", fallback: "Refresh"),
                accentColor: accentColor
            ) {
                Task { await refreshMALStatus() }
            }

            SettingsActionRow(
                title: L10n.string("settings_anilist_test", fallback: "Test Connection"),
                subtitle: malTestResult ?? L10n.string("settings_mal_test_subtitle", fallback: "Search Tenrai and MAL's own API for Frieren now, past the saved answers"),
                value: malTesting ? "…" : L10n.string("settings_anilist_test_action", fallback: "Test"),
                accentColor: accentColor
            ) {
                guard !malTesting else { return }
                malTesting = true
                Task {
                    malTestResult = await MALSource.testConnection()
                    await refreshMALStatus()
                    malTesting = false
                }
            }

            SettingsActionRow(
                title: L10n.string("settings_anilist_clear_cache", fallback: "Clear Saved Answers"),
                subtitle: L10n.string("settings_mal_clear_cache_subtitle", fallback: "Ask Tenrai again for everything (AniList's saved answers too)"),
                value: malCacheCleared ? L10n.string("settings_anilist_cleared", fallback: "Cleared") : L10n.string("settings_anilist_clear", fallback: "Clear"),
                accentColor: accentColor
            ) {
                Task {
                    await AniListService.clearCache()
                    malCacheCleared = true
                    AniListSettings.notifyHomeChanged()
                }
            }
        }
        .opacity(enabled ? 1 : 0.46)
    }

    @MainActor
    private func refreshMALStatus() async {
        malTitlesStatus = MALSettings.isEnabled ? AniListDiagnostics.text(.mal) : "Off"
        malServiceStatus = await MALSource.statusText()
    }

    private func malLabelBinding<Option: RawRepresentable>(
        _ stored: Binding<String>,
        _ options: [Option],
        _ label: KeyPath<Option, String>
    ) -> Binding<String> where Option.RawValue == String {
        Binding(
            get: { (options.first { $0.rawValue == stored.wrappedValue } ?? options[0])[keyPath: label] },
            set: { newLabel in
                if let option = options.first(where: { $0[keyPath: label] == newLabel }) {
                    stored.wrappedValue = option.rawValue
                }
            })
    }

    @ViewBuilder
    private var ratingsGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_mal_section_ratings", fallback: "Ratings"),
            subtitle: L10n.string("settings_mal_section_ratings_subtitle", fallback: "Shown where the MyAnimeList rating is on (Rating Providers & Order)")
        ) {
            SettingsToggleRow(
                title: L10n.string("settings_mal_series_score", fallback: "Series Score from MAL"),
                subtitle: L10n.string(
                    "settings_mal_series_score_subtitle",
                    fallback: "MAL's score straight from MAL instead of MDBList's copy (MDBList's when MAL has none). Works with MyAnimeList off"
                ),
                isOn: Binding(get: { seriesScoreSetting ?? enabled }, set: { seriesScoreSetting = $0 }),
                accentColor: accentColor
            )

            SettingsToggleRow(
                title: L10n.string("settings_mal_episode_ratings", fallback: "MAL Episode Ratings"),
                subtitle: L10n.string(
                    "settings_mal_episode_ratings_subtitle",
                    fallback: "Each episode's MyAnimeList score (1–5) on episode cards, for AniList anime and anime from Cinemeta. Works with MyAnimeList off"
                ),
                isOn: Binding(get: { episodeRatingsSetting ?? enabled }, set: { episodeRatingsSetting = $0 }),
                accentColor: accentColor
            )

            SettingsToggleRow(
                title: L10n.string("settings_mal_reviews", fallback: "MAL Reviews"),
                subtitle: L10n.string(
                    "settings_mal_reviews_subtitle",
                    fallback: "MAL's reviews in an anime's details, whichever catalog it is from (AniList, MAL, Kitsu, Cinemeta). Works with MAL off"
                ),
                isOn: Binding(get: { reviewsSetting ?? enabled }, set: { reviewsSetting = $0 }),
                accentColor: accentColor
            )
        }
    }

    @ViewBuilder
    private var homeGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_mal_section_home", fallback: "Home"),
            subtitle: L10n.string("settings_anilist_section_discover_subtitle", fallback: "Order or hide each AniList row in Layout")
        ) {
            SettingsActionRow(
                title: L10n.string("settings_mal_catalogs", fallback: "MAL Catalogs"),
                subtitle: L10n.string(
                    "settings_mal_catalogs_subtitle",
                    fallback: "Top lists, seasons, airing days, genres, themes, studios, sources, dubs, streaming services and your lists"
                ),
                value: L10n.format("settings_anime_catalogs_count", fallback: "%d on", MALCatalogs.chosen().count),
                accentColor: accentColor
            ) {
                showingCatalogs = true
            }

            SettingsToggleRow(
                title: L10n.string("settings_anilist_adult", fallback: "Adult Titles"),
                subtitle: L10n.string("settings_mal_adult_subtitle", fallback: "Show titles MAL rates as adult"),
                isOn: $adult,
                accentColor: accentColor,
                isAvailable: enabled
            )
        }
        .opacity(enabled ? 1 : 0.46)
        .disabled(!enabled)
    }

    @ViewBuilder
    private var accountGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_anilist_section_account", fallback: "Account"),
            subtitle: L10n.string("settings_mal_section_account_subtitle", fallback: "Your MAL lists on Home, \"+\" in details, and what you watch written to MAL")
        ) {
            if let name = accountName {
                SettingsActionRow(
                    title: L10n.format("settings_anilist_logged_in", fallback: "Logged in as %@", name),
                    subtitle: L10n.string("settings_mal_logged_in_subtitle", fallback: "Renewed by itself; after a month unused, log in again"),
                    value: L10n.string("settings_anilist_log_out", fallback: "Log Out"),
                    accentColor: accentColor
                ) {
                    MALAccount.logOut()
                    accountName = nil
                    loginState = UUID().uuidString.replacingOccurrences(of: "-", with: "")
                    verifier = MALAccount.makeVerifier()
                }

                SettingsToggleRow(
                    title: L10n.string("settings_anilist_scrobble", fallback: "Write Watched Episodes"),
                    subtitle: L10n.string("settings_mal_scrobble_subtitle", fallback: "After an episode is watched to the end, or marked in details. Progress only goes forward"),
                    isOn: $scrobble,
                    accentColor: accentColor
                )

                SettingsChoiceRow(
                    title: L10n.string("settings_mal_plus_status", fallback: "\"+\" in Details Adds as"),
                    subtitle: L10n.string("settings_mal_plus_status_subtitle", fallback: "What the library \"+\" writes to your MAL list; taken off again only while it is still that"),
                    selection: Binding(
                        get: { (MALSettings.PlusStatus(rawValue: plusStatus) ?? .planToWatch).label },
                        set: { label in
                            if let found = MALSettings.PlusStatus.allCases.first(where: { $0.label == label }) {
                                plusStatus = found.rawValue
                            }
                        }
                    ),
                    options: MALSettings.PlusStatus.allCases.map(\.label),
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("settings_mal_details_button", fallback: "MAL Button in Details"),
                    subtitle: L10n.string("settings_mal_details_button_subtitle", fallback: "Your MAL status beside Play: change it, score or remove the title"),
                    isOn: $detailsButton,
                    accentColor: accentColor
                )
            } else {
                SettingsHelpText(
                    title: L10n.string("settings_mal_why_title", fallback: "Why Log In?"),
                    paragraphs: [
                        L10n.string("settings_mal_why_1", fallback: "**Without logging in:** MAL catalogs on Home (top lists, seasons, airing days, genres, themes, studios, dubs, streaming services…) and MAL scores of series and episodes, from Tenrai, with no account or key needed."),
                        L10n.string("settings_mal_why_2", fallback: "**Logged in, you also get:** your MAL lists as Home rows (Watching, Completed, On-Hold, Dropped, Plan to Watch); watched episodes written to your MAL by themselves, progress only forward; \"+\" in details adding to your list; the MAL button in details (status, score, remove)."),
                        L10n.string("settings_mal_why_3", fallback: "**Good to know:** the account is free. The login stays on this Apple TV for this profile and renews itself; after a month without using FlowNet you log in again. FlowNet writes to your MAL only when you finish an episode, mark one, press \"+\" or use the MAL button.")
                    ]
                )

                SettingsHelpText(
                    title: L10n.string("settings_mal_howto_title", fallback: "How to Log In"),
                    paragraphs: [
                        L10n.string("settings_mal_howto_1", fallback: "1. Create a free account at **myanimelist.net/register.php**."),
                        L10n.string("settings_mal_howto_2", fallback: "2. Open **myanimelist.net/apiconfig** → *Create ID*: App Type **other**, **App Redirect URL** = the address shown below, Homepage URL anything (e.g. github.com/Chav1a/FlowNet), Non-Commercial, Hobbyist."),
                        L10n.string("settings_mal_howto_3", fallback: "3. Copy the **Client ID** into the field below."),
                        L10n.string("settings_mal_howto_4", fallback: "4. Scan the QR code with your phone on the same Wi-Fi, log in to MAL and tap *Allow*.")
                    ]
                )

                SettingsTextFieldRow(
                    title: L10n.string("settings_anilist_client_id", fallback: "Client ID"),
                    subtitle: L10n.string(
                        "settings_mal_client_id_subtitle",
                        fallback: "myanimelist.net/apiconfig → Create ID, App Type \"other\", with the App Redirect URL below"
                    ),
                    placeholder: "0123456789abcdef",
                    text: $clientID,
                    onCommit: { clientIDRevision &+= 1 }
                )
                .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
                    let stored = MALSettings.clientID
                    if stored != clientID.trimmingCharacters(in: .whitespacesAndNewlines) || clientIDRevision == 0 {
                        clientIDRevision &+= 1
                    }
                }

                SettingsInfoRow(
                    title: L10n.string("settings_mal_redirect", fallback: "App Redirect URL"),
                    value: redirect?.absoluteString ?? L10n.string("settings_anilist_redirect_none", fallback: "Connect this Apple TV to your home network")
                )

                let _ = clientIDRevision
                if let redirect, !currentClientID.isEmpty,
                   let url = MALAccount.authorizeURL(
                       clientID: currentClientID,
                       verifier: verifier, state: loginState, redirect: redirect
                   ) {
                    SettingsQRCodeCard(
                        title: L10n.string("settings_mal_allow_phone", fallback: "Scan, then Allow: this Apple TV logs in by itself"),
                        link: url.absoluteString
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .task(id: currentClientID) { await runPhoneLogin(redirect: redirect) }

                    SettingsInfoRow(
                        title: L10n.string("settings_anilist_phone_login", fallback: "From Your Phone"),
                        value: phoneLoginText,
                        isDiagnostic: true
                    )
                }
            }
        }
        .opacity(enabled ? 1 : 0.46)
        .disabled(!enabled)
    }

    private var redirect: URL? {
        AniListLoginServer.redirectURL(path: AniListLoginServer.malPath)
    }

    /// The Client ID as typed, else as stored for this profile.
    private var currentClientID: String {
        let typed = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? MALSettings.clientID : typed
    }

    private var phoneLoginText: String {
        switch phoneLogin {
        case nil:
            return L10n.string("settings_anilist_phone_starting", fallback: "Starting…")
        case .stopped?:
            return L10n.string("settings_anilist_phone_stopped", fallback: "Stopped after ten minutes. Open this page again to log in from your phone")
        case .waiting?:
            return L10n.string("settings_anilist_phone_waiting", fallback: "Waiting for your phone, on the same Wi-Fi as this Apple TV")
        case .loggingIn?:
            return L10n.string("settings_anilist_phone_logging_in", fallback: "Logging in…")
        case .loggedIn(let name)?:
            return L10n.format("settings_anilist_logged_in", fallback: "Logged in as %@", name)
        case .failed(let message)?:
            return message
        }
    }

    private func runPhoneLogin(redirect: URL) async {
        phoneLogin = nil
        let session = UUID()
        let verifier = self.verifier
        let client = currentClientID
        AniListLoginServer.shared.start(
            session: session,
            expectedState: loginState,
            exchange: { code in
                try await MALAccount.logIn(code: code, verifier: verifier, redirect: redirect, clientID: client)
            }
        ) { state in
            Task { @MainActor in
                phoneLogin = state
                if case .loggedIn(let name) = state {
                    accountName = name
                }
            }
        }
        try? await Task.sleep(nanoseconds: UInt64(AniListLoginServer.lifetime * 1_000_000_000))
        AniListLoginServer.shared.stop(session: session)
    }
}

/// The catalog window of AniList Catalogs and MAL Catalogs: each catalog a switch; "…" rows open
/// a longer list loaded when asked.
private struct AnimeCatalogPickerSheet: View {
    let title: String
    let subtitle: String
    let accentColor: Color
    let load: @Sendable () async -> [AnimeCatalogSection]
    let read: () -> [AnimeCatalogChoice]
    let write: ([AnimeCatalogChoice]) -> Void

    private struct MoreItem: Identifiable {
        let more: AnimeCatalogMore
        var id: String { more.title }
    }

    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @State private var sections: [AnimeCatalogSection]?
    @State private var chosen: [AnimeCatalogChoice] = []
    @State private var opened: MoreItem?

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title)
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)
                        Text(subtitle)
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.white.opacity(0.62))
                    }

                    if let sections {
                        ForEach(sections) { section in
                            SettingsGroup(title: section.title, subtitle: section.subtitle ?? "") {
                                ForEach(section.choices) { choice in
                                    SettingsToggleRow(
                                        title: choice.title,
                                        subtitle: "",
                                        isOn: binding(for: choice),
                                        accentColor: accentColor
                                    )
                                }
                                if let more = section.more {
                                    SettingsActionRow(
                                        title: more.title,
                                        subtitle: more.subtitle,
                                        value: L10n.string("settings_open", fallback: "Open"),
                                        accentColor: accentColor
                                    ) {
                                        opened = MoreItem(more: more)
                                    }
                                }
                            }
                        }
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    }
                }
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
        }
        .task {
            chosen = read()
            let loaded = await load()
            sections = loaded
        }
        .sheet(item: $opened, onDismiss: { chosen = read() }) { item in
            AnimeCatalogPickerSheet(
                title: item.more.title.replacingOccurrences(of: "…", with: ""),
                subtitle: item.more.subtitle,
                accentColor: accentColor,
                load: item.more.load,
                read: read,
                write: write
            )
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }

    private func binding(for choice: AnimeCatalogChoice) -> Binding<Bool> {
        Binding(
            get: { chosen.contains { $0.id == choice.id } },
            set: { _ in
                chosen = AnimeCatalogSelection.toggled(choice, in: read())
                write(chosen)
            }
        )
    }
}

/// Settings → Integrations → AniList.
private struct AniListOptionsSheet: View {
    let accentColor: Color

    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.aniListEnabled) private var enabled = false
    @AppStorage(SettingsKey.aniListTitleLanguage) private var titleLanguage = AniListSettings.TitleLanguage.romaji.rawValue
    @AppStorage(SettingsKey.aniListSeasonMode) private var seasonMode = AniListSettings.SeasonMode.merged.rawValue
    @AppStorage(SettingsKey.aniListHomeRows) private var homeRows = true
    @AppStorage(SettingsKey.aniListSearch) private var search = true
    @AppStorage(SettingsKey.aniListFindInMenu) private var findInMenu = true
    @AppStorage(SettingsKey.aniListHideCinemetaDuplicates) private var hideCinemetaDuplicates = false
    @AppStorage(SettingsKey.aniListEpisodeDetails) private var episodeDetails = true
    @AppStorage(SettingsKey.malEnabled) private var malEnabled = false
    @AppStorage(SettingsKey.aniListDetailsButton) private var detailsButton = true
    @AppStorage(SettingsKey.aniListScore) private var aniListScoreSetting: Bool?
    @AppStorage(SettingsKey.aniListReviews) private var aniListReviewsSetting: Bool?
    @AppStorage(SettingsKey.aniListPlusStatus) private var plusStatus = AniListSettings.PlusStatus.planning.rawValue
    @State private var showingCatalogs = false
    @AppStorage(SettingsKey.aniListAdult) private var adult = false
    @AppStorage(SettingsKey.aniListClientID) private var clientID = ""
    @AppStorage(SettingsKey.aniListScrobble) private var scrobble = true
    @AppStorage(SettingsKey.aniListScrobbleCinemeta) private var scrobbleCinemeta = true
    @AppStorage(SettingsKey.aniListListRows) private var listRows = true
    @AppStorage(SettingsKey.aniListOtherAddons) private var otherAddons = true
    @State private var offlineStatusText = ""
    @State private var updatingOffline = false
    @State private var cacheCleared = false
    @State private var statusText = ""
    @State private var homeStatusText = ""
    @State private var searchStatusText = ""
    @State private var reviewsStatusText = ""
    @State private var accountStatusText = ""
    @State private var accountName: String?
    @State private var tokenDraft = ""
    @State private var loginMessage: String?
    @State private var loggingIn = false
    /// The `state` the QR code's address carries, so the Apple TV takes only its own login.
    @State private var phoneLoginState = UUID().uuidString.replacingOccurrences(of: "-", with: "")
    @State private var phoneLogin: AniListLoginServer.State?
    @State private var testResult: String?
    @State private var testing = false

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("AniList")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)

                        Text(L10n.string(
                            "settings_anilist_header_subtitle",
                            fallback: "Anime from AniList keep their AniList ids, so add-ons with the anilist prefix are asked with anilist:ID:episode, numbered as on AniList. No API key is needed."
                        ))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.62))
                    }

                    SettingsGroup(
                        title: L10n.string("settings_anilist_setup_title", fallback: "AniList"),
                        subtitle: L10n.string("settings_anilist_setup_subtitle", fallback: "Asked from this Apple TV, with answers kept for a while")
                    ) {
                        SettingsToggleRow(
                            title: L10n.string("settings_anilist_enable", fallback: "Enable AniList"),
                            subtitle: L10n.string("settings_anilist_enable_subtitle", fallback: "Catalogs, search and details of anime from AniList"),
                            isOn: $enabled,
                            accentColor: accentColor
                        )

                        SettingsToggleRow(
                            title: L10n.string("settings_anilist_score", fallback: "AniList Score"),
                            subtitle: L10n.string(
                                "settings_anilist_score_subtitle",
                                fallback: "AniList's average score beside the other ratings, for anime from Cinemeta too. Works with AniList off; order it in Rating Providers & Order"
                            ),
                            isOn: Binding(get: { aniListScoreSetting ?? enabled }, set: { aniListScoreSetting = $0 }),
                            accentColor: accentColor
                        )

                        SettingsToggleRow(
                            title: L10n.string("settings_anilist_reviews", fallback: "AniList Reviews"),
                            subtitle: L10n.string(
                                "settings_anilist_reviews_subtitle",
                                fallback: "AniList's reviews in an anime's details, whichever catalog it is from (AniList, MAL, Kitsu, Cinemeta). Works with AniList off"
                            ),
                            isOn: Binding(get: { aniListReviewsSetting ?? enabled }, set: { aniListReviewsSetting = $0 }),
                            accentColor: accentColor
                        )

                        SettingsToggleRow(
                            title: L10n.string("settings_anilist_convert_ids", fallback: "Convert IDs for Other Add-ons"),
                            subtitle: L10n.string(
                                "settings_anilist_other_addons_subtitle",
                                fallback: "Add-ons without anilist ids get kitsu:ID:episode, or the IMDb id with TheTVDB's season and episode. An episode that can't be placed isn't asked by IMDb"
                            ),
                            isOn: $otherAddons,
                            accentColor: accentColor,
                            isAvailable: enabled || malEnabled
                        )

                        SettingsHelpText(
                            title: L10n.string("settings_anilist_ids_title", fallback: "AniList IDs or Converted IDs?"),
                            paragraphs: [
                                L10n.string("settings_anilist_ids_1", fallback: "**Add-ons that take anilist: ids get exactly what you opened.** Every season, part, OVA and movie has its own AniList entry, and episodes are numbered the way AniList numbers them, so nothing has to be guessed."),
                                L10n.string("settings_anilist_ids_2", fallback: "**AniList is the fastest and the widest.** New anime are usually on AniList within hours of their announcement, before IMDb, TheTVDB, TMDB or Kitsu. It also lists ONAs, shorts, specials, donghua and music videos that the others often don't have."),
                                L10n.string("settings_anilist_ids_3", fallback: "**Converted ids are for add-ons that don't know AniList.** They get a Kitsu, MAL, AniDB, IMDb or TMDB id with season and episode, from the offline tables. That can miss brand-new seasons or number split seasons differently. An episode that can't be placed isn't asked at all rather than asked wrong."),
                                L10n.string("settings_anilist_ids_4", fallback: "**Recommended:** prefer add-ons that take anilist: ids, and keep conversion on for the rest.")
                            ]
                        )
                    }

                    titlesGroup

                    homeSearchGroup

                    addonsGroup

                    accountGroup

                    statusGroup

                    savedAnswersGroup
                }
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
        }
        .task { await refreshStatus() }
        .onChange(of: enabled) { _, _ in
            AniListSettings.notifyHomeChanged()
            Task { await refreshStatus() }
        }
        .onChange(of: homeRows) { _, _ in AniListSettings.notifyHomeChanged() }
        .onChange(of: search) { _, _ in AniListSettings.notifyHomeChanged() }
        .onChange(of: hideCinemetaDuplicates) { _, _ in AniListSettings.notifyHomeChanged() }
        .onChange(of: titleLanguage) { _, _ in AniListSettings.notifyHomeChanged() }
        .onChange(of: adult) { _, _ in AniListSettings.notifyHomeChanged() }
        .onChange(of: listRows) { _, _ in AniListSettings.notifyHomeChanged() }
        .sheet(isPresented: $showingCatalogs) {
            AnimeCatalogPickerSheet(
                title: L10n.string("settings_anilist_catalogs", fallback: "AniList Catalogs"),
                subtitle: L10n.string(
                    "settings_anime_catalogs_header",
                    fallback: "Each catalog switched on is a row on Home. Order, rename or hide the rows in Layout."
                ),
                accentColor: accentColor,
                load: {
                    AniListCatalogs.sections(loggedIn: AniListAccount.isLoggedIn, adult: AniListSettings.showsAdult)
                },
                read: { AniListCatalogs.chosen() },
                write: { AniListCatalogs.save($0) }
            )
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }

    // Split out of `body` so the compiler can check each part in time.
    @ViewBuilder
    private var titlesGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_anilist_section_titles", fallback: "Titles"),
            subtitle: L10n.string("settings_anilist_section_titles_subtitle", fallback: "How AniList titles are named and grouped")
        ) {
            SettingsChoiceRow(
                title: L10n.string("settings_anilist_title_language", fallback: "Title Language"),
                subtitle: L10n.string("settings_anilist_title_language_subtitle", fallback: "Romaji, English or the original Japanese title"),
                selection: labelBinding($titleLanguage, AniListSettings.TitleLanguage.allCases, \.label),
                options: AniListSettings.TitleLanguage.allCases.map(\.label),
                accentColor: accentColor
            )
            .opacity(enabled ? 1 : 0.46)
            .disabled(!enabled)

            SettingsChoiceRow(
                title: L10n.string("settings_anilist_seasons", fallback: "Seasons"),
                subtitle: L10n.string(
                    "settings_anilist_seasons_subtitle",
                    fallback: "One Title: a series with a tab per AniList entry. Each Entry: every season on its own, as on AniList. Progress is kept per choice."
                ),
                selection: labelBinding($seasonMode, AniListSettings.SeasonMode.allCases, \.label),
                options: AniListSettings.SeasonMode.allCases.map(\.label),
                accentColor: accentColor
            )
            .opacity(enabled ? 1 : 0.46)
            .disabled(!enabled)

            SettingsToggleRow(
                title: L10n.string("settings_anilist_episode_details", fallback: "Episode Titles and Pictures"),
                subtitle: L10n.string("settings_anilist_episode_details_subtitle", fallback: "From api.ani.zip, where AniList has none, with backgrounds and logos from TheTVDB, TMDB or Metahub"),
                isOn: $episodeDetails,
                accentColor: accentColor,
                isAvailable: enabled
            )

            SettingsToggleRow(
                title: L10n.string("settings_anilist_adult", fallback: "Adult Titles"),
                subtitle: L10n.string("settings_anilist_adult_subtitle", fallback: "Show titles AniList marks as adult"),
                isOn: $adult,
                accentColor: accentColor,
                isAvailable: enabled
            )
        }
    }

    // Split out of `body` so the compiler can check each part in time.
    @ViewBuilder
    private var homeSearchGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_anilist_section_discover", fallback: "Home and Search"),
            subtitle: L10n.string("settings_anilist_section_discover_subtitle", fallback: "Order or hide each AniList row in Layout")
        ) {
            SettingsActionRow(
                title: L10n.string("settings_anilist_catalogs", fallback: "AniList Catalogs"),
                subtitle: L10n.string(
                    "settings_anilist_catalogs_subtitle",
                    fallback: "Which AniList catalogs are on Home: overviews, formats, genres, tags, countries, sources, studios and your lists"
                ),
                value: L10n.format("settings_anime_catalogs_count", fallback: "%d on", AniListCatalogs.chosen().count),
                accentColor: accentColor
            ) {
                showingCatalogs = true
            }
            .opacity(enabled ? 1 : 0.46)
            .disabled(!enabled)

            SettingsToggleRow(
                title: L10n.string("settings_anilist_search", fallback: "Search AniList"),
                subtitle: L10n.string("settings_anilist_search_subtitle", fallback: "Anime from AniList among the search results"),
                isOn: $search,
                accentColor: accentColor,
                isAvailable: enabled
            )

            SettingsToggleRow(
                title: L10n.string("settings_anilist_hide_duplicates", fallback: "Hide Cinemeta Duplicates"),
                subtitle: L10n.string("settings_anilist_hide_duplicates_subtitle", fallback: "Leave out Cinemeta's copy of an anime that AniList found too"),
                isOn: $hideCinemetaDuplicates,
                accentColor: accentColor,
                isAvailable: enabled && search
            )

            SettingsToggleRow(
                title: L10n.string("settings_anilist_find_in_menu", fallback: "Find on AniList"),
                subtitle: L10n.string(
                    "settings_anilist_find_in_menu_subtitle",
                    fallback: "In a card's long-press menu: an anime from Cinemeta or TMDB, or a MyAnimeList title, opens as the AniList title it maps to"
                ),
                isOn: $findInMenu,
                accentColor: accentColor,
                isAvailable: enabled
            )
        }
    }

    // Split out of `body` so the compiler can check each part in time.
    @ViewBuilder
    private var addonsGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_anilist_section_addons", fallback: "Add-ons and Offline Tables"),
            subtitle: L10n.string("settings_anilist_section_addons_subtitle", fallback: "Which ids add-ons are asked by, converted on this Apple TV")
        ) {
            SettingsActionRow(
                title: L10n.string("settings_anilist_offline_tables", fallback: "Offline Tables"),
                subtitle: offlineStatusText.isEmpty
                    ? L10n.string("settings_anilist_offline_tables_subtitle", fallback: "Fribb's anime-lists and anibridge from GitHub, weekly: ids, seasons and episodes without asking online")
                    : offlineStatusText,
                value: updatingOffline ? "…" : L10n.string("settings_anilist_offline_update", fallback: "Update"),
                accentColor: accentColor
            ) {
                updateOfflineTables()
            }
            .disabled(!enabled)
        }
        .opacity(enabled ? 1 : 0.46)
    }

    private func updateOfflineTables() {
        guard !updatingOffline else { return }
        updatingOffline = true
        offlineStatusText = L10n.string("settings_anilist_offline_downloading", fallback: "Downloading…")
        Task { @MainActor in
            await AniListOfflineMaps.shared.refreshNow()
            offlineStatusText = await AniListOfflineMaps.shared.statusText()
            updatingOffline = false
        }
    }

    // Split out of `body` so the compiler can check each part in time.
    @ViewBuilder
    private var accountGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_anilist_section_account", fallback: "Account"),
            subtitle: L10n.string("settings_anilist_section_account_subtitle", fallback: "Your AniList lists on Home, and what you watch written to them")
        ) {
            if let accountName {
                loggedInRows(name: accountName)
            } else {
                loginRows
            }
        }
        .opacity(enabled ? 1 : 0.46)
        .disabled(!enabled)
    }

    @ViewBuilder
    private func loggedInRows(name: String) -> some View {
        SettingsActionRow(
            title: L10n.format("settings_anilist_logged_in", fallback: "Logged in as %@", name),
            subtitle: L10n.string("settings_anilist_logged_in_subtitle", fallback: "The token lasts a year; log in again when AniList stops taking it"),
            value: L10n.string("settings_anilist_log_out", fallback: "Log Out"),
            accentColor: accentColor
        ) {
            AniListAccount.logOut()
            accountName = nil
            Task { await refreshStatus() }
        }

        SettingsToggleRow(
            title: L10n.string("settings_anilist_scrobble", fallback: "Write Watched Episodes"),
            subtitle: L10n.string("settings_anilist_scrobble_subtitle", fallback: "After an episode is watched to the end, or marked in details. Progress only goes forward"),
            isOn: $scrobble,
            accentColor: accentColor
        )

        SettingsToggleRow(
            title: L10n.string("settings_anilist_scrobble_cinemeta", fallback: "Also Anime from Cinemeta"),
            subtitle: L10n.string("settings_anilist_scrobble_cinemeta_subtitle", fallback: "Found on AniList by TMDB/IMDb id and air date, never by name"),
            isOn: $scrobbleCinemeta,
            accentColor: accentColor,
            isAvailable: scrobble
        )

        SettingsChoiceRow(
            title: L10n.string("settings_anilist_plus_status", fallback: "\"+\" in Details Adds as"),
            subtitle: L10n.string("settings_anilist_plus_status_subtitle", fallback: "What the library \"+\" writes to your AniList list; taken off again only while it is still that"),
            selection: labelBinding($plusStatus, AniListSettings.PlusStatus.allCases, \.label),
            options: AniListSettings.PlusStatus.allCases.map(\.label),
            accentColor: accentColor
        )

        SettingsToggleRow(
            title: L10n.string("settings_anilist_details_button", fallback: "AniList Button in Details"),
            subtitle: L10n.string("settings_anilist_details_button_subtitle", fallback: "Your list status beside Play: change it, score, favourite or remove the title"),
            isOn: $detailsButton,
            accentColor: accentColor
        )
    }

    @ViewBuilder
    private var loginRows: some View {
        SettingsHelpText(
            title: L10n.string("settings_anilist_why_title", fallback: "Why Log In?"),
            paragraphs: [
                L10n.string("settings_anilist_why_1", fallback: "**Without logging in:** AniList catalogs on Home (trending, seasons, genres, tags, studios…), search, details with episodes and AniList scores, the calendar's AniList anime, and streams from add-ons by anilist: ids or converted ids. All of it works with AniList on, no account needed."),
                L10n.string("settings_anilist_why_2", fallback: "**Logged in, you also get:** your lists as Home rows (Watching, Planning, Completed, Favourites, custom lists…); watched episodes written to your AniList by themselves, progress only forward; \"+\" in details adding to your list; the AniList button in details (status, score, favourite); the calendar following your lists, with premieres from Planning."),
                L10n.string("settings_anilist_why_3", fallback: "**Good to know:** the account is free and setting it up takes a few minutes. The login stays on this Apple TV for this profile. FlowNet writes to your AniList only when you finish an episode, mark one, press \"+\" or use the AniList button.")
            ]
        )

        SettingsHelpText(
            title: L10n.string("settings_anilist_howto_title", fallback: "How to Log In"),
            paragraphs: [
                L10n.string("settings_anilist_howto_1", fallback: "1. Create a free account at **anilist.co/signup**."),
                L10n.string("settings_anilist_howto_2", fallback: "2. Open **anilist.co/settings/developer** → *Create New Client*. Name it e.g. \"FlowNet\" and set **Redirect URL** to the address shown below."),
                L10n.string("settings_anilist_howto_3", fallback: "3. Copy the **Client ID** into the field below."),
                L10n.string("settings_anilist_howto_4", fallback: "4. Scan the QR code with your phone on the same Wi-Fi, log in to AniList and tap *Authorize*. This Apple TV logs in by itself.")
            ]
        )

        SettingsTextFieldRow(
            title: L10n.string("settings_anilist_client_id", fallback: "Client ID"),
            subtitle: L10n.string(
                "settings_anilist_client_id_subtitle_phone",
                fallback: "anilist.co → Settings → Developer → Create New Client, with the Redirect URL below"
            ),
            placeholder: "12345",
            text: $clientID
        )

        SettingsInfoRow(
            title: L10n.string("settings_anilist_redirect", fallback: "Redirect URL"),
            value: phoneRedirect ?? L10n.string("settings_anilist_redirect_none", fallback: "Connect this Apple TV to your home network")
        )

        if let previous = AniListAccount.lastLoginRedirect, let phoneRedirect, previous != phoneRedirect {
            SettingsInfoRow(
                title: L10n.string("settings_anilist_redirect_changed", fallback: "Address Changed"),
                value: L10n.format(
                    "settings_anilist_redirect_changed_value",
                    fallback: "It was %@ at the last login: update the Redirect URL of your AniList client",
                    previous
                ),
                isDiagnostic: true
            )
        }

        if let url = AniListAccount.authorizeURL(clientID: clientID, state: phoneLoginState) {
            SettingsQRCodeCard(
                title: L10n.string("settings_anilist_allow_phone", fallback: "Scan, then Authorize: this Apple TV logs in by itself"),
                link: url.absoluteString
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .task(id: clientID) { await runPhoneLogin() }

            SettingsInfoRow(
                title: L10n.string("settings_anilist_phone_login", fallback: "From Your Phone"),
                value: phoneLoginText,
                isDiagnostic: true
            )

            SettingsNativeTextFieldRow(
                title: L10n.string("settings_anilist_token_paste", fallback: "Or Paste the Token"),
                subtitle: L10n.string(
                    "settings_anilist_token_paste_subtitle",
                    fallback: "From a client whose Redirect URL is https://anilist.co/api/v2/oauth/pin. The number after the dots is its length: about 1,000"
                ),
                placeholder: L10n.string("settings_anilist_token_placeholder", fallback: "Paste token"),
                text: $tokenDraft,
                hidesText: true,
                status: loginMessage,
                onCommit: logIn
            )

            SettingsActionRow(
                title: L10n.string("settings_anilist_log_in", fallback: "Log In"),
                subtitle: loginMessage ?? L10n.string("settings_anilist_log_in_subtitle", fallback: "Checks the token with AniList and keeps it on this Apple TV, for this profile"),
                value: loggingIn ? "…" : L10n.string("settings_anilist_log_in", fallback: "Log In"),
                accentColor: accentColor
            ) {
                logIn()
            }
        }
    }

    /// This Apple TV's Redirect URL in the home network.
    private var phoneRedirect: String? {
        AniListLoginServer.redirectURL()?.absoluteString
    }

    private var phoneLoginText: String {
        switch phoneLogin {
        case nil:
            return L10n.string("settings_anilist_phone_starting", fallback: "Starting…")
        case .stopped?:
            return L10n.string("settings_anilist_phone_stopped", fallback: "Stopped after ten minutes. Open this page again to log in from your phone")
        case .waiting?:
            return L10n.string("settings_anilist_phone_waiting", fallback: "Waiting for your phone, on the same Wi-Fi as this Apple TV")
        case .loggingIn?:
            return L10n.string("settings_anilist_phone_logging_in", fallback: "Logging in…")
        case .loggedIn(let name)?:
            return L10n.format("settings_anilist_logged_in", fallback: "Logged in as %@", name)
        case .failed(let message)?:
            return message
        }
    }

    /// Listens for the phone while the QR code is on screen, ten minutes at most.
    private func runPhoneLogin() async {
        phoneLogin = nil
        let redirect = phoneRedirect
        let session = UUID()
        AniListLoginServer.shared.start(session: session, expectedState: phoneLoginState) { state in
            Task { @MainActor in
                phoneLogin = state
                if case .loggedIn(let name) = state {
                    AniListAccount.lastLoginRedirect = redirect
                    accountName = name
                    tokenDraft = ""
                    loginMessage = nil
                    await refreshStatus()
                }
            }
        }
        try? await Task.sleep(nanoseconds: UInt64(AniListLoginServer.lifetime * 1_000_000_000))
        AniListLoginServer.shared.stop(session: session)
    }

    // Split out of `body` so the compiler can check each part in time.
    @ViewBuilder
    private var statusGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_anilist_section_status", fallback: "Status"),
            subtitle: L10n.string("settings_anilist_section_status_subtitle", fallback: "The last answer from AniList, and what Home and Search last did with it")
        ) {
            SettingsActionRow(
                title: L10n.string("settings_anilist_status", fallback: "AniList"),
                subtitle: statusText,
                value: L10n.string("settings_anilist_status_refresh", fallback: "Refresh"),
                accentColor: accentColor
            ) {
                Task { await refreshStatus() }
            }

            SettingsActionRow(
                title: L10n.string("settings_anilist_status_home", fallback: "Home Rows"),
                subtitle: homeStatusText,
                value: L10n.string("settings_anilist_status_refresh", fallback: "Refresh"),
                accentColor: accentColor
            ) {
                Task { await refreshStatus() }
            }

            SettingsActionRow(
                title: L10n.string("settings_anilist_status_search", fallback: "Search"),
                subtitle: searchStatusText,
                value: L10n.string("settings_anilist_status_refresh", fallback: "Refresh"),
                accentColor: accentColor
            ) {
                Task { await refreshStatus() }
            }

            SettingsActionRow(
                title: L10n.string("settings_anilist_status_reviews", fallback: "Reviews"),
                subtitle: reviewsStatusText,
                value: L10n.string("settings_anilist_status_refresh", fallback: "Refresh"),
                accentColor: accentColor
            ) {
                Task { await refreshStatus() }
            }

            SettingsActionRow(
                title: L10n.string("settings_anilist_status_account", fallback: "Your List"),
                subtitle: accountStatusText,
                value: L10n.string("settings_anilist_status_refresh", fallback: "Refresh"),
                accentColor: accentColor
            ) {
                Task { await refreshStatus() }
            }

            SettingsActionRow(
                title: L10n.string("settings_anilist_test", fallback: "Test Connection"),
                subtitle: testResult ?? L10n.string("settings_anilist_test_subtitle", fallback: "Search AniList for Frieren now, past the saved answers"),
                value: testing ? "…" : L10n.string("settings_anilist_test_action", fallback: "Test"),
                accentColor: accentColor
            ) {
                guard !testing else { return }
                testing = true
                Task {
                    testResult = await AniListService.testConnection()
                    await refreshStatus()
                    testing = false
                }
            }
        }
    }

    // Split out of `body` so the compiler can check each part in time.
    @ViewBuilder
    private var savedAnswersGroup: some View {
        SettingsGroup(
            title: L10n.string("settings_anilist_section_cache", fallback: "Saved Answers"),
            subtitle: L10n.string("settings_anilist_section_cache_subtitle", fallback: "Rows keep 6 hours, airing titles an hour, finished ones a week")
        ) {
            SettingsActionRow(
                title: L10n.string("settings_anilist_clear_cache", fallback: "Clear Saved Answers"),
                subtitle: L10n.string("settings_anilist_clear_cache_subtitle", fallback: "Ask AniList again for everything. Done by itself after each app update"),
                value: cacheCleared ? L10n.string("settings_anilist_cleared", fallback: "Cleared") : L10n.string("settings_anilist_clear", fallback: "Clear"),
                accentColor: accentColor
            ) {
                Task {
                    await AniListService.clearCache()
                    cacheCleared = true
                    AniListSettings.notifyHomeChanged()
                }
            }
        }
    }

    @MainActor
    private func refreshStatus() async {
        statusText = await AniListService.statusText()
        homeStatusText = AniListService.homeStatusText()
        searchStatusText = AniListService.searchStatusText()
        reviewsStatusText = AniListDiagnostics.text(.reviews)
        accountStatusText = AniListSettings.isEnabled ? AniListDiagnostics.text(.account) : "Off"
        accountName = AniListAccount.login?.viewerName
        if AniListSettings.isEnabled, !updatingOffline {
            offlineStatusText = await AniListOfflineMaps.shared.statusText()
        }
    }

    private func logIn() {
        guard !loggingIn else { return }
        loggingIn = true
        loginMessage = nil
        let pasted = tokenDraft
        Task { @MainActor in
            do {
                let login = try await AniListAccount.logIn(pasted: pasted)
                tokenDraft = ""
                loginMessage = nil
                accountName = login.viewerName
            } catch {
                loginMessage = error.localizedDescription
            }
            loggingIn = false
            await refreshStatus()
        }
    }

    private func labelBinding<Option: RawRepresentable>(
        _ stored: Binding<String>,
        _ options: [Option],
        _ label: KeyPath<Option, String>
    ) -> Binding<String> where Option.RawValue == String {
        Binding(
            get: { (options.first { $0.rawValue == stored.wrappedValue } ?? options[0])[keyPath: label] },
            set: { newLabel in
                if let option = options.first(where: { $0[keyPath: label] == newLabel }) {
                    stored.wrappedValue = option.rawValue
                }
            }
        )
    }
}
