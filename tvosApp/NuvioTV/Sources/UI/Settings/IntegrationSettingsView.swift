import SwiftUI

/// Fork (FlowNet TV): Integrations is a compact overview with Usenet first. Usenet, Tracking,
/// Metadata Providers and Media Servers open their unchanged groups in a submenu, as Add-ons and
/// Plugins do. Each pane shows only its own groups. The Debrid, P2P BitTorrent and AIOStreams
/// groups are removed with those integrations. See FORK.md.
private enum IntegrationsPane {
    case overview, usenet, tracking, metadata, mediaServers
}

struct IntegrationSettingsView: View {
    let accentColor: Color
    private let profileStore: UserDefaults

    @StateObject private var traktViewModel: TraktSettingsViewModel
    @StateObject private var simklViewModel: SimklSettingsViewModel
    @StateObject private var mdbListViewModel: MdbListSettingsViewModel
    @StateObject private var wetrakrViewModel: WeTrakrSettingsViewModel
    @AppStorage private var traktClientID: String
    @AppStorage private var traktClientSecret: String
    @AppStorage private var traktRedirectURI: String
    @AppStorage private var simklClientID: String
    @AppStorage private var wetrakrClientID: String
    @AppStorage private var wetrakrClientSecret: String
    @AppStorage private var nuvioSyncScrobbleEnabled: Bool
    @AppStorage private var watchProgressSource: TraktWatchProgressSource
    @State private var traktClientIDDraft: String
    @State private var traktClientSecretDraft: String
    @State private var traktRedirectURIDraft: String
    @State private var simklClientIDDraft: String
    @State private var wetrakrClientIDDraft: String
    @State private var wetrakrClientSecretDraft: String
    @AppStorage(SettingsKey.tmdbEnabled) private var tmdbEnabled = false
    @State private var tmdbApiKey = ""
    @AppStorage(SettingsKey.mdbListEnabled) private var mdbListEnabled = false
    @State private var mdbListApiKey = ""
    @AppStorage(SettingsKey.aiSubtitlesEnabled) private var aiSubtitlesEnabled = false
    @State private var showingTraktLogin = false
    @State private var showingTraktSettings = false
    @State private var showingSimklLogin = false
    @State private var showingSimklSettings = false
    @State private var showingMdbListLogin = false
    @State private var showingMdbListSettings = false
    @State private var showingWeTrakrLogin = false
    @State private var showingWeTrakrSettings = false
    @State private var showingTmdbOptions = false
    @State private var showingAniListOptions = false
    @AppStorage(SettingsKey.malEnabled) private var malEnabledSetting = false
    @AppStorage(SettingsKey.aniListEnabled) private var aniListEnabled = false
    @State private var showingMdbListOptions = false
    @State private var showingAISubtitleOptions = false
    @State private var showingSurpriseMeOptions = false
    @State private var showingTrackingAddons = false
    @AppStorage(SettingsKey.showSurpriseMeTab) private var showSurpriseMeTab = false
    @State private var showingAddonsSettings = false
    @State private var showingPluginsSettings = false
    @State private var pluginSummaryCount = 0
    @State private var addonSummaryCount = 0
    @State private var addonSummarySyncedAddons: [SyncedAddon]? = nil
    @State private var didAppearOnce = false
    // Fork (FlowNet TV): the submenus of the Usenet-first Integrations page, and the Usenet card's status.
    @State private var showingUsenetSettings = false
    @State private var showingTrackingSettings = false
    @State private var showingMetadataSettings = false
    @State private var showingMediaServerSettings = false
    @State private var usenetServerCount = 0
    @State private var newznabIndexersOn = false

