import Foundation

enum SettingsKey {
    static let partyChatToastsEnabled = "nuvio.tv.party.chatToastsEnabled"
    static let profileName = "nuvio.tv.settings.profile.name"
    static let profilePinEnabled = "nuvio.tv.settings.profile.pinEnabled"
    static let profileAutoSelectLast = "nuvio.tv.settings.profile.autoSelectLast"
    static let profileRequireSelectionAfterBackground = "nuvio.tv.settings.profile.requireSelectionAfterBackground"
    static let accountSyncWatchState = "nuvio.tv.settings.account.syncWatchState"

    static let theme = "nuvio.tv.settings.appearance.theme"
    static let bodyColor = "nuvio.tv.settings.appearance.bodyColor"
    static let font = "nuvio.tv.settings.appearance.font"
    static let language = "nuvio.tv.settings.appearance.language"
    static let amoled = "nuvio.tv.settings.appearance.amoled"
    static let amoledSurfaces = "nuvio.tv.settings.appearance.amoledSurfaces"
    static let reduceMotion = "nuvio.tv.settings.appearance.reduceMotion"

    static let homeLayout = "nuvio.tv.settings.layout.homeLayout"
    static let sidebarClockFormat = "nuvio.tv.settings.layout.sidebarClockFormat"
    static let gridRows = "nuvio.tv.settings.layout.gridRows"
    static let gridItemsPerRow = "nuvio.tv.settings.layout.gridItemsPerRow"
    static let catalogAutoRefreshInterval = "nuvio.tv.settings.layout.catalogAutoRefreshInterval"
    /// JSON `[String]` of home section ids in the user's preferred order.
    static let homeCatalogOrder = "nuvio.tv.settings.layout.homeCatalogOrder"
    /// JSON `[String: String]` snapshot of section id → title, written by Home
    /// on every load so the Settings reorder list knows the display names.
    /// Local-only derived data (not part of `all`).
    static let homeCatalogTitles = "nuvio.tv.settings.layout.homeCatalogTitles"
    /// JSON `[String]` of account catalog keys (`<addonId>_<type>_<catalogId>`)
    /// the user has hidden from Home. Pulled from the account's home-catalog
    /// settings; the repository skips these rows. Not part of `all` — it syncs
    /// through its own RPC, not the tvOS settings blob.
    static let homeCatalogDisabled = "nuvio.tv.settings.layout.homeCatalogDisabled"
    /// JSON `[String]` of catalog keys or IDs permanently deleted from Home layout.
    static let homeCatalogDeleted = "nuvio.tv.settings.layout.homeCatalogDeleted"
    /// Local derived source state used to hide stale catalog snapshot rows when
    /// an add-on is disabled before Home has rebuilt its snapshot.
    static let homeCatalogDisabledAddonIDs = "nuvio.tv.settings.layout.homeCatalogDisabledAddonIDs"
    static let homeCatalogDisabledAddonNames = "nuvio.tv.settings.layout.homeCatalogDisabledAddonNames"
    /// Collection ids hidden from Home via the account layout sync.
    static let homeCollectionDisabled = "nuvio.tv.settings.layout.homeCollectionDisabled"
    /// JSON `[String]` of account catalog keys (`<addonId>_<type>_<catalogId>`)
    /// in the account's Home order. The repository orders the add-on catalog
    /// rows by this; kept separate from `homeCatalogOrder` (the local tvOS
    /// reorder) so a pull never disturbs the built-in rows or a local reorder.
    static let homeCatalogSyncedOrder = "nuvio.tv.settings.layout.homeCatalogSyncedOrder"
    /// JSON `[String]` of catalogs explicitly enabled locally in Home Layout.
    /// Derived profile data; this is deliberately excluded from `all`.
    static let homeCatalogExplicitEnabled = "nuvio.tv.settings.layout.homeCatalogExplicitEnabled"
    /// JSON `[String: String]` of catalog key (`<addonId>_<type>_<catalogId>`) → custom display title
    /// synced from the webapp or Android app.
    static let homeCatalogCustomTitles = "nuvio.tv.settings.layout.homeCatalogCustomTitles"
    static let homeCatalogShowType = "nuvio.tv.settings.layout.homeCatalogShowType"
    static let heroEnabled = "nuvio.tv.settings.layout.heroEnabled"
    /// JSON `[String]` of Home section ids selected as Grid View hero sources.
    /// Empty means all available catalog rows.
    static let heroCatalogs = "nuvio.tv.settings.layout.heroCatalogs"
    static let fullscreenHeroBackdrop = "nuvio.tv.settings.layout.fullscreenHeroBackdrop"
    static let ambientMode = "nuvio.tv.settings.layout.ambientMode"
    static let homeHeroRatingSource = "nuvio.tv.settings.layout.homeHeroRatingSource"
    static let homeHeroRatingsEnabled = "nuvio.tv.settings.layout.homeHeroRatingsEnabled"
    static let continueWatchingLabels = "nuvio.tv.settings.layout.continueWatchingLabels"
    static let posterLabels = "nuvio.tv.settings.layout.posterLabels"
    static let catalogAddonNames = "nuvio.tv.settings.layout.catalogAddonNames"
    static let landscapePosters = "nuvio.tv.settings.layout.landscapePosters"
    static let customPosterURLPattern = "nuvio.tv.settings.layout.customPosterURLPattern"
    static let customPosterEnabledScreens = "nuvio.tv.settings.layout.customPosterEnabledScreens"
    static let discoverLocation = "nuvio.tv.settings.layout.discoverLocation"
    /// Which Search screen the Search tab shows: `"Netflix"` (embedded
    /// key-by-key keyboard with a title list beside the poster grid) or
    /// `"Classic"` (system-keyboard search bar over a full-width poster grid).
    static let searchStyle = "nuvio.tv.settings.layout.searchStyle"
    static let preferAddonArtworkInSearch = "nuvio.tv.settings.search.preferAddonArtwork"
    static let continueWatchingVisible = "nuvio.tv.settings.layout.continueWatchingVisible"
    static let continueWatchingLandscape = "nuvio.tv.settings.layout.continueWatchingLandscape"
    static let continueWatchingSort = "nuvio.tv.settings.layout.continueWatchingSort"
    static let upNextFromFurthestEpisode = "nuvio.tv.settings.layout.upNextFromFurthestEpisode"
    static let showUnairedNextUp = "nuvio.tv.settings.layout.showUnairedNextUp"
    static let continueWatchingEpisodeRatings = "nuvio.tv.settings.layout.continueWatchingEpisodeRatings"
    static let cardCornerRadius = "nuvio.tv.settings.layout.cardCornerRadius"
    static let cardSize = "nuvio.tv.settings.layout.cardSize"
    static let liquidGlassCards = "nuvio.tv.settings.layout.liquidGlassCards"
    /// Settings → Appearance → Sidebar → Calendar.
    static let showCalendarTab = "nuvio.tv.settings.layout.showCalendarTab"
    static let showSurpriseMeTab = "nuvio.tv.settings.layout.showSurpriseMeTab"
    static let surpriseMeUseTMDB = "nuvio.tv.settings.integrations.surpriseMeUseTMDB"
    static let surpriseMeUseTrackers = "nuvio.tv.settings.integrations.surpriseMeUseTrackers"
    static let surpriseMeContent = "nuvio.tv.settings.integrations.surpriseMeContent"
    static let surpriseMeAIProvider = "nuvio.tv.settings.integrations.surpriseMeAIProvider"
    static let surpriseMeAIModel = "nuvio.tv.settings.integrations.surpriseMeAIModel"
    static let aiCatalogMovies = "nuvio.tv.settings.integrations.aiCatalogMovies"
    static let aiCatalogSeries = "nuvio.tv.settings.integrations.aiCatalogSeries"
    static let aiCatalogAnimeMovies = "nuvio.tv.settings.integrations.aiCatalogAnimeMovies"
    static let aiCatalogAnimeSeries = "nuvio.tv.settings.integrations.aiCatalogAnimeSeries"
    static let useTopNavigation = "nuvio.tv.settings.layout.useTopNavigation"
    /// Settings → Appearance → Sidebar → Press Back Twice to Exit.
    static let doubleBackToExit = "nuvio.tv.settings.layout.doubleBackToExit"
    /// Settings → Appearance → Sidebar → Watch Party.
    static let showWatchPartyTab = "nuvio.tv.settings.layout.showWatchPartyTab"
    /// Settings → Layout → Calendar → Today Row.
    static let homeCalendarToday = "nuvio.tv.settings.layout.homeCalendarToday"
    /// The calendar's own options, chosen from its header.
    static let calendarFilter = "nuvio.tv.settings.calendar.filter"
    static let calendarHideSpoilers = "nuvio.tv.settings.calendar.hideSpoilers"
    static let calendarCheckAvailability = "nuvio.tv.settings.calendar.checkAvailability"
    static let calendarTvmazeTimes = "nuvio.tv.settings.calendar.tvmazeTimes"
    static let calendarAniList = "nuvio.tv.settings.calendar.aniList"
    static let calendarAniListPlanning = "nuvio.tv.settings.calendar.aniListPlanning"
    static let hideUnreleased = "nuvio.tv.settings.layout.hideUnreleased"
    static let showFullDates = "nuvio.tv.settings.layout.showFullDates"
    static let detailsActionsBelowInfo = "nuvio.tv.settings.layout.detailsActionsBelowInfo"
    /// Details action row: only the focused button is white and shows its title.
    static let detailsFocusedButtonTitle = "nuvio.tv.settings.layout.detailsFocusedButtonTitle"
    /// Settings → Layout → Details Page → IMDb Parental Guide.
    static let detailsShowParentalGuide = "nuvio.tv.settings.layout.detailsShowParentalGuide"
    /// JSON `[String]` of Details page section IDs in the user's preferred order.
    static let detailsSectionOrder = "nuvio.tv.settings.layout.detailsSectionOrder"
    /// JSON `[String]` of Details page section IDs hidden from Details view.
    static let detailsSectionDisabled = "nuvio.tv.settings.layout.detailsSectionDisabled"
    static let blurUnwatchedEpisodes = "nuvio.tv.settings.layout.blurUnwatchedEpisodes"
    static let hideUnwatchedEpisodeDescriptions = "nuvio.tv.settings.layout.hideUnwatchedDescriptions"
    static let hideUnwatchedEpisodeTitles = "nuvio.tv.settings.layout.hideUnwatchedTitles"
    static let revealNextEpisodeSpoilers = "nuvio.tv.settings.layout.revealNextEpisodeSpoilers"
    static let continueWatchingBlurNextUp = "nuvio.tv.settings.layout.continueWatchingBlurNextUp"

    static let traktConnected = "nuvio.tv.settings.integrations.traktConnected"
    static let traktClientID = "nuvio.tv.settings.integrations.traktClientID"
    static let traktClientSecret = "nuvio.tv.settings.integrations.traktClientSecret"
    static let traktRedirectURI = "nuvio.tv.settings.integrations.traktRedirectURI"
    static let traktContinueWatchingDaysCap = "nuvio.tv.settings.integrations.traktContinueWatchingDaysCap"
    static let traktShowMetaComments = "nuvio.tv.settings.integrations.traktShowMetaComments"
    static let traktWatchProgressSource = "nuvio.tv.settings.integrations.traktWatchProgressSource"
    static let nuvioSyncScrobbleEnabled = "nuvio.tv.settings.integrations.nuvioSyncScrobbleEnabled"
    static let traktScrobbleEnabled = "nuvio.tv.settings.integrations.traktScrobbleEnabled"
    static let simklScrobbleEnabled = "nuvio.tv.settings.integrations.simklScrobbleEnabled"
    static let mdbListScrobbleEnabled = "nuvio.tv.settings.integrations.mdbListScrobbleEnabled"
    static let wetrakrScrobbleEnabled = "nuvio.tv.settings.integrations.wetrakrScrobbleEnabled"
    /// Set once the user picks a watch progress source by hand. Until then,
    /// connecting a tracker is allowed to select itself.
    static let watchProgressSourceChosenByUser = "nuvio.tv.settings.integrations.watchProgressSourceChosenByUser"
    static let traktLibrarySourceMode = "nuvio.tv.settings.integrations.traktLibrarySourceMode"
    static let traktMoreLikeThisSource = "nuvio.tv.settings.integrations.traktMoreLikeThisSource"
    static let simklClientID = "nuvio.tv.settings.integrations.simklClientID"
    static let simklPlanToWatchHomeCatalogs = "nuvio.tv.settings.integrations.simklPlanToWatchHomeCatalogs"
    static let wetrakrClientID = "nuvio.tv.settings.integrations.wetrakrClientID"
    static let wetrakrClientSecret = "nuvio.tv.settings.integrations.wetrakrClientSecret"
    static let wetrakrConnected = "nuvio.tv.settings.integrations.wetrakrConnected"
    static let tmdbEnabled = "nuvio.tv.settings.integrations.tmdbEnabled"
    static let tmdbApiKey = "nuvio.tv.settings.integrations.tmdbApiKey"
    static let tmdbLanguage = "nuvio.tv.settings.integrations.tmdbLanguage"
    static let tmdbFollowAppLanguage = "nuvio.tv.settings.integrations.tmdbFollowAppLanguage"
    static let tmdbUseTrailers = "nuvio.tv.settings.integrations.tmdbUseTrailers"
    static let tmdbUseArtwork = "nuvio.tv.settings.integrations.tmdbUseArtwork"
    static let tmdbUseBasicInfo = "nuvio.tv.settings.integrations.tmdbUseBasicInfo"
    static let tmdbUseDetails = "nuvio.tv.settings.integrations.tmdbUseDetails"
    static let tmdbUseCredits = "nuvio.tv.settings.integrations.tmdbUseCredits"
    static let tmdbUseProductions = "nuvio.tv.settings.integrations.tmdbUseProductions"
    static let tmdbUseNetworks = "nuvio.tv.settings.integrations.tmdbUseNetworks"
    static let tmdbUseEpisodes = "nuvio.tv.settings.integrations.tmdbUseEpisodes"
    static let tmdbUseSeasonPosters = "nuvio.tv.settings.integrations.tmdbUseSeasonPosters"
    static let tmdbUseMoreLikeThis = "nuvio.tv.settings.integrations.tmdbUseMoreLikeThis"
    static let tmdbUseCollections = "nuvio.tv.settings.integrations.tmdbUseCollections"
    static let tmdbApplyToHome = "nuvio.tv.settings.integrations.tmdbApplyToHome"
    static let mdbListEnabled = "nuvio.tv.settings.integrations.mdbListEnabled"
    static let mdbListApiKey = "nuvio.tv.settings.integrations.mdbListApiKey"
    static let mdbListUseImdb = "nuvio.tv.settings.integrations.mdbListUseImdb"
    static let mdbListUseTmdb = "nuvio.tv.settings.integrations.mdbListUseTmdb"
    static let mdbListUseTomatoes = "nuvio.tv.settings.integrations.mdbListUseTomatoes"
    static let mdbListUseMetacritic = "nuvio.tv.settings.integrations.mdbListUseMetacritic"
    static let mdbListUseTrakt = "nuvio.tv.settings.integrations.mdbListUseTrakt"
    static let mdbListUseLetterboxd = "nuvio.tv.settings.integrations.mdbListUseLetterboxd"
    static let mdbListUseAudience = "nuvio.tv.settings.integrations.mdbListUseAudience"
    static let mdbListUseMyAnimeList = "nuvio.tv.settings.integrations.mdbListUseMyAnimeList"
    static let mdbListUseTvdb = "nuvio.tv.settings.integrations.mdbListUseTvdb"
    static let ratingOrder = "nuvio.tv.settings.ratings.order"
    static let debridProvider = "nuvio.tv.settings.integrations.debridProvider"
    static let debridApiKey = "nuvio.tv.settings.integrations.debridApiKey"
    static let debridEnabled = "nuvio.tv.settings.integrations.debridEnabled"
    static let p2pEnabled = "nuvio.tv.settings.integrations.p2pEnabled"
    /// Settings → Appearance → Sidebar → Live TV.
    static let nativeIPTVEnabled = "nuvio.tv.settings.integrations.nativeIPTVEnabled"
    /// Device/profile-local acknowledgement for direct peer-to-peer playback.
    static let p2pConsentAccepted = "nuvio.tv.settings.integrations.p2pConsentAccepted"
    static let p2pHideTorrentStats = "nuvio.tv.settings.integrations.p2pHideTorrentStats"
    static let p2pCacheLimitGB = "nuvio.tv.settings.integrations.p2pCacheLimitGB"
    static let cloudLibraryEnabled = "nuvio.tv.settings.integrations.cloudLibraryEnabled"
    /// Provider-specific device-flow tokens. Keeping them separate matches the
    /// Android TV debrid screen so multiple providers can stay linked.
    static let torboxAccessToken = "nuvio.tv.settings.integrations.torboxAccessToken"
    static let premiumizeAccessToken = "nuvio.tv.settings.integrations.premiumizeAccessToken"
    static let realDebridAccessToken = "nuvio.tv.settings.integrations.realDebridAccessToken"
    /// AI subtitle credentials are device-local. Subtitle text is sent to the
    /// selected provider only while the user has enabled AI subtitles.
    static let aiSubtitlesEnabled = "nuvio.tv.settings.integrations.aiSubtitlesEnabled"
    static let aiSubtitlesProvider = "nuvio.tv.settings.integrations.aiSubtitlesProvider"
    static let aiSubtitlesGeminiAPIKey = "nuvio.tv.settings.integrations.aiSubtitlesGeminiAPIKey"
    static let aiSubtitlesGeminiModel = "nuvio.tv.settings.integrations.aiSubtitlesGeminiModel"
    static let aiSubtitlesOpenRouterModel = "nuvio.tv.settings.integrations.aiSubtitlesOpenRouterModel"
    static let aiSubtitlesTargetLanguage = "nuvio.tv.settings.integrations.aiSubtitlesTargetLanguage"
    static let aiSubtitlesAutoSelect = "nuvio.tv.settings.integrations.aiSubtitlesAutoSelect"
    static let aiSubtitlesStripHearingImpaired = "nuvio.tv.settings.integrations.aiSubtitlesStripHearingImpaired"
    static let streamAddonManifestURL = "nuvio.tv.settings.integrations.streamAddonManifestURL"
    static let streamAddonManifestURLs = "nuvio.tv.settings.integrations.streamAddonManifestURLs"
    static let streamAddonManifestStates = "nuvio.tv.settings.integrations.streamAddonManifestStates"
    static let cinemetaDisabled = "nuvio.tv.settings.integrations.cinemetaDisabled"
    static let deletedLocalAddons = "nuvio.tv.settings.integrations.deletedLocalAddons"
    /// JSON server configurations and cached indexes for local media sources.
    /// Authentication secrets remain in Keychain.
    static let smbServers = "nuvio.tv.settings.integrations.smbServers"
    static let smbLibraryIndex = "nuvio.tv.settings.integrations.smbLibraryIndex"
    static let smbLocalRowEnabled = "nuvio.tv.settings.integrations.smbLocalRowEnabled"
    static let jellyfinServers = "nuvio.tv.settings.integrations.jellyfinServers"
    static let jellyfinLibraryIndex = "nuvio.tv.settings.integrations.jellyfinLibraryIndex"
    static let jellyfinLocalRowEnabled = "nuvio.tv.settings.integrations.jellyfinLocalRowEnabled"
    static let plexServers = "nuvio.tv.settings.integrations.plexServers"
    static let plexAccountName = "nuvio.tv.settings.integrations.plexAccountName"
    static let plexLocalRowEnabled = "nuvio.tv.settings.integrations.plexLocalRowEnabled"