    init(accentColor: Color, profileID: String?) {
        self.accentColor = accentColor
        let profileStore = ProfileSettings.store(for: profileID)
        self.profileStore = profileStore
        _watchProgressSource = AppStorage(
            wrappedValue: TraktDefaults.watchProgressSource,
            SettingsKey.traktWatchProgressSource,
            store: profileStore
        )
        let storedTraktRedirectURI = TraktConfig.redirectURI(in: profileStore)
        let trimmedProfileID = profileID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let profileScope = trimmedProfileID.isEmpty ? "default" : trimmedProfileID
        let storedTraktClientID = TraktConfig.clientID(in: profileStore)
        let storedTraktClientSecret = TraktConfig.clientSecret(in: profileStore)
        let storedSimklClientID = profileStore.string(forKey: SettingsKey.simklClientID) ?? ""
        let storedWeTrakrClientID = profileStore.string(forKey: SettingsKey.wetrakrClientID) ?? ""
        let storedWeTrakrClientSecret = profileStore.string(forKey: SettingsKey.wetrakrClientSecret) ?? ""
        _traktViewModel = StateObject(
            wrappedValue: TraktSettingsViewModel(store: profileStore)
        )
        _simklViewModel = StateObject(
            wrappedValue: SimklSettingsViewModel(store: profileStore, profileScope: profileScope)
        )
        _mdbListViewModel = StateObject(
            wrappedValue: MdbListSettingsViewModel(store: profileStore, profileScope: profileScope)
        )
        _wetrakrViewModel = StateObject(
            wrappedValue: WeTrakrSettingsViewModel(store: profileStore, profileScope: profileScope)
        )
        _traktClientID = AppStorage(
            wrappedValue: storedTraktClientID,
            SettingsKey.traktClientID,
            store: profileStore
        )
        _traktClientSecret = AppStorage(
            wrappedValue: storedTraktClientSecret,
            SettingsKey.traktClientSecret,
            store: profileStore
        )
        _traktRedirectURI = AppStorage(
            wrappedValue: storedTraktRedirectURI,
            SettingsKey.traktRedirectURI,
            store: profileStore
        )
        _simklClientID = AppStorage(
            wrappedValue: "",
            SettingsKey.simklClientID,
            store: profileStore
        )
        _wetrakrClientID = AppStorage(
            wrappedValue: "",
            SettingsKey.wetrakrClientID,
            store: profileStore
        )
        _wetrakrClientSecret = AppStorage(
            wrappedValue: "",
            SettingsKey.wetrakrClientSecret,
            store: profileStore
        )
        _traktClientIDDraft = State(initialValue: storedTraktClientID)
        _traktClientSecretDraft = State(initialValue: storedTraktClientSecret)
        _traktRedirectURIDraft = State(initialValue: storedTraktRedirectURI)
        _simklClientIDDraft = State(initialValue: storedSimklClientID)
        _wetrakrClientIDDraft = State(initialValue: storedWeTrakrClientID)
        _wetrakrClientSecretDraft = State(initialValue: storedWeTrakrClientSecret)
        _nuvioSyncScrobbleEnabled = AppStorage(
            wrappedValue: false,
            SettingsKey.nuvioSyncScrobbleEnabled,
            store: profileStore
        )
    }