    static let trueHDSpatialAudio = "nuvio.tv.settings.playback.trueHDSpatialAudio"
    static let preferDualLayerDolbyVision = "nuvio.tv.settings.playback.preferDualLayerDolbyVision"
    static let dualLayerRoute = "nuvio.tv.settings.playback.dualLayerRoute"
    static let foldsDolbyVisionFEL = "nuvio.tv.settings.playback.foldsDolbyVisionFEL"
    static let preferHDR10Plus = "nuvio.tv.settings.playback.preferHDR10Plus"
    static let lowResUpscaling = "nuvio.tv.settings.playback.lowResUpscaling"
    static let upscaleScaler = "nuvio.tv.settings.playback.upscaleScaler"
    static let losslessAudioBridge = "nuvio.tv.settings.playback.losslessAudioBridge"
    static let preserveSubwooferBassInStereo = "nuvio.tv.settings.playback.preserveSubwooferBassInStereo"
    static let loudnessNormalizer = "nuvio.tv.settings.playback.loudnessNormalizer"
    static let loudnessTargetPreset = "nuvio.tv.settings.playback.loudnessTargetPreset"
    static let playerEngine = "nuvio.tv.settings.playback.playerEngine"
    static let trickplayServer = "nuvio.tv.settings.playback.trickplayServer"
    static let externalPlayer = "nuvio.tv.settings.playback.externalPlayer"
    static let smartStreamSelection = "nuvio.tv.settings.playback.smartStreamSelection"
    static let reuseLastLink = "nuvio.tv.settings.playback.reuseLastLink"
    static let reuseLastLinkCacheHours = "nuvio.tv.settings.playback.reuseLastLinkCacheHours"
    static let rememberLastSourceFocus = "nuvio.tv.settings.playback.rememberLastSourceFocus"
    static let smartStreamUseTopResult = "nuvio.tv.settings.playback.smartStreamUseTopResult"
    static let smartStreamQuality = "nuvio.tv.settings.playback.smartStreamQuality"
    static let smartSubtitleMatching = "nuvio.tv.settings.playback.smartSubtitleMatching"
    static let backgroundStreamPreFetch = "nuvio.tv.settings.playback.backgroundStreamPreFetch"
    static let cachedOnlyStreams = "nuvio.tv.settings.playback.cachedOnlyStreams"
    static let preferHardwareDecodedStreams = "nuvio.tv.settings.playback.preferHardwareDecodedStreams"
    static let preserveAddonStreamOrder = "nuvio.tv.settings.playback.preserveAddonStreamOrder"
    static let streamSortOption = "nuvio.tv.settings.playback.streamSortOption"
    /// Local picker preference; the shared stream sort contract does not know this mode.
    static let recommendedStreamSort = "nuvio.tv.streamPicker.recommendedSort"
    static let streamBadgeRules = "nuvio.tv.settings.playback.streamBadgeRules"
    static let showFileSizeBadges = "nuvio.tv.settings.playback.showFileSizeBadges"
    static let showAddonLogo = "nuvio.tv.settings.playback.showAddonLogo"
    static let streamNuvioBadges = "nuvio.tv.settings.playback.streamNuvioBadges"
    static let streamBadgePlacement = "nuvio.tv.settings.playback.streamBadgePlacement"
    static let streamListTextScale = "nuvio.tv.settings.playback.streamListTextScale"
    static let streamListCardSize = "nuvio.tv.settings.playback.streamListCardSize"
    static let streamListWidth = "nuvio.tv.settings.playback.streamListWidth"
    static let streamListNameLines = "nuvio.tv.settings.playback.streamListNameLines"
    static let streamListDescriptionLines = "nuvio.tv.settings.playback.streamListDescriptionLines"
    static let streamListEpisodeHeader = "nuvio.tv.settings.playback.streamListEpisodeHeader"
    static let streamListExpandFocused = "nuvio.tv.settings.playback.streamListExpandFocused"
    static let streamListHideFileSize = "nuvio.tv.settings.playback.streamListHideFileSize"
    static let streamListHideAddonName = "nuvio.tv.settings.playback.streamListHideAddonName"
    static let streamListHideDescription = "nuvio.tv.settings.playback.streamListHideDescription"
    static let streamListSymbolIcons = "nuvio.tv.settings.playback.streamListSymbolIcons"
    static let streamListDetailSize = "nuvio.tv.settings.playback.streamListDetailSize"
    static let streamListBadgeSize = "nuvio.tv.settings.playback.streamListBadgeSize"
    static let streamListLogoSize = "nuvio.tv.settings.playback.streamListLogoSize"
    static let streamListSpacing = "nuvio.tv.settings.playback.streamListSpacing"
    static let streamListHeight = "nuvio.tv.settings.playback.streamListHeight"
    static let autoPlayNext = "nuvio.tv.settings.playback.autoPlayNext"
    static let autoPlayNextCountdown = "nuvio.tv.settings.playback.autoPlayNextCountdown"
    static let autoSkipIntro = "nuvio.tv.settings.playback.autoSkipIntro"
    static let autoSkipRecap = "nuvio.tv.settings.playback.autoSkipRecap"
    static let autoSkipOutro = "nuvio.tv.settings.playback.autoSkipOutro"
    static let autoSkipMovieCredits = "nuvio.tv.settings.playback.autoSkipMovieCredits"
    static let streamAutoPlayPreferBingeGroup = "nuvio.tv.settings.playback.streamAutoPlayPreferBingeGroup"
    static let streamAutoPlayReuseBingeGroup = "nuvio.tv.settings.playback.streamAutoPlayReuseBingeGroup"
    static let postPlayRecommendationsEnabled = "nuvio.tv.settings.playback.postPlayRecommendationsEnabled"
    static let trailersEnabled = "nuvio.tv.settings.playback.trailersEnabled"
    static let backgroundTrailersEnabled = "nuvio.tv.settings.playback.backgroundTrailersEnabled"
    static let trailerPreviewSound = "nuvio.tv.settings.playback.trailerPreviewSound"
    static let trailerSound = "nuvio.tv.settings.playback.trailerSound"
    static let trailerDelay = "nuvio.tv.settings.playback.trailerDelay"
    static let trailerSource = "nuvio.tv.settings.playback.trailerSource"
    static let trailerLanguage = "nuvio.tv.settings.playback.trailerLanguage"
    static let focusedPosterBackdropEnabled = "nuvio.tv.settings.playback.focusedPosterBackdropEnabled"
    static let focusedPosterBackdropDelay = "nuvio.tv.settings.playback.focusedPosterBackdropDelay"
    static let audioLanguage = "nuvio.tv.settings.playback.audioLanguage"
    static let subtitleLanguages = "nuvio.tv.settings.playback.subtitleLanguages"
    static let subtitleLanguage = "nuvio.tv.settings.playback.subtitleLanguage"
    static let subtitleLanguageSecondary = "nuvio.tv.settings.playback.subtitleLanguage.secondary"
    static let subtitleLanguageTertiary = "nuvio.tv.settings.playback.subtitleLanguage.tertiary"
    static let forcedSubtitles = "nuvio.tv.settings.playback.forcedSubtitles"
    static let preferExternalSubtitles = "nuvio.tv.settings.playback.preferExternalSubtitles"
    static let preferredSubtitleFormat = "nuvio.tv.settings.playback.preferredSubtitleFormat"
    static let subtitleSize = "nuvio.tv.settings.playback.subtitleSize"
    static let frameRateMatching = "nuvio.tv.settings.playback.frameRateMatching"
    static let networkCache = "nuvio.tv.settings.playback.networkCache"
    static let hybridDiskCacheEnabled = "nuvio.tv.settings.playback.hybridDiskCacheEnabled"
    static let hybridDiskCacheLimitGB = "nuvio.tv.settings.playback.hybridDiskCacheLimitGB"
    static let playbackTrackSelections = "nuvio.tv.settings.playback.trackSelections"
    static let showAudioLanguages = "nuvio.tv.settings.playback.showAudioLanguages"
    static let externalPlayerForwardSubtitles = "nuvio.tv.settings.playback.externalPlayerForwardSubtitles"
    static let assOverrideMode = "nuvio.tv.settings.playback.assOverrideMode"
    static let playerShowPiP = "nuvio.tv.settings.playback.showPiP"
    static let playerShowEpisodes = "nuvio.tv.settings.playback.showEpisodes"
    static let playerShowSources = "nuvio.tv.settings.playback.showSources"
    static let playerShowSubtitles = "nuvio.tv.settings.playback.showSubtitles"
    static let playerShowAudio = "nuvio.tv.settings.playback.showAudio"
    static let playerShowSpeed = "nuvio.tv.settings.playback.showSpeed"
    static let playerShowFinishTime = "nuvio.tv.settings.playback.showFinishTime"
    static let shuffleAllSeries = "nuvio.tv.settings.playback.shuffleAllSeries"
    /// JSON `[String]` of player transport button ids in preferred order.
    static let playerButtonOrder = "nuvio.tv.settings.playback.playerButtonOrder"
    /// JSON `[String]` of InSight tab ids in preferred order.
    static let sceneTabOrder = "nuvio.tv.settings.playback.sceneTabOrder"
    /// JSON `[String]` of InSight tab ids hidden from the panel.
    static let sceneTabDisabled = "nuvio.tv.settings.playback.sceneTabDisabled"
    static let seekPreviewEnabled = "nuvio.tv.settings.playback.seekPreviewEnabled"
    static let seekPreviewBeyondBuffer = "nuvio.tv.settings.playback.seekPreviewBeyondBuffer"
    /// Seekr (seekr.tv) API key for seek previews; stored in this profile's Keychain.
    static let seekrApiKey = "nuvio.tv.settings.playback.seekrApiKey"
    /// Whether Seekr is asked at all (on by default); the key stays saved while it is off.
    static let seekrEnabled = "nuvio.tv.settings.playback.seekrEnabled"
    /// The opening's and the ending's color on the timeline ("#RRGGBB", see `PlaybackChapters.colorChoices`).
    static let timelineOpeningColor = "nuvio.tv.settings.playback.timelineOpeningColor"
    static let timelineEndingColor = "nuvio.tv.settings.playback.timelineEndingColor"
    /// Whether the opening and the ending are colored on the timeline (off by default).
    static let timelineSegmentsEnabled = "nuvio.tv.settings.playback.timelineSegmentsEnabled"
    /// Legacy preference retained for compatibility; seeking snap is always enabled.
    static let timelineSnapEnabled = "nuvio.tv.settings.playback.timelineSnapEnabled"
    /// AutoSubSync: line add-on subtitles up with the video's embedded subtitles (off by default).
    static let subtitleAutoSync = "nuvio.tv.settings.playback.subtitleAutoSync"
    /// Corrections up to this many milliseconds keep the subtitle's own timing.
    static let subtitleAutoSyncToleranceMs = "nuvio.tv.settings.playback.subtitleAutoSyncToleranceMs"
    static let showLoadingStatus = "nuvio.tv.settings.playback.showLoadingStatus"
    static let audioDelayPersistEnabled = "nuvio.tv.settings.playback.audioDelayPersistEnabled"
    static let persistentAudioDelayMs = "nuvio.tv.settings.playback.persistentAudioDelayMs"
    static let sceneFeatureEnabled = "nuvio.tv.settings.playback.sceneFeatureEnabled"

    static let fastNavigation = "nuvio.tv.settings.advanced.fastNavigation"
    static let smoothFocus = "nuvio.tv.settings.advanced.smoothFocus"
    static let playbackDiagnostics = "nuvio.tv.settings.advanced.playbackDiagnostics"
    static let playbackDebug = "nuvio.tv.settings.advanced.playbackDebug"
    static let focusHighlighter = "nuvio.tv.settings.advanced.focusHighlighter"
    static let iCloudSyncEnabled = "nuvio.tv.settings.advanced.iCloudSyncEnabled"
    static let iCloudLastSyncDate = "nuvio.tv.settings.advanced.iCloudLastSyncDate"
    static let simklAccessToken = "nuvio.tv.settings.integrations.simklAccessToken"
    static let simklRefreshToken = "nuvio.tv.settings.integrations.simklRefreshToken"
    static let wetrakrAccessToken = "nuvio.tv.settings.integrations.wetrakrAccessToken"
    static let wetrakrRefreshToken = "nuvio.tv.settings.integrations.wetrakrRefreshToken"

    /// Credentials and device acknowledgements must remain on this Apple TV
    /// and never enter the account settings payload.
    static let deviceLocal = Set([
        traktConnected, traktClientID, traktClientSecret, traktRedirectURI, simklClientID, wetrakrClientID, wetrakrClientSecret, wetrakrConnected, aiSubtitlesGeminiAPIKey,
        tmdbApiKey, mdbListApiKey, debridApiKey, torboxAccessToken, premiumizeAccessToken, realDebridAccessToken, seekrApiKey,
        simklAccessToken, simklRefreshToken, wetrakrAccessToken, wetrakrRefreshToken,
        p2pConsentAccepted, iCloudSyncEnabled, iCloudLastSyncDate, tmdbFollowAppLanguage,
        // How Back leaves the app belongs to this Apple TV. The other apps
        // have no such setting.
        doubleBackToExit,
        aniListClientID, malClientID
    ])