    // Fork (FlowNet TV): `body` shows the `.overview` pane; the submenus show the others. Upstream's
    // groups below are unchanged and keep their indentation, wrapped in `if pane == …`. See FORK.md.
    @ViewBuilder
    private func integrationsPane(_ pane: IntegrationsPane) -> some View {
        LazyVStack(alignment: .leading, spacing: 22) {
            if pane == .overview {
            SettingsFeatureSummaryCard(
                featureName: L10n.string("usenet_group_title", fallback: "Usenet"),
                status: settingsCountSummary(usenetServerCount, singular: "server configured", plural: "servers configured")
                    + (newznabIndexersOn ? " · " + L10n.string("flownet_newznab_indexers_on", fallback: "Newznab Indexers on") : ""),
                actionSubtitle: L10n.string("usenet_group_subtitle", fallback: "Stream NZB sources on this Apple TV with your own Usenet provider"),
                accentColor: accentColor,
                isEntryAnchor: true
            ) {
                showingUsenetSettings = true
            }

            SettingsFeatureSummaryCard(
                featureName: L10n.string("tvos_settings_add_ons", fallback: "Add-ons"),
                status: settingsCountSummary(addonSummaryCount, singular: "add-on configured", plural: "add-ons configured"),
                actionSubtitle: L10n.string("tvos_settings_addons_open_subtitle", fallback: "Manage Stremio-compatible catalogs, streams, and subtitles"),
                accentColor: accentColor
            ) {
                showingAddonsSettings = true
            }

            SettingsFeatureSummaryCard(
                featureName: L10n.string("tvos_settings_plugins", fallback: "Plugins"),
                status: settingsCountSummary(pluginSummaryCount, singular: "repository added", plural: "repositories added"),
                actionSubtitle: L10n.string(
                    "tvos_settings_plugins_open_subtitle",
                    fallback: "JavaScript providers that run on this Apple TV, added from a manifest link"
                ),
                accentColor: accentColor
            ) {
                showingPluginsSettings = true
            }
            .onAppear { pluginSummaryCount = PluginStore.shared.repositories.count }

            SettingsFeatureSummaryCard(
                featureName: L10n.string("flownet_integrations_tracking", fallback: "Tracking"),
                status: L10n.format(
                    "flownet_integrations_tracking_status",
                    fallback: "Continue Watching: %@",
                    watchProgressSource.label
                ),
                actionSubtitle: L10n.string(
                    "flownet_integrations_tracking_subtitle",
                    fallback: "Watch progress, Continue Watching, Trakt, Simkl, MDBList, WeTrakr and tracking add-ons"
                ),
                accentColor: accentColor
            ) {
                showingTrackingSettings = true
            }

            SettingsFeatureSummaryCard(
                featureName: L10n.string("tvos_integrations_metadata", fallback: "Metadata Providers"),
                status: metadataProvidersStatus,
                actionSubtitle: L10n.string(
                    "tvos_integrations_metadata_subtitle",
                    fallback: "Optional API keys for richer metadata and rating badges"
                ),
                accentColor: accentColor
            ) {
                showingMetadataSettings = true
            }

            SettingsFeatureSummaryCard(
                featureName: L10n.string("flownet_integrations_media_servers", fallback: "Media Servers"),
                status: "Plex · Jellyfin · SMB",
                actionSubtitle: L10n.string(
                    "flownet_integrations_media_servers_subtitle",
                    fallback: "Your own Plex, Jellyfin and SMB servers"
                ),
                accentColor: accentColor
            ) {
                showingMediaServerSettings = true
            }
            }

            if pane == .tracking {
            SettingsGroup(
                title: L10n.string("tvos_settings_watch_progress_title", fallback: "Continue Watching & Scrobbling"),
                subtitle: L10n.string(
                    "tvos_settings_watch_progress_subtitle",
                    fallback: "Choose which service drives Continue Watching on Home, and manage multi-service scrobbling"
                )
            ) {
                SettingsChoiceRow(
                    title: L10n.string("trakt_continue_watching_source_title", fallback: "Continue Watching Source"),
                    subtitle: L10n.string(
                        "tvos_settings_choose_the_source_for_resume_and_continu_53af657c",
                        fallback: "Choose the service for Resume and Continue Watching on Home"
                    ),
                    selection: globalWatchProgressSelection,
                    options: RemoteTrackingState.availableProgressSources().map(\.label),
                    accentColor: accentColor
                )

                if watchProgressSource.usesContinueWatchingWindow {
                    ContinueWatchingWindowChoiceRow(viewModel: traktViewModel, accentColor: accentColor)
                }

                if watchProgressSource != .nuvioSync {
                    SettingsToggleRow(
                        // Fork (FlowNet): the local ledger, synced only with a Nuvio Account.
                        title: FlowNetAccountMode.isLocal
                            ? FlowNetAccountMode.localSourceLabel
                            : L10n.string("tvos_settings_nuvio_sync_scrobble", fallback: "Nuvio Sync"),
                        subtitle: L10n.string(
                            "tvos_settings_nuvio_sync_scrobble_subtitle",
                            fallback: "Also save playback progress and watched episodes when another source is selected."
                        ),
                        isOn: $nuvioSyncScrobbleEnabled,
                        accentColor: accentColor
                    )
                }

                if watchProgressSource != .trakt,
                   RemoteTrackingState.isProgressSourceAuthenticated(.trakt, in: profileStore) {
                    SettingsToggleRow(
                        title: L10n.string("tvos_settings_trakt_scrobble", fallback: "Trakt Scrobble"),
                        subtitle: L10n.string("tvos_settings_trakt_scrobble_subtitle", fallback: "Broadcast playback progress and watched updates to Trakt"),
                        isOn: Binding(
                            get: { RemoteTrackingState.isScrobbleEnabled(for: .trakt) },
                            set: { RemoteTrackingState.setScrobbleEnabled($0, for: .trakt) }
                        ),
                        accentColor: accentColor
                    )
                }

                if watchProgressSource != .simkl,
                   RemoteTrackingState.isProgressSourceAuthenticated(.simkl, in: profileStore) {
                    SettingsToggleRow(
                        title: L10n.string("tvos_settings_simkl_scrobble", fallback: "Simkl Scrobble"),
                        subtitle: L10n.string("tvos_settings_simkl_scrobble_subtitle", fallback: "Broadcast playback progress and watched updates to Simkl"),
                        isOn: Binding(
                            get: { RemoteTrackingState.isScrobbleEnabled(for: .simkl) },
                            set: { RemoteTrackingState.setScrobbleEnabled($0, for: .simkl) }
                        ),
                        accentColor: accentColor
                    )
                }

                if watchProgressSource != .mdblist,
                   RemoteTrackingState.isProgressSourceAuthenticated(.mdblist, in: profileStore) {
                    SettingsToggleRow(
                        title: L10n.string("tvos_settings_mdblist_scrobble", fallback: "MDBList Scrobble"),
                        subtitle: L10n.string("tvos_settings_mdblist_scrobble_subtitle", fallback: "Broadcast playback progress and watched updates to MDBList"),
                        isOn: Binding(
                            get: { RemoteTrackingState.isScrobbleEnabled(for: .mdblist) },
                            set: { RemoteTrackingState.setScrobbleEnabled($0, for: .mdblist) }
                        ),
                        accentColor: accentColor
                    )
                }

                if watchProgressSource != .wetrakr,
                   RemoteTrackingState.isProgressSourceAuthenticated(.wetrakr, in: profileStore) {
                    SettingsToggleRow(
                        title: L10n.string("tvos_settings_wetrakr_scrobble", fallback: "WeTrakr Scrobble"),
                        subtitle: L10n.string("tvos_settings_wetrakr_scrobble_subtitle", fallback: "Broadcast playback progress and watched updates to WeTrakr"),
                        isOn: Binding(
                            get: { RemoteTrackingState.isScrobbleEnabled(for: .wetrakr) },
                            set: { RemoteTrackingState.setScrobbleEnabled($0, for: .wetrakr) }
                        ),
                        accentColor: accentColor
                    )
                }

                SettingsChoiceRow(
                    title: L10n.string("trakt_library_source_dialog_title", fallback: "Library Source"),
                    subtitle: L10n.string("tvos_settings_trakt_library_source_subtitle", fallback: "Choose which library to use for saving and viewing your collection"),
                    selection: globalLibrarySourceSelection,
                    options: RemoteTrackingState.availableLibrarySources().map(\.label),
                    accentColor: accentColor
                )
            }

            SettingsGroup(
                title: L10n.string("settings_simkl_title", fallback: "Simkl"),
                subtitle: L10n.string("tvos_settings_simkl_integration_subtitle", fallback: "Connect a Simkl account with a Client ID and PIN login")
            ) {
                SettingsTextFieldRow(
                    title: L10n.string("tvos_settings_simkl_client_id_title", fallback: "Simkl Client ID"),
                    subtitle: L10n.string("tvos_settings_simkl_client_id_subtitle", fallback: "Create an API app at simkl.com/settings/developer — stored only on this Apple TV"),
                    placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                    text: $simklClientIDDraft,
                    onCommit: {
                        simklClientID = simklClientIDDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        simklViewModel.credentialsDidChange()
                    }
                )

                SettingsInfoRow(title: L10n.string("tvos_settings_simkl_redirect_uri", fallback: "Simkl Redirect URI"), value: SimklConfig.redirectURI)

                SimklConnectionSettingsCard(
                    viewModel: simklViewModel,
                    accentColor: accentColor,
                    credentialsReady: simklCredentialsReady,
                    onStartLogin: connectSimkl,
                    onOpenSettings: { showingSimklSettings = true }
                )
            }

            SettingsGroup(
                title: L10n.string("settings_mdblist_title", fallback: "MDBList (Watch Progress & Scrobble)"),
                subtitle: L10n.string(
                    "tvos_settings_mdblist_tracking_subtitle",
                    fallback: "Sync playback, watched history, and Continue Watching with your MDBList account"
                )
            ) {
                MdbListConnectionSettingsCard(
                    viewModel: mdbListViewModel,
                    accentColor: accentColor,
                    onStartLogin: connectMdbList,
                    onOpenSettings: { showingMdbListSettings = true }
                )
            }

            SettingsGroup(
                title: "WeTrakr",
                subtitle: "Track movies, TV shows and anime with watch history and scrobbling"
            ) {
                SettingsTextFieldRow(
                    title: WeTrakrConfig.defaultClientID.isEmpty
                        ? "WeTrakr Client ID"
                        : "WeTrakr Client ID (Optional)",
                    subtitle: WeTrakrConfig.defaultClientID.isEmpty
                        ? "Your app key from WeTrakr Settings API — stored only on this Apple TV"
                        : "Leave blank to use Nuvio's built-in key, or enter a custom key — stored only on this Apple TV",
                    placeholder: WeTrakrConfig.defaultClientID.isEmpty
                        ? L10n.string("debrid_not_set", fallback: "Not set")
                        : "Using built-in key",
                    text: $wetrakrClientIDDraft,
                    onCommit: {
                        wetrakrClientID = wetrakrClientIDDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        wetrakrViewModel.credentialsDidChange()
                    }
                )

                SettingsInfoRow(title: "WeTrakr Activation URL", value: WeTrakrConfig.activationURL)

                WeTrakrConnectionSettingsCard(
                    viewModel: wetrakrViewModel,
                    accentColor: accentColor,
                    credentialsReady: wetrakrCredentialsReady,
                    onStartLogin: connectWeTrakr,
                    onOpenSettings: { showingWeTrakrSettings = true }
                )
            }

            SettingsGroup(
                title: L10n.string("mdblist_trakt_title", fallback: "Trakt"),
                subtitle: L10n.string(
                    "tvos_integrations_trakt_subtitle",
                    fallback: "Watchlist, progress, history, comments, and recommendations"
                )
            ) {
                SettingsTextFieldRow(
                    title: "Trakt Client ID",
                    subtitle: "Create an API app at trakt.tv/oauth/applications",
                    placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                    text: $traktClientIDDraft,
                    onCommit: {
                        commitTraktRedirectURI()
                        let trimmed = traktClientIDDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        traktClientID = trimmed
                        TraktConfig.setClientID(trimmed, in: profileStore)
                        traktViewModel.credentialsDidChange()
                    }
                )

                SettingsTextFieldRow(
                    title: "Trakt Client Secret (optional)",
                    subtitle: L10n.string(
                        "tvos_settings_trakt_secret_optional",
                        fallback: "Leave blank for new (PKCE) Trakt apps — only legacy apps still use a secret"
                    ),
                    placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                    text: $traktClientSecretDraft,
                    isSecure: true,
                    onCommit: {
                        let trimmed = traktClientSecretDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        traktClientSecret = trimmed
                        TraktConfig.setClientSecret(trimmed, in: profileStore)
                        traktViewModel.credentialsDidChange()
                    }
                )

                SettingsTextFieldRow(
                    title: "Trakt Redirect URI",
                    subtitle: "Must exactly match this app's registered Trakt redirect URI; used when refreshing tokens",
                    placeholder: TraktConfig.defaultRedirectURI,
                    text: $traktRedirectURIDraft,
                    fieldWidth: 460,
                    onCommit: commitTraktRedirectURI
                )

                TraktConnectionSettingsCard(
                    viewModel: traktViewModel,
                    accentColor: accentColor,
                    credentialsReady: traktCredentialsReady,
                    onStartLogin: connectTrakt,
                    onOpenSettings: { showingTraktSettings = true }
                )
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_tracking_addons", fallback: "Tracking Add-ons"),
                subtitle: L10n.string(
                    "tvos_settings_tracking_addons_integration_subtitle",
                    fallback: "Stremio add-ons that follow what you watch for a tracking service"
                )
            ) {
                SettingsActionRow(
                    title: L10n.string("tvos_settings_manage_tracking_addons", fallback: "Manage Tracking Add-ons"),
                    subtitle: L10n.string(
                        "tvos_settings_manage_tracking_addons_subtitle",
                        fallback: "Choose which add-ons receive your watch activity, and see why an add-on isn't listed"
                    ),
                    value: L10n.string("settings_open", fallback: "Open"),
                    accentColor: accentColor
                ) {
                    showingTrackingAddons = true
                }
            }
            }

            if pane == .overview {
            SettingsGroup(
                title: L10n.string("nav_surprise_me", fallback: "Surprise Me"),
                subtitle: L10n.string(
                    "surprise_me_integration_subtitle",
                    fallback: "Movie and series suggestions that learn from what you watch"
                )
            ) {
                SettingsActionRow(
                    title: L10n.string("nav_surprise_me", fallback: "Surprise Me"),
                    subtitle: L10n.string(
                        "surprise_me_integration_action_subtitle",
                        fallback: "Learns from your history and trackers, finds titles on TMDB, and can use your own AI key"
                    ),
                    value: showSurpriseMeTab ? L10n.string("tvos_common_on", fallback: "On") : L10n.string("settings_open", fallback: "Open"),
                    accentColor: accentColor
                ) {
                    showingSurpriseMeOptions = true
                }
            }

            SettingsGroup(
                title: L10n.string("settings_ai_subtitles_title", fallback: "AI Subtitles"),
                subtitle: L10n.string("tvos_settings_ai_subtitles_integration_subtitle", fallback: "Translate active subtitle cues live with Gemini or OpenRouter")
            ) {
                SettingsActionRow(
                    title: L10n.string("settings_ai_subtitles_action_title", fallback: "AI Subtitle Translation"),
                    subtitle: L10n.string("tvos_settings_ai_subtitles_action_subtitle", fallback: "Uses your selected provider only while you watch; original subtitles stay visible until each translation is ready"),
                    value: aiSubtitlesEnabled && aiSubtitlesHasApiKey ? L10n.string("tvos_common_on", fallback: "On") : L10n.string("settings_open", fallback: "Open"),
                    accentColor: accentColor
                ) {
                    showingAISubtitleOptions = true
                }
            }
            }

            if pane == .metadata {
            SettingsGroup(
                title: L10n.string("tvos_integrations_metadata", fallback: "Metadata Providers"),
                subtitle: L10n.string(
                    "tvos_integrations_metadata_subtitle",
                    fallback: "Optional API keys for richer metadata and rating badges"
                )
            ) {
                SettingsActionRow(
                    title: L10n.string("settings_tmdb_title", fallback: "TMDB"),
                    subtitle: L10n.string("tvos_settings_tmdb_integration_subtitle", fallback: "Get an API key at themoviedb.org/settings/api"),
                    value: tmdbEnabled && tmdbHasApiKey ? L10n.string("tvos_common_on", fallback: "On") : L10n.string("settings_open", fallback: "Open"),
                    accentColor: accentColor
                ) {
                    showingTmdbOptions = true
                }

                SettingsActionRow(
                    title: L10n.string("settings_anime_integrations", fallback: "Anime Integrations"),
                    subtitle: L10n.string("settings_anime_integrations_subtitle", fallback: "AniList and MyAnimeList: catalogs, lists, ratings, and anime ids for add-ons"),
                    value: aniListEnabled || malEnabledSetting ? L10n.string("tvos_common_on", fallback: "On") : L10n.string("settings_open", fallback: "Open"),
                    accentColor: accentColor
                ) {
                    showingAniListOptions = true
                }

                SettingsActionRow(
                    title: L10n.string("settings_mdblist_ratings_title", fallback: "MDBList Ratings & Badges (API Key)"),
                    subtitle: L10n.string("tvos_settings_mdblist_integration_subtitle", fallback: "Get a free API key at mdblist.com/preferences for ratings and artwork badges"),
                    value: mdbListEnabled && mdbListHasCredential ? L10n.string("tvos_common_on", fallback: "On") : L10n.string("settings_open", fallback: "Open"),
                    accentColor: accentColor
                ) {
                    showingMdbListOptions = true
                }
            }
            }

            if pane == .mediaServers {
            SMBSettingsSection(accentColor: accentColor)
            }

            if pane == .usenet {
            UsenetSettingsSection(accentColor: accentColor)
            }

            if pane == .mediaServers {
            JellyfinSettingsSection(accentColor: accentColor)
            PlexSettingsSection(accentColor: accentColor)
            }
        }
    }