    /// Synced through the dedicated `addons` table and `sync_push_addons` RPC,
    /// never through the generic `tvos_settings` blob or iCloud KVS. Keeping
    /// them out of generic settings sync prevents a stale or empty settings blob
    /// or iCloud payload from overwriting a profile's installed add-ons.
    static let syncedViaAddonRPC = Set([
        streamAddonManifestURL,
        streamAddonManifestURLs,
        streamAddonManifestStates
    ])

    static let all = [
        profileName, profilePinEnabled, profileAutoSelectLast, profileRequireSelectionAfterBackground,
        accountSyncWatchState,
        theme, bodyColor, font, language, amoled, amoledSurfaces, reduceMotion,
        homeLayout, sidebarClockFormat, gridRows, gridItemsPerRow, catalogAutoRefreshInterval, homeCatalogShowType, heroEnabled, heroCatalogs, fullscreenHeroBackdrop, homeHeroRatingSource, homeHeroRatingsEnabled, posterLabels, continueWatchingLabels, catalogAddonNames, landscapePosters, customPosterURLPattern, customPosterEnabledScreens, discoverLocation,
        searchStyle, preferAddonArtworkInSearch,
        continueWatchingVisible, continueWatchingLandscape, continueWatchingSort, upNextFromFurthestEpisode, showUnairedNextUp, continueWatchingEpisodeRatings, continueWatchingBlurNextUp,
        showCalendarTab, showSurpriseMeTab, surpriseMeUseTMDB, surpriseMeUseTrackers, surpriseMeContent, surpriseMeAIProvider, surpriseMeAIModel, aiCatalogMovies, aiCatalogSeries, aiCatalogAnimeMovies, aiCatalogAnimeSeries, showWatchPartyTab, useTopNavigation, homeCalendarToday, calendarFilter, calendarHideSpoilers, calendarCheckAvailability, calendarTvmazeTimes, calendarAniList, calendarAniListPlanning,
        cardCornerRadius, cardSize, liquidGlassCards,
        hideUnreleased, showFullDates, detailsActionsBelowInfo, detailsFocusedButtonTitle, detailsShowParentalGuide,
        detailsSectionOrder, detailsSectionDisabled,
        blurUnwatchedEpisodes, hideUnwatchedEpisodeDescriptions, hideUnwatchedEpisodeTitles, revealNextEpisodeSpoilers,
        traktConnected, traktClientID, traktClientSecret, traktRedirectURI,
        traktContinueWatchingDaysCap, traktShowMetaComments,
        traktWatchProgressSource, watchProgressSourceChosenByUser,
        nuvioSyncScrobbleEnabled, traktScrobbleEnabled, simklScrobbleEnabled, mdbListScrobbleEnabled, wetrakrScrobbleEnabled,
        traktLibrarySourceMode, traktMoreLikeThisSource,
        simklClientID, simklAccessToken, simklRefreshToken, simklPlanToWatchHomeCatalogs,
        wetrakrClientID, wetrakrClientSecret, wetrakrAccessToken, wetrakrRefreshToken, wetrakrConnected,
        tmdbEnabled, tmdbApiKey, tmdbLanguage, tmdbFollowAppLanguage,
        tmdbUseTrailers, tmdbUseArtwork, tmdbUseBasicInfo, tmdbUseDetails, tmdbUseCredits,
        tmdbUseProductions, tmdbUseNetworks, tmdbUseEpisodes, tmdbUseSeasonPosters,
        tmdbUseMoreLikeThis, tmdbUseCollections, tmdbApplyToHome,
        aniListEnabled, aniListTitleLanguage, aniListSeasonMode, aniListHomeRows, aniListSearch,
        aniListHideCinemetaDuplicates, aniListEpisodeDetails, aniListAdult,
        aniListClientID, aniListScrobble, aniListScrobbleCinemeta, aniListListRows, aniListOtherAddons, aniListCatalogs,
        malEnabled, malClientID, malEpisodeRatings, malScrobble, malAdult, malCatalogs, malDetailsButton, aniListDetailsButton, malPlusStatus, aniListPlusStatus, malSeriesScore, aniListScore,
        malTitles, malSearch, aniListFindInMenu, malFindInMenu,
        kitsuEnabled, kitsuCatalogs, kitsuSearch, kitsuAdult, kitsuScrobble, kitsuDetailsButton, kitsuScore, kitsuFindInMenu,
        aniListReviews, malReviews,
        mdbListEnabled, mdbListApiKey, mdbListUseImdb, mdbListUseTmdb,
        mdbListUseTomatoes, mdbListUseMetacritic, mdbListUseTrakt,
        mdbListUseLetterboxd, mdbListUseAudience,
        mdbListUseMyAnimeList, mdbListUseTvdb,
        debridProvider, debridApiKey, debridEnabled, p2pEnabled, p2pConsentAccepted, nativeIPTVEnabled,
        p2pHideTorrentStats, p2pCacheLimitGB, cloudLibraryEnabled,
        torboxAccessToken, premiumizeAccessToken, realDebridAccessToken,
        aiSubtitlesEnabled, aiSubtitlesProvider, aiSubtitlesGeminiAPIKey, aiSubtitlesGeminiModel,
        aiSubtitlesOpenRouterModel,
        aiSubtitlesTargetLanguage, aiSubtitlesAutoSelect, aiSubtitlesStripHearingImpaired,
        streamAddonManifestURL, streamAddonManifestURLs,
        streamAddonManifestStates,
        cinemetaDisabled, deletedLocalAddons,
        smbServers, smbLibraryIndex, smbLocalRowEnabled,
        jellyfinServers, jellyfinLibraryIndex, jellyfinLocalRowEnabled,
        plexServers, plexAccountName, plexLocalRowEnabled,
        playerEngine, trueHDSpatialAudio, preferDualLayerDolbyVision, dualLayerRoute, foldsDolbyVisionFEL, preferHDR10Plus, lowResUpscaling, upscaleScaler, losslessAudioBridge, preserveSubwooferBassInStereo, loudnessNormalizer, loudnessTargetPreset, trickplayServer, externalPlayer, smartStreamSelection, reuseLastLink, reuseLastLinkCacheHours, rememberLastSourceFocus, smartStreamUseTopResult, smartStreamQuality, smartSubtitleMatching,
        backgroundStreamPreFetch,
        cachedOnlyStreams, preferHardwareDecodedStreams, preserveAddonStreamOrder, streamSortOption, streamBadgeRules, showFileSizeBadges, showAddonLogo, streamNuvioBadges, streamBadgePlacement,
        streamListTextScale, streamListCardSize, streamListWidth, streamListNameLines, streamListDescriptionLines, streamListEpisodeHeader, streamListExpandFocused, streamListHideFileSize,
        streamListHideAddonName, streamListHideDescription, streamListSymbolIcons,
        streamListDetailSize, streamListBadgeSize, streamListLogoSize, streamListSpacing, streamListHeight,
        autoPlayNext, autoPlayNextCountdown, autoSkipIntro, autoSkipRecap, autoSkipOutro, autoSkipMovieCredits, streamAutoPlayPreferBingeGroup, streamAutoPlayReuseBingeGroup, postPlayRecommendationsEnabled, trailersEnabled, backgroundTrailersEnabled, trailerPreviewSound, trailerSound, trailerDelay, trailerSource, trailerLanguage,
        focusedPosterBackdropEnabled, focusedPosterBackdropDelay, audioLanguage,
        subtitleLanguages, subtitleLanguage, subtitleLanguageSecondary, subtitleLanguageTertiary,
        forcedSubtitles, preferExternalSubtitles, preferredSubtitleFormat, subtitleSize, frameRateMatching, networkCache, hybridDiskCacheEnabled, hybridDiskCacheLimitGB, playbackTrackSelections, showAudioLanguages,
        externalPlayerForwardSubtitles, assOverrideMode,
        playerShowPiP, playerShowEpisodes, playerShowSources, playerShowSubtitles, playerShowAudio, playerShowSpeed, playerShowFinishTime, shuffleAllSeries, playerButtonOrder, seekPreviewEnabled, seekPreviewBeyondBuffer, seekrApiKey, seekrEnabled, showLoadingStatus,
        timelineOpeningColor, timelineEndingColor, timelineSegmentsEnabled, timelineSnapEnabled,
        subtitleAutoSync, subtitleAutoSyncToleranceMs,
        audioDelayPersistEnabled, persistentAudioDelayMs,
        sceneFeatureEnabled, sceneTabOrder, sceneTabDisabled,
        fastNavigation, smoothFocus, playbackDiagnostics, playbackDebug, focusHighlighter,
        iCloudSyncEnabled, iCloudLastSyncDate
    ] + SubtitleStyleKey.all
}