    var body: some View {
        integrationsPane(.overview)
        .onAppear {
            refreshUsenetSummary() // Fork (FlowNet TV)
            let isRepeatAppear = didAppearOnce
            didAppearOnce = true
            refreshDebridCredentials()
            refreshAddonSummaryCount()
            let previousProgressSource = TraktSettingsStore.watchProgressSource(in: profileStore)
            let previousLibrarySource = TraktSettingsStore.librarySourceMode(in: profileStore)
            RemoteTrackingState.normalizeWatchProgressSource()
            RemoteTrackingState.normalizeLibrarySource()
            RemoteTrackingState.normalizeMoreLikeThisSource()
            let sourcesNormalized = previousProgressSource != TraktSettingsStore.watchProgressSource(in: profileStore)
                || previousLibrarySource != TraktSettingsStore.librarySourceMode(in: profileStore)
            if isRepeatAppear || sourcesNormalized {
                traktViewModel.reload()
                simklViewModel.reload()
                mdbListViewModel.reload()
                wetrakrViewModel.reload()
            }
            traktViewModel.loadConnectedData()
            simklViewModel.loadConnectedData()
            wetrakrViewModel.loadConnectedData()
        }
        .onReceive(NotificationCenter.default.publisher(for: ProfileSettings.activeProfileChangedNotification).receive(on: RunLoop.main)) { _ in
            refreshDebridCredentials()
        }
        .onReceive(NotificationCenter.default.publisher(for: ProfileSettings.settingsChangedNotification).receive(on: RunLoop.main)) { _ in
            refreshDebridCredentials()
        }
        .onChange(of: mdbListApiKey) { _, _ in
            RemoteTrackingState.normalizeWatchProgressSource()
            RemoteTrackingState.normalizeLibrarySource()
        }
        .sheet(isPresented: $showingAISubtitleOptions) {
            AISubtitleOptionsSheet(accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(isPresented: $showingSurpriseMeOptions) {
            SurpriseMeOptionsSheet(accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .fullScreenCover(isPresented: $showingAddonsSettings, onDismiss: refreshAddonSummaryCount) {
            SettingsFeatureSettingsSheet(
                title: L10n.string("tvos_settings_add_ons", fallback: "Add-ons"),
                subtitle: L10n.string("tvos_settings_stremio_compatible_catalogs_streams_and__cd03738a", fallback: "Stremio-compatible catalogs, streams, and subtitles")
            ) {
                AddonsSettingsSection(accentColor: accentColor, onSyncedAddonsChange: receiveSyncedAddonSummary)
            }
            .defaultAppStorage(profileStore)
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .fullScreenCover(isPresented: $showingPluginsSettings, onDismiss: {
            pluginSummaryCount = PluginStore.shared.repositories.count
        }) {
            SettingsFeatureSettingsSheet(
                title: L10n.string("tvos_settings_plugins", fallback: "Plugins"),
                subtitle: L10n.string(
                    "tvos_settings_plugins_sheet_subtitle",
                    fallback: "Plugin repositories and their providers, as in the Nuvio Android app"
                )
            ) {
                PluginsSettingsSection(accentColor: accentColor)
            }
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
        // Fork (FlowNet TV): the submenus of the Usenet-first Integrations page. Each shows its
        // upstream groups unchanged, with the sheets those groups open. See FORK.md.
        .fullScreenCover(isPresented: $showingUsenetSettings, onDismiss: refreshUsenetSummary) {
            SettingsFeatureSettingsSheet(
                title: L10n.string("usenet_group_title", fallback: "Usenet"),
                subtitle: L10n.string(
                    "flownet_usenet_sheet_subtitle",
                    fallback: "Your Usenet servers, Newznab indexers and streaming options"
                )
            ) {
                integrationsPane(.usenet)
            }
            .defaultAppStorage(profileStore)
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .fullScreenCover(isPresented: $showingTrackingSettings) {
            trackingPresentations(
                SettingsFeatureSettingsSheet(
                    title: L10n.string("flownet_integrations_tracking", fallback: "Tracking"),
                    subtitle: L10n.string(
                        "flownet_integrations_tracking_subtitle",
                        fallback: "Watch progress, Continue Watching, Trakt, Simkl, MDBList, WeTrakr and tracking add-ons"
                    )
                ) {
                    integrationsPane(.tracking)
                }
            )
            .defaultAppStorage(profileStore)
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .fullScreenCover(isPresented: $showingMetadataSettings) {
            metadataPresentations(
                SettingsFeatureSettingsSheet(
                    title: L10n.string("tvos_integrations_metadata", fallback: "Metadata Providers"),
                    subtitle: L10n.string(
                        "tvos_integrations_metadata_subtitle",
                        fallback: "Optional API keys for richer metadata and rating badges"
                    )
                ) {
                    integrationsPane(.metadata)
                }
            )
            .defaultAppStorage(profileStore)
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .fullScreenCover(isPresented: $showingMediaServerSettings) {
            SettingsFeatureSettingsSheet(
                title: L10n.string("flownet_integrations_media_servers", fallback: "Media Servers"),
                subtitle: L10n.string(
                    "flownet_integrations_media_servers_subtitle",
                    fallback: "Your own Plex, Jellyfin and SMB servers"
                )
            ) {
                integrationsPane(.mediaServers)
            }
            .defaultAppStorage(profileStore)
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .onReceive(NotificationCenter.default.publisher(for: .usenetServersChanged).receive(on: RunLoop.main)) { _ in
            refreshUsenetSummary()
        }
        .onChange(of: traktViewModel.mode) { _, mode in
            if mode == .connected { showingTraktLogin = false }
        }
        .onChange(of: simklViewModel.mode) { _, mode in
            if mode == .connected { showingSimklLogin = false }
        }
        .onChange(of: mdbListViewModel.mode) { _, mode in
            if mode == .connected { showingMdbListLogin = false }
        }
        .onChange(of: wetrakrViewModel.mode) { _, mode in
            if mode == .connected { showingWeTrakrLogin = false }
        }
        .onChange(of: traktClientIDDraft) { _, newValue in
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if traktClientID != trimmed {
                commitTraktRedirectURI()
                traktClientID = trimmed
                TraktConfig.setClientID(trimmed, in: profileStore)
                traktViewModel.credentialsDidChange()
            }
        }
        .onChange(of: traktClientSecretDraft) { _, newValue in
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if traktClientSecret != trimmed {
                traktClientSecret = trimmed
                TraktConfig.setClientSecret(trimmed, in: profileStore)
                traktViewModel.credentialsDidChange()
            }
        }
        .onChange(of: simklClientIDDraft) { _, newValue in
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if simklClientID != trimmed {
                simklClientID = trimmed
                simklViewModel.credentialsDidChange()
            }
        }
        .onChange(of: wetrakrClientIDDraft) { _, newValue in
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if wetrakrClientID != trimmed {
                wetrakrClientID = trimmed
                wetrakrViewModel.credentialsDidChange()
            }
        }
        .onChange(of: wetrakrClientSecretDraft) { _, newValue in
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if wetrakrClientSecret != trimmed {
                wetrakrClientSecret = trimmed
                wetrakrViewModel.credentialsDidChange()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NuvioSyncManager.addonOrderChangedNotification).receive(on: RunLoop.main)) { _ in
            refreshAddonSummaryCount()
        }
        .onReceive(NotificationCenter.default.publisher(for: NuvioSyncManager.homeContentSyncedNotification).receive(on: RunLoop.main)) { _ in
            refreshAddonSummaryCount()
        }
    }

    // Fork (FlowNet TV): the sheets of the groups in the Tracking and Metadata Providers
    // submenus, moved unchanged from `body` so they present from those submenus. See FORK.md.
    private func trackingPresentations<Content: View>(_ content: Content) -> some View {
        content
        .sheet(isPresented: $showingTraktLogin, onDismiss: {
            if traktViewModel.mode == .connected {
                showingTraktSettings = true
            }
        }) {
            TraktDeviceLoginSheet(viewModel: traktViewModel, accentColor: accentColor)
        }
        .sheet(isPresented: $showingTraktSettings) {
            TraktConnectedSettingsSheet(
                viewModel: traktViewModel,
                accentColor: accentColor,
                watchProgressSource: $watchProgressSource
            )
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(isPresented: $showingSimklLogin, onDismiss: {
            if simklViewModel.mode == .connected {
                showingSimklSettings = true
            }
        }) {
            SimklPINLoginSheet(viewModel: simklViewModel, accentColor: accentColor)
        }
        .sheet(isPresented: $showingSimklSettings) {
            SimklConnectedSettingsSheet(
                viewModel: simklViewModel,
                accentColor: accentColor,
                watchProgressSource: $watchProgressSource,
                onReconnect: {
                    showingSimklSettings = false
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        connectSimkl()
                    }
                }
            )
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(isPresented: $showingMdbListLogin, onDismiss: {
            mdbListViewModel.reload()
            if mdbListViewModel.mode == .connected {
                showingMdbListSettings = true
            }
        }) {
            MdbListDeviceLoginSheet(viewModel: mdbListViewModel, accentColor: accentColor)
        }
        .sheet(isPresented: $showingMdbListSettings) {
            MdbListConnectedSettingsSheet(
                viewModel: mdbListViewModel,
                accentColor: accentColor,
                watchProgressSource: $watchProgressSource
            )
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(isPresented: $showingWeTrakrLogin, onDismiss: {
            wetrakrViewModel.reload()
            if wetrakrViewModel.mode == .connected {
                showingWeTrakrSettings = true
            }
        }) {
            WeTrakrDeviceLoginSheet(viewModel: wetrakrViewModel, accentColor: accentColor)
        }
        .sheet(isPresented: $showingWeTrakrSettings) {
            WeTrakrConnectedSettingsSheet(
                viewModel: wetrakrViewModel,
                accentColor: accentColor,
                watchProgressSource: $watchProgressSource
            )
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(isPresented: $showingTrackingAddons) {
            TrackingAddonsManageSheet(accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }

    private func metadataPresentations<Content: View>(_ content: Content) -> some View {
        content
        .sheet(isPresented: $showingTmdbOptions) {
            TmdbOptionsSheet(accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(isPresented: $showingAniListOptions) {
            AnimeIntegrationsSheet(accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(isPresented: $showingMdbListOptions) {
            MdbListOptionsSheet(accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }

    /// Fork (FlowNet TV): the Usenet card's status, read once per refresh rather than in `body`.
    private func refreshUsenetSummary() {
        usenetServerCount = UsenetSettings.servers(store: profileStore).count
        newznabIndexersOn = BuiltInUsenetStore.configuration().enabled
    }

    private var metadataProvidersStatus: String {
        let on = [tmdbEnabled && tmdbHasApiKey, aniListEnabled || malEnabledSetting, mdbListEnabled && mdbListHasCredential]
            .filter { $0 }.count
        return L10n.format("flownet_integrations_metadata_status", fallback: "%d of 3 on", on)
    }

    /// The TMDB and MDBList keys behind the Metadata Providers status. Fork (FlowNet TV): the
    /// Debrid credentials it also read are gone with that integration. See FORK.md.
    private func refreshDebridCredentials() {
        let store = ProfileSettings.current
        let profileScope = ProfileSettings.activeProfileScope
        let nextTmdbApiKey = ProviderCredentialStore.string(forKey: SettingsKey.tmdbApiKey, in: store, profileScope: profileScope) ?? ""
        if tmdbApiKey != nextTmdbApiKey { tmdbApiKey = nextTmdbApiKey }
        let nextMdbListApiKey = ProviderCredentialStore.string(forKey: SettingsKey.mdbListApiKey, in: store, profileScope: profileScope) ?? ""
        if mdbListApiKey != nextMdbListApiKey { mdbListApiKey = nextMdbListApiKey }
    }

    private func receiveSyncedAddonSummary(_ syncedAddons: [SyncedAddon]) {
        addonSummarySyncedAddons = syncedAddons
        addonSummaryCount = AddonsSettingsSection.displayedRowCount(using: syncedAddons)
    }

    private func refreshAddonSummaryCount() {
        let configured = AddonsSettingsSection.configuredSyncedAddons()
        let resolved = configured.map { configuredAddon in
            guard let resolvedAddon = addonSummarySyncedAddons?.first(where: { $0.id == configuredAddon.id }) else {
                return configuredAddon
            }
            var updated = resolvedAddon
            updated.isEnabled = configuredAddon.isEnabled
            return updated
        }
        addonSummarySyncedAddons = resolved
        addonSummaryCount = AddonsSettingsSection.displayedRowCount(using: resolved)
    }

    private var tmdbHasApiKey: Bool {
        !tmdbApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// A key, or the connected MDBList account: either one can fetch ratings.
    private var mdbListHasCredential: Bool {
        !mdbListApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || MdbListRuntimeSession.isAuthenticated()
    }

    private var aiSubtitlesHasApiKey: Bool {
        !AISubtitleTranslationSettings.current().apiKey.isEmpty
    }

    private var traktCredentialsReady: Bool {
        // Trakt deprecated the client secret (PKCE-only apps): a Client ID is enough.
        !traktClientIDDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var simklCredentialsReady: Bool {
        !simklClientIDDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var globalWatchProgressSelection: Binding<String> {
        Binding(
            get: { TraktSettingsStore.watchProgressSource.label },
            set: { label in
                TraktSettingsStore.markWatchProgressSourceChosenByUser()
                TraktSettingsStore.watchProgressSource =
                    TraktWatchProgressSource.allCases.first { $0.label == label } ?? .nuvioSync
            }
        )
    }

    private var globalLibrarySourceSelection: Binding<String> {
        Binding(
            get: { TraktSettingsStore.librarySourceMode.label },
            set: { label in
                TraktSettingsStore.librarySourceMode =
                    TraktLibrarySourceMode.allCases.first { $0.label == label } ?? .local
            }
        )
    }

    private func connectTrakt() {
        commitTraktRedirectURI()
        let trimmedID = traktClientIDDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSecret = traktClientSecretDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        traktClientID = trimmedID
        traktClientSecret = trimmedSecret
        TraktConfig.setClientID(trimmedID, in: profileStore)
        TraktConfig.setClientSecret(trimmedSecret, in: profileStore)
        traktViewModel.credentialsDidChange()
        guard traktViewModel.credentialsConfigured else { return }
        showingTraktLogin = true
    }

    private func commitTraktRedirectURI() {
        let selected = TraktConfig.setRedirectURI(traktRedirectURIDraft, in: profileStore)
        traktRedirectURI = selected
        traktRedirectURIDraft = selected
    }

    private func connectSimkl() {
        simklClientID = simklClientIDDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        simklViewModel.credentialsDidChange()
        guard simklViewModel.credentialsConfigured else { return }
        showingSimklLogin = true
    }

    private func connectMdbList() {
        mdbListViewModel.reload()
        showingMdbListLogin = true
    }

    private var wetrakrCredentialsReady: Bool {
        !wetrakrClientIDDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || WeTrakrConfig.isConfigured(in: profileStore)
    }

    private func connectWeTrakr() {
        wetrakrClientID = wetrakrClientIDDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        wetrakrViewModel.credentialsDidChange()
        guard wetrakrCredentialsReady else { return }
        showingWeTrakrLogin = true
        if wetrakrViewModel.mode != .awaitingApproval {
            wetrakrViewModel.startLogin()
        }
    }
}
