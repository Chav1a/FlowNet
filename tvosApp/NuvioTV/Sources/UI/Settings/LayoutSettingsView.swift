import SwiftUI

struct LayoutDiscoverySettingsView: View {
    let accentColor: Color

    @AppStorage(SettingsKey.homeLayout) private var homeLayout = "Modern"
    @AppStorage(SettingsKey.gridRows) private var gridRows = TVHomeGridLayout.defaultRows
    @AppStorage(SettingsKey.gridItemsPerRow) private var gridItemsPerRow = TVHomeGridLayout.defaultItemsPerRow
    @AppStorage(SettingsKey.heroEnabled) private var heroEnabled = true
    @AppStorage(SettingsKey.heroCatalogs) private var heroCatalogsData = Data()
    @AppStorage(SettingsKey.fullscreenHeroBackdrop) private var fullscreenHeroBackdrop = true
    @AppStorage(SettingsKey.ambientMode) private var ambientMode = false
    @AppStorage(SettingsKey.homeHeroRatingsEnabled) private var homeHeroRatingsEnabled = true
    @AppStorage(SettingsKey.posterLabels) private var posterLabels = false
    @AppStorage(SettingsKey.continueWatchingLabels) private var continueWatchingLabels = CardLabelVisibility.always.rawValue
    @AppStorage(SettingsKey.catalogAddonNames) private var catalogAddonNames = true
    @AppStorage(SettingsKey.landscapePosters) private var landscapePosters = false
    @AppStorage(SettingsKey.discoverLocation) private var discoverLocation = "Search"
    @AppStorage(SettingsKey.searchStyle) private var searchStyle = "Netflix"
    @AppStorage(SettingsKey.preferAddonArtworkInSearch) private var preferAddonArtworkInSearch = true
    @AppStorage(SettingsKey.continueWatchingVisible) private var continueWatchingVisible = true
    @AppStorage(SettingsKey.continueWatchingLandscape) private var continueWatchingLandscape = false
    @AppStorage(SettingsKey.continueWatchingSort) private var continueWatchingSort = "Default"
    @AppStorage(SettingsKey.upNextFromFurthestEpisode) private var upNextFromFurthestEpisode = true
    @AppStorage(SettingsKey.showUnairedNextUp) private var showUnairedNextUp = true
    @AppStorage(SettingsKey.continueWatchingEpisodeRatings) private var continueWatchingEpisodeRatings = AddonRatingsService.defaultEpisodeRatingsOption
    @AppStorage(SettingsKey.continueWatchingBlurNextUp) private var continueWatchingBlurNextUp = false
    @AppStorage(SettingsKey.blurUnwatchedEpisodes) private var blurUnwatchedEpisodes = false
    @AppStorage(SettingsKey.hideUnwatchedEpisodeDescriptions) private var hideUnwatchedEpisodeDescriptions = false
    @AppStorage(SettingsKey.hideUnwatchedEpisodeTitles) private var hideUnwatchedEpisodeTitles = false
    @AppStorage(SettingsKey.revealNextEpisodeSpoilers) private var revealNextEpisodeSpoilers = false
    @AppStorage(SettingsKey.homeCalendarToday) private var homeCalendarToday = true
    @AppStorage(SettingsKey.hideUnreleased) private var hideUnreleased = false
    @AppStorage(SettingsKey.showFullDates) private var showFullDates = true
    @AppStorage(SettingsKey.focusedPosterBackdropEnabled) private var focusedPosterBackdropEnabled = true
    @AppStorage(SettingsKey.focusedPosterBackdropDelay) private var focusedPosterBackdropDelay = 3
    @AppStorage(SettingsKey.detailsActionsBelowInfo) private var detailsActionsBelowInfo = false
    @AppStorage(SettingsKey.detailsFocusedButtonTitle) private var detailsFocusedButtonTitle = DetailsActionButtonLook.focusedButtonTitleByDefault
    @AppStorage(SettingsKey.detailsShowParentalGuide) private var detailsShowParentalGuide = false
    @State private var showingHomeCatalogOrderSettings = false
    @State private var showingCollectionsSettings = false
    @State private var showingDetailsSectionsSettings = false
    @State private var showingStreamListEditor = false
    @State private var streamListSummary = StreamListStyle.current().summary
    @State private var homeCatalogSummaryCount = 0
    @State private var collectionsSummaryCount = 0
    @State private var detailsSectionsActiveCount = TVDetailsSectionOrder.activeSectionCount()

    /// Classic was never a distinct layout (behaved like Modern).
    private let layouts = ["Modern", "Grid View", "Compact"]
    // Search is the only screen that currently hosts the full Discover surface.
    // Do not offer Home/Library as dead selections that merely hide Discover.
    private let discoverLocations = ["Search", "Off"]
    private let searchStyles = ["Netflix", "Classic", "Native", "Grid"]
    private let continueWatchingSorts = ["Default", "Streaming Style", "Separate Upcoming Row"]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(
                title: L10n.string("tvos_layout_home", fallback: "Home Layout"),
                subtitle: L10n.string(
                    "tvos_layout_home_subtitle",
                    fallback: "How the home screen presents rows and artwork"
                )
            ) {
                HomeLayoutLivePreview(
                    layout: homeLayout,
                    heroEnabled: heroEnabled,
                    fullscreenHeroBackdrop: fullscreenHeroBackdrop,
                    heroRatingsEnabled: homeHeroRatingsEnabled,
                    posterLabels: posterLabels,
                    catalogAddonNames: catalogAddonNames,
                    landscapePosters: landscapePosters,
                    gridRows: gridRows,
                    gridItemsPerRow: gridItemsPerRow,
                    accentColor: accentColor
                )

                SettingsOptionRow(
                    title: L10n.string("tvos_layout_layout", fallback: "Layout"),
                    subtitle: L10n.string(
                        "tvos_layout_layout_subtitle",
                        fallback: "Modern and Compact use rows; Grid View shows each catalog in a poster grid"
                    ),
                    selection: $homeLayout,
                    options: layouts,
                    accentColor: accentColor
                )
                .settingsEntryAnchor()
                .onAppear {
                    if homeLayout == "Classic" { homeLayout = "Modern" }
                }

                SettingsToggleRow(
                    title: L10n.string("tvos_layout_hero", fallback: "Hero Section"),
                    subtitle: L10n.string(
                        "tvos_layout_hero_subtitle",
                        fallback: "Show featured artwork above catalog rows"
                    ),
                    isOn: $heroEnabled,
                    accentColor: accentColor
                )

                if homeLayout == "Grid View" {
                    HeroCatalogSelectionRow(
                        selectionData: $heroCatalogsData,
                        accentColor: accentColor
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))

                    SettingsStepperRow(
                        title: L10n.string(
                            "tvos_layout_grid_rows",
                            fallback: "Grid Rows"
                        ),
                        subtitle: L10n.string(
                            "tvos_layout_grid_rows_subtitle",
                            fallback: "Number of movie and TV show rows displayed per catalog (1–10)"
                        ),
                        value: $gridRows,
                        range: TVHomeGridLayout.minRows...TVHomeGridLayout.maxRows,
                        step: 1,
                        suffix: gridRows == 1 ? " row" : " rows",
                        accentColor: accentColor
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))

                    SettingsStepperRow(
                        title: L10n.string(
                            "tvos_layout_grid_items_per_row",
                            fallback: "Grid Items Per Row"
                        ),
                        subtitle: L10n.string(
                            "tvos_layout_grid_items_per_row_subtitle",
                            fallback: "Choose 4–20 items per row, or See All to show and page through the full catalog."
                        ),
                        value: $gridItemsPerRow,
                        range: TVHomeGridLayout.minItemsPerRow...TVHomeGridLayout.seeAllItemsPerRow,
                        step: 1,
                        suffix: " items",
                        accentColor: accentColor,
                        displayValue: TVHomeGridLayout.showsAllItems(itemsPerRow: gridItemsPerRow)
                            ? L10n.string("action_see_all", fallback: "See All")
                            : "\(gridItemsPerRow) items"
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                SettingsToggleRow(
                    title: L10n.string(
                        "layout_fullscreen_hero_backdrop",
                        fallback: "Fullscreen Hero Backdrop"
                    ),
                    subtitle: L10n.string(
                        "layout_fullscreen_hero_backdrop_sub",
                        fallback: "Expand the hero backdrop to fill the entire screen."
                    ),
                    isOn: $fullscreenHeroBackdrop,
                    accentColor: accentColor
                )
                .opacity(heroEnabled ? 1 : 0.46)
                .disabled(!heroEnabled)

                SettingsToggleRow(
                    title: L10n.string("layout_ambient_mode", fallback: "Ambient Mode"),
                    subtitle: L10n.string(
                        "layout_ambient_mode_sub",
                        fallback: "After a minute without using the remote on Home, show a slideshow of backdrops from your catalogs. The Apple TV screensaver still starts at its usual time."
                    ),
                    isOn: $ambientMode,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_layout_hero_ratings", fallback: "Hero Ratings"),
                    subtitle: L10n.string(
                        "tvos_layout_hero_ratings_subtitle",
                        fallback: "Show enabled rating providers in the order set in Rating Providers & Order"
                    ),
                    isOn: $homeHeroRatingsEnabled,
                    accentColor: accentColor
                )
                .opacity(heroEnabled ? 1 : 0.46)
                .disabled(!heroEnabled)

                SettingsOptionRow(
                    title: L10n.string("tvos_layout_continue_labels", fallback: "Continue Watching Labels"),
                    subtitle: L10n.string("tvos_layout_continue_labels_subtitle",
                                          fallback: "When episode, time-left, and next-up labels appear on cards"),
                    selection: $continueWatchingLabels,
                    options: CardLabelVisibility.allCases.map(\.rawValue),
                    accentColor: accentColor,
                    optionLabel: { L10n.optionLabel(CardLabelVisibility(rawValue: $0)?.label ?? $0) }
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_layout_poster_labels", fallback: "Poster Labels"),
                    subtitle: L10n.string(
                        "tvos_layout_poster_labels_subtitle",
                        fallback: "Show titles below poster cards"
                    ),
                    isOn: $posterLabels,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_layout_catalog_addon_names",
                        fallback: "Catalog Add-on Names"
                    ),
                    subtitle: L10n.string(
                        "tvos_layout_catalog_addon_names_subtitle",
                        fallback: "Show source add-on names beside catalog titles"
                    ),
                    isOn: $catalogAddonNames,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("layout_landscape_posters", fallback: "Landscape Posters"),
                    subtitle: L10n.string(
                        "layout_landscape_posters_sub",
                        fallback: "Switch between portrait and landscape cards for Modern view."
                    ),
                    isOn: $landscapePosters,
                    accentColor: accentColor
                )

            }

            SettingsGroup(
                title: L10n.string("tvos_settings_focused_poster", fallback: "Focused Poster"),
                subtitle: L10n.string(
                    "tvos_settings_focused_poster_description",
                    fallback: "Expand focused posters into backdrop cards"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_expand_focused_poster_to_backdrop",
                        fallback: "Expand Focused Poster to Backdrop"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_expand_focused_poster_after_idle_delay",
                        fallback: "Expand focused poster after idle delay"
                    ),
                    isOn: $focusedPosterBackdropEnabled,
                    accentColor: accentColor
                )

                SettingsStepperRow(
                    title: L10n.string(
                        "tvos_settings_backdrop_expand_delay",
                        fallback: "Backdrop Expand Delay"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_how_long_before_expanding_focused_cards",
                        fallback: "How long to wait before expanding focused cards"
                    ),
                    value: $focusedPosterBackdropDelay,
                    range: 0...10,
                    step: 1,
                    suffix: "s",
                    accentColor: accentColor
                )
                .opacity(focusedPosterBackdropEnabled ? 1 : 0.46)
                .disabled(!focusedPosterBackdropEnabled)
            }

            SettingsFeatureSummaryCard(
                featureName: L10n.string("tvos_settings_home_catalogs", fallback: "Home Catalogs"),
                status: settingsCountSummary(homeCatalogSummaryCount, singular: "catalog row", plural: "catalog rows"),
                actionSubtitle: L10n.string("tvos_settings_home_catalogs_open_subtitle", fallback: "Reorder, refresh, and manage Home catalog rows"),
                accentColor: accentColor
            ) {
                showingHomeCatalogOrderSettings = true
            }

            SettingsFeatureSummaryCard(
                featureName: L10n.string("tmdb_collections_title", fallback: "Collections"),
                status: settingsCountSummary(collectionsSummaryCount, singular: "collection", plural: "collections"),
                actionSubtitle: L10n.string("tvos_settings_collections_open_subtitle", fallback: "Create, organize, import, and export collections"),
                accentColor: accentColor
            ) {
                showingCollectionsSettings = true
            }

            SettingsGroup(
                title: L10n.string("layout_section_continue_watching", fallback: "Continue Watching"),
                subtitle: L10n.string(
                    "layout_section_continue_watching_desc",
                    fallback: "Settings for the Continue Watching section."
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_continue_watching_row", fallback: "Continue Watching Row"),
                    subtitle: L10n.string(
                        "tvos_layout_continue_watching_subtitle",
                        fallback: "Show or hide the Continue Watching row on the Home screen"
                    ),
                    isOn: $continueWatchingVisible,
                    accentColor: accentColor
                )
                .onChange(of: continueWatchingVisible) { _, _ in
                    NotificationCenter.default.post(name: TraktSettingsStore.continueWatchingChangedNotification, object: nil)
                    NotificationCenter.default.post(name: ContinueWatchingStore.changedNotification, object: nil)
                }

                SettingsToggleRow(
                    title: L10n.string("layout_cw_landscape", fallback: "Landscape Cards"),
                    subtitle: L10n.string(
                        "layout_cw_landscape_sub",
                        fallback: "Show Continue Watching cards in wide landscape format"
                    ),
                    isOn: $continueWatchingLandscape,
                    accentColor: accentColor
                )
                .opacity(continueWatchingVisible ? 1 : 0.46)
                .disabled(!continueWatchingVisible)
                .onChange(of: continueWatchingLandscape) { _, _ in
                    NotificationCenter.default.post(name: TraktSettingsStore.continueWatchingChangedNotification, object: nil)
                    NotificationCenter.default.post(name: ContinueWatchingStore.changedNotification, object: nil)
                }

                SettingsOptionRow(
                    title: L10n.string("layout_cw_sort_mode", fallback: "Sort Order"),
                    subtitle: L10n.string(
                        "layout_cw_sort_mode_sub",
                        fallback: "How Continue Watching items are arranged"
                    ),
                    selection: $continueWatchingSort,
                    options: continueWatchingSorts,
                    accentColor: accentColor
                )
                .opacity(continueWatchingVisible ? 1 : 0.46)
                .disabled(!continueWatchingVisible)
                .onAppear {
                    if !continueWatchingSorts.contains(continueWatchingSort) {
                        continueWatchingSort = "Default"
                    }
                }
                .onChange(of: continueWatchingSort) { _, _ in
                    NotificationCenter.default.post(name: TraktSettingsStore.continueWatchingChangedNotification, object: nil)
                    NotificationCenter.default.post(name: ContinueWatchingStore.changedNotification, object: nil)
                }

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_layout_up_next_furthest",
                        fallback: "Up Next From Furthest Episode"
                    ),
                    subtitle: L10n.string(
                        "tvos_layout_up_next_furthest_subtitle",
                        fallback: "Show the next episode after the furthest one watched. Turn off for rewatches to follow the most recently watched episode."
                    ),
                    isOn: $upNextFromFurthestEpisode,
                    accentColor: accentColor
                )
                .opacity(continueWatchingVisible ? 1 : 0.46)
                .disabled(!continueWatchingVisible)

                SettingsToggleRow(
                    title: L10n.string("tvos_layout_show_unaired", fallback: "Show Unaired Next Up"),
                    subtitle: L10n.string(
                        "tvos_layout_show_unaired_subtitle",
                        fallback: "Keep upcoming episodes in Continue Watching with their air date"
                    ),
                    isOn: $showUnairedNextUp,
                    accentColor: accentColor
                )
                .opacity(continueWatchingVisible ? 1 : 0.46)
                .disabled(!continueWatchingVisible)

                SettingsOptionRow(
                    title: L10n.string("tvos_layout_episode_ratings", fallback: "Episode Ratings"),
                    subtitle: L10n.string(
                        "tvos_layout_episode_ratings_subtitle",
                        fallback: "Show individual episode ratings instead of series ratings for in-progress and upcoming titles"
                    ),
                    selection: $continueWatchingEpisodeRatings,
                    options: AddonRatingsService.episodeRatingsOptions,
                    accentColor: accentColor
                )
                .opacity(continueWatchingVisible ? 1 : 0.46)
                .disabled(!continueWatchingVisible)
                .onAppear {
                    continueWatchingEpisodeRatings = AddonRatingsService.episodeRatingsChoice()
                }
                .onChange(of: continueWatchingEpisodeRatings) { _, newValue in
                    AddonRatingsService.setEpisodeRatingsChoice(newValue)
                }

                SettingsToggleRow(
                    title: L10n.string(
                        "settings_continue_watching_blur_next_up_title",
                        fallback: "Blur Next Up Artwork"
                    ),
                    subtitle: L10n.string(
                        "settings_continue_watching_blur_next_up_description",
                        fallback: "Blur episode thumbnails in Continue Watching for episodes you haven't started yet"
                    ),
                    isOn: $continueWatchingBlurNextUp,
                    accentColor: accentColor
                )
                .opacity(continueWatchingVisible ? 1 : 0.46)
                .disabled(!continueWatchingVisible)
            }

            SettingsGroup(
                title: L10n.string("nav_calendar", fallback: "Calendar"),
                subtitle: L10n.string(
                    "settings_calendar_home_subtitle",
                    fallback: "Rows on the Home screen from your calendar"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("settings_calendar_today_row", fallback: "Today Row"),
                    subtitle: L10n.string(
                        "settings_calendar_today_row_subtitle",
                        fallback: "Episodes, anime and movies from your library that come out today. Uses TMDB."
                    ),
                    isOn: $homeCalendarToday,
                    accentColor: accentColor
                )
            }

            SettingsGroup(
                title: L10n.string("tvos_layout_discovery", fallback: "Discovery"),
                subtitle: L10n.string(
                    "tvos_layout_discovery_subtitle",
                    fallback: "Visibility rules for discovery and continue watching"
                )
            ) {
                SettingsOptionRow(
                    title: L10n.string("tvos_layout_search_style", fallback: "Search Style"),
                    subtitle: L10n.string(
                        "tvos_layout_search_style_subtitle",
                        fallback: "Netflix uses the built-in tvOS keyboard with a title list beside the posters; Classic uses the system keyboard over a full-width grid; Native uses the single-row linear keyboard; Grid uses the native side-by-side multi-row grid keyboard"
                    ),
                    selection: $searchStyle,
                    options: searchStyles,
                    accentColor: accentColor
                )
                .onAppear {
                    if !searchStyles.contains(searchStyle) {
                        searchStyle = "Netflix"
                    }
                }

                SettingsToggleRow(
                    title: L10n.string(
                        "layout_prefer_addon_artwork_in_search",
                        fallback: "Prefer Add-on Artwork in Search"
                    ),
                    subtitle: L10n.string(
                        "layout_prefer_addon_artwork_in_search_sub",
                        fallback: "Keep custom artwork provided by add-ons instead of replacing with Cinemeta or TMDB posters in search."
                    ),
                    isOn: $preferAddonArtworkInSearch,
                    accentColor: accentColor
                )

                SettingsOptionRow(
                    title: L10n.string("tvos_layout_discover_entry", fallback: "Discover Entry"),
                    subtitle: L10n.string(
                        "tvos_layout_discover_entry_subtitle",
                        fallback: "Where the discover surface appears"
                    ),
                    selection: $discoverLocation,
                    options: discoverLocations,
                    accentColor: accentColor
                )
                .onAppear {
                    if !discoverLocations.contains(discoverLocation) {
                        discoverLocation = "Search"
                    }
                }

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_layout_hide_unreleased",
                        fallback: "Hide Unreleased Content"
                    ),
                    subtitle: L10n.string(
                        "tvos_layout_hide_unreleased_subtitle",
                        fallback: "Filter titles before their known release date"
                    ),
                    isOn: $hideUnreleased,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_layout_full_dates",
                        fallback: "Show Full Release Dates"
                    ),
                    subtitle: L10n.string(
                        "tvos_layout_full_dates_subtitle",
                        fallback: "Prefer exact dates when metadata provides them"
                    ),
                    isOn: $showFullDates,
                    accentColor: accentColor
                )
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_details_page", fallback: "Details Page"),
                subtitle: L10n.string(
                    "tvos_settings_details_page_subtitle",
                    fallback: "Layout and action button placement on title detail screens"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_details_actions_below_info",
                        fallback: "Action Buttons Below Info"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_details_actions_below_info_subtitle",
                        fallback: "Place the Play and action button row below the movie information and synopsis"
                    ),
                    isOn: $detailsActionsBelowInfo,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_details_focused_button_title",
                        fallback: "Focused Button Title"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_details_focused_button_title_subtitle",
                        fallback: "Only the focused action button is white and shows its title. The others show their icon."
                    ),
                    isOn: $detailsFocusedButtonTitle,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_details_parental_guide",
                        fallback: "IMDb Parental Guide"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_details_parental_guide_subtitle",
                        fallback: "Show IMDb content advisories (violence, profanity, nudity, alcohol & drugs) on Details screens"
                    ),
                    isOn: $detailsShowParentalGuide,
                    accentColor: accentColor
                )

                SettingsFeatureSummaryCard(
                    featureName: L10n.string("tvos_settings_details_sections", fallback: "Details Sections"),
                    status: "\(detailsSectionsActiveCount) of \(TVDetailsSection.allCases.count) active",
                    actionSubtitle: L10n.string("tvos_settings_details_sections_subtitle", fallback: "Reorder and toggle Cast, More Like This, Episodes, etc."),
                    accentColor: accentColor
                ) {
                    showingDetailsSectionsSettings = true
                }
            }

            SettingsFeatureSummaryCard(
                featureName: L10n.string("tvos_settings_stream_list", fallback: "Stream List"),
                status: streamListSummary,
                actionSubtitle: L10n.string(
                    "tvos_settings_stream_list_subtitle",
                    fallback: "How the sources look when you open an episode or a film, with a live preview"
                ),
                accentColor: accentColor
            ) {
                showingStreamListEditor = true
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_episode_spoilers", fallback: "Episode Spoilers"),
                subtitle: L10n.string(
                    "tvos_settings_episode_spoilers_subtitle",
                    fallback: "Hide spoilers for unwatched episodes in Details and Player"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string(
                        "settings_meta_blur_unwatched_episodes",
                        fallback: "Blur Unwatched Episodes"
                    ),
                    subtitle: L10n.string(
                        "settings_meta_blur_unwatched_episodes_description",
                        fallback: "Blur episode thumbnails until watched to avoid spoilers"
                    ),
                    isOn: $blurUnwatchedEpisodes,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_hide_unwatched_descriptions",
                        fallback: "Hide Unwatched Descriptions"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_hide_unwatched_descriptions_subtitle",
                        fallback: "Hide episode descriptions until watched to prevent plot spoilers"
                    ),
                    isOn: $hideUnwatchedEpisodeDescriptions,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_hide_unwatched_titles",
                        fallback: "Hide Unwatched Titles"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_hide_unwatched_titles_subtitle",
                        fallback: "Replace unwatched episode titles with Episode numbers to avoid spoilers"
                    ),
                    isOn: $hideUnwatchedEpisodeTitles,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_reveal_next_episode",
                        fallback: "Reveal Next Episode"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_reveal_next_episode_subtitle",
                        fallback: "Show spoilers for only the next episode after its predecessor is watched"
                    ),
                    isOn: $revealNextEpisodeSpoilers,
                    accentColor: accentColor
                )
            }

            TopShelfSettingsGroup(accentColor: accentColor)
        }
        .onAppear(perform: refreshSummaryCounts)
        .onReceive(NotificationCenter.default.publisher(for: NuvioSyncManager.addonOrderChangedNotification).receive(on: RunLoop.main)) { _ in
            refreshHomeCatalogSummaryCount()
        }
        .onReceive(NotificationCenter.default.publisher(for: NuvioSyncManager.homeContentSyncedNotification).receive(on: RunLoop.main)) { _ in
            refreshSummaryCounts()
        }
        .onReceive(NotificationCenter.default.publisher(for: TVHomeCatalogOrder.changedNotification).receive(on: RunLoop.main)) { _ in
            refreshHomeCatalogSummaryCount()
            refreshCollectionsSummaryCount()
        }
        .onReceive(NotificationCenter.default.publisher(for: TVHomeCatalogOrder.snapshotChangedNotification).receive(on: RunLoop.main)) { _ in
            refreshHomeCatalogSummaryCount()
        }
        .onReceive(NotificationCenter.default.publisher(for: CollectionsStore.changedNotification).receive(on: RunLoop.main)) { _ in
            refreshCollectionsSummaryCount()
        }
        .onReceive(NotificationCenter.default.publisher(for: TVDetailsSectionOrder.changedNotification).receive(on: RunLoop.main)) { _ in
            refreshDetailsSectionsSummary()
        }
        .fullScreenCover(isPresented: $showingHomeCatalogOrderSettings, onDismiss: refreshHomeCatalogSummaryCount) {
            SettingsFeatureSettingsSheet(
                title: L10n.string("tvos_settings_home_catalogs", fallback: "Home Catalogs"),
                subtitle: L10n.string("tvos_settings_controls_catalog_and_collection_row_orde_b7069193", fallback: "Controls catalog and collection row order on Home")
            ) {
                HomeCatalogOrderSection(accentColor: accentColor)
            }
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .fullScreenCover(isPresented: $showingCollectionsSettings, onDismiss: refreshCollectionsSummaryCount) {
            SettingsFeatureSettingsSheet(
                title: L10n.string("tmdb_collections_title", fallback: "Collections"),
                subtitle: L10n.string("tvos_settings_group_catalogs_into_folders_on_your_home_screen", fallback: "Group catalogs into folders on your home screen")
            ) {
                CollectionsSettingsSection(accentColor: accentColor)
            }
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .fullScreenCover(isPresented: $showingDetailsSectionsSettings, onDismiss: refreshDetailsSectionsSummary) {
            SettingsFeatureSettingsSheet(
                title: L10n.string("tvos_settings_details_sections", fallback: "Details Sections"),
                subtitle: L10n.string("tvos_settings_details_sections_sheet_subtitle", fallback: "Reorder and toggle sections on Details screens")
            ) {
                DetailsSectionsOrderSection(accentColor: accentColor)
            }
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .fullScreenCover(isPresented: $showingStreamListEditor, onDismiss: {
            streamListSummary = StreamListStyle.current().summary
        }) {
            StreamListStyleEditor(accentColor: accentColor)
        }
    }

    private func refreshSummaryCounts() {
        refreshHomeCatalogSummaryCount()
        refreshCollectionsSummaryCount()
        refreshDetailsSectionsSummary()
        streamListSummary = StreamListStyle.current().summary
    }

    private func refreshDetailsSectionsSummary() {
        detailsSectionsActiveCount = TVDetailsSectionOrder.activeSectionCount()
    }

    private func refreshHomeCatalogSummaryCount() {
        homeCatalogSummaryCount = layoutVisibleHomeCatalogRows().filter { row in
            row.id != TVHomeSection.continueWatchingId
                && row.id != TVHomeSection.upcomingId
                && !row.id.hasPrefix(TVHomeSection.collectionIdPrefix)
        }.count
    }

    private func refreshCollectionsSummaryCount() {
        collectionsSummaryCount = CollectionsStore.rawCollections().count
    }
}

/// Grid View-only multi-select for choosing which Home catalogs feed the hero
/// carousel. An empty saved selection represents the default "all catalogs".
private struct HeroCatalogSelectionRow: View {
    @Binding var selectionData: Data
    let accentColor: Color
    @State private var catalogs: [TVHomeCatalogOrder.SnapshotRow] = []

    private var explicitlySelected: Set<String> {
        guard let ids = try? JSONDecoder().decode([String].self, from: selectionData) else { return [] }
        return Set(ids)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.string("layout_hero_catalogs", fallback: "Hero Catalogs"))
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(.white)
                Text(L10n.string(
                    "layout_hero_catalogs_sub",
                    fallback: "Select one or more catalogs for hero content."
                ))
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.white.opacity(0.56))
            }

            if catalogs.isEmpty {
                SettingsInfoRow(
                    title: L10n.string("tvos_settings_no_rows_recorded_yet", fallback: "No catalogs recorded yet"),
                    value: L10n.string("tvos_settings_open_home_once", fallback: "Open Home once")
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(catalogs, id: \.id) { catalog in
                            CollectionChipButton(
                                title: catalog.title,
                                isSelected: isSelected(catalog.id)
                            ) {
                                toggle(catalog.id)
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 6)
                }
                .focusSection()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .animation(.easeInOut(duration: 0.2), value: selectionData)
        .onAppear { loadCatalogs() }
        .onReceive(NotificationCenter.default.publisher(for: TVHomeCatalogOrder.changedNotification).receive(on: RunLoop.main)) { _ in
            loadCatalogs()
        }
        .onReceive(NotificationCenter.default.publisher(for: NuvioSyncManager.addonOrderChangedNotification).receive(on: RunLoop.main)) { _ in
            loadCatalogs()
        }
        .onReceive(NotificationCenter.default.publisher(for: NuvioSyncManager.homeContentSyncedNotification).receive(on: RunLoop.main)) { _ in
            loadCatalogs()
        }
        .onReceive(NotificationCenter.default.publisher(for: TVHomeCatalogOrder.snapshotChangedNotification).receive(on: RunLoop.main)) { _ in
            loadCatalogs()
        }
    }

    private func isSelected(_ id: String) -> Bool {
        explicitlySelected.isEmpty || explicitlySelected.contains(id)
    }

    private func toggle(_ id: String) {
        var selected = explicitlySelected
        if selected.isEmpty { selected = Set(catalogs.map(\.id)) }
        if selected.contains(id) {
            guard selected.count > 1 else { return }
            selected.remove(id)
        } else {
            selected.insert(id)
        }
        selectionData = (try? JSONEncoder().encode(catalogs.map(\.id).filter(selected.contains))) ?? Data()
    }

    private func loadCatalogs() {
        // A row hidden from Home stays in the snapshot so it can be restored, but
        // it has no items to draw a hero from — so it is not offered here.
        let visibility = TVHomeCatalogOrder.homeVisibilityContext()
        catalogs = layoutVisibleHomeCatalogRows().filter {
            $0.id != TVHomeSection.continueWatchingId
                && $0.id != TVHomeSection.upcomingId
                && !$0.id.hasPrefix(TVHomeSection.collectionIdPrefix)
                && TVHomeCatalogOrder.isRowEnabled($0, context: visibility)
        }
    }
}

/// The Home snapshot intentionally keeps hidden rows so they can be restored.
/// Add-on rows need one extra filter here: disabling an add-on removes its Home
/// rows, but does not mark every row individually as disabled.
private func layoutVisibleHomeCatalogRows() -> [TVHomeCatalogOrder.SnapshotRow] {
    let rows = TVHomeCatalogOrder.snapshotRows()
    let disabledAddonIDs = TVHomeCatalogOrder.disabledAddonIDs()
    let disabledAddonNames = TVHomeCatalogOrder.disabledAddonNames()
    let deletedKeys = TVHomeCatalogOrder.deletedCatalogKeys()
    let cinemetaPrefix = "\(CinemetaCatalogRepository.cinemetaAddonId)_"
    let isCinemetaActive = CinemetaCatalogRepository.isCinemetaEnabled
    let installedManifestURLs = Set(
        CinemetaCatalogRepository.configuredStreamAddonPreferences.compactMap {
            CinemetaCatalogRepository.normalizedManifestURL(from: $0.url)
        }
    )
    let sourceRows = rows.filter { row in
        // Snapshots intentionally retain rows across Home reloads. A removed
        // add-on must not remain selectable just because its snapshot survives.
        // Use installed preferences, not network results or enabled-only URLs.
        if row.addonId != CinemetaCatalogRepository.cinemetaAddonId,
           let rawURL = row.manifestURL,
           let manifestURL = CinemetaCatalogRepository.normalizedManifestURL(from: rawURL),
           !installedManifestURLs.contains(manifestURL) {
            return false
        }
        if deletedKeys.contains(row.id) { return false }
        if let sk = row.settingsKey, deletedKeys.contains(sk) { return false }
        if deletedKeys.contains(TVHomeCatalogOrder.sectionOrderKey(row.id)) { return false }
        if let addonId = row.addonId, disabledAddonIDs.contains(addonId) {
            return false
        }
        if let addonName = row.addonName,
           disabledAddonNames.contains(TVHomeCatalogOrder.normalizedAddonSourceName(addonName)) {
            return false
        }
        if !isCinemetaActive {
            if row.addonId == CinemetaCatalogRepository.cinemetaAddonId { return false }
            if row.settingsKey?.hasPrefix(cinemetaPrefix) == true { return false }
            if ["movie_top", "series_top", "movie_rating", "series_rating"].contains(row.id) { return false }
        }
        let isSimklPlanActive = SimklSettingsStore.isPlanToWatchHomeCatalogsEnabled
            && SimklRuntimeSession.authenticatedState() != nil
        if !isSimklPlanActive {
            if row.addonId == "simkl" { return false }
            if row.settingsKey?.hasPrefix("simkl_") == true { return false }
            if ["addon_simkl_movie_plantowatch", "addon_simkl_series_plantowatch", "simkl_plantowatch_movie", "simkl_plantowatch_series"].contains(row.id) { return false }
        }
        if row.addonId == AniListService.addonID || row.settingsKey?.hasPrefix(AniListService.addonID + "_") == true {
            // Only the catalogs chosen in AniList Catalogs and MAL Catalogs.
            let catalogID = AniListSettings.homeCatalogID(rowID: row.id, catalogId: row.catalogId)
            if !AniListSettings.showsHomeRow(catalogId: catalogID) { return false }
        }
        return true
    }

    var merged = sourceRows
    if isCinemetaActive {
        // Home normally records these rows after its catalog request completes.
        // Restore their metadata here too, so enabling Cinemeta updates Layout
        // immediately instead of waiting for the user to visit Home first.
        let builtIns: [(id: String, title: String, type: String, catalogId: String)] = [
            ("movie_top", "Popular - Movies", "movie", "top"),
            ("series_top", "Popular - Series", "series", "top"),
            ("movie_rating", "Top Rated - Movies", "movie", "imdbRating"),
            ("series_rating", "Top Rated - Series", "series", "imdbRating")
        ]
        let existingIDs = Set(sourceRows.map(\.id))
        for builtIn in builtIns where !existingIDs.contains(builtIn.id) {
            let key = TVHomeCatalogOrder.catalogSettingsKey(
                addonId: CinemetaCatalogRepository.cinemetaAddonId,
                contentType: builtIn.type,
                catalogId: builtIn.catalogId
            )
            guard !deletedKeys.contains(builtIn.id), !deletedKeys.contains(key) else { continue }
            merged.append(
                TVHomeCatalogOrder.SnapshotRow(
                    id: builtIn.id,
                    title: builtIn.title,
                    addonName: CinemetaCatalogRepository.cinemetaDisplayName,
                    addonId: nil,
                    contentType: builtIn.type,
                    catalogId: builtIn.catalogId,
                    manifestURL: "https://v3-cinemeta.strem.io/manifest.json",
                    settingsKey: key
                )
            )
        }
    }

    if SimklSettingsStore.isPlanToWatchHomeCatalogsEnabled && SimklRuntimeSession.authenticatedState() != nil {
        let simklBuiltIns: [(id: String, title: String, type: String, catalogId: String)] = [
            ("addon_simkl_movie_plantowatch", "Plan to Watch", "movie", "plantowatch"),
            ("addon_simkl_series_plantowatch", "Plan to Watch", "series", "plantowatch")
        ]
        let existingIDs = Set(merged.map(\.id))
        let showType = ProfileSettings.current.object(forKey: SettingsKey.homeCatalogShowType) as? Bool ?? true
        let customTitles = TVHomeCatalogOrder.customCatalogTitles()
        for row in simklBuiltIns where !existingIDs.contains(row.id) {
            let key = TVHomeCatalogOrder.catalogSettingsKey(
                addonId: "simkl",
                contentType: row.type,
                catalogId: row.catalogId
            )
            guard !deletedKeys.contains(row.id), !deletedKeys.contains(key) else { continue }
            merged.append(
                TVHomeCatalogOrder.SnapshotRow(
                    id: row.id,
                    title: TVHomeCatalogOrder.catalogDisplayTitle(
                        row.title,
                        contentType: row.type,
                        showType: showType,
                        addonName: "Simkl",
                        customTitle: customTitles[key]
                    ),
                    addonName: "Simkl",
                    addonId: "simkl",
                    contentType: row.type,
                    catalogId: row.catalogId,
                    settingsKey: key
                )
            )
        }
    }

    if AniListSettings.isEnabled, AniListSettings.showsHomeRows {
        // Settings → Anime Integrations → AniList Catalogs: its rows can be ordered and hidden like any other.
        let existingIDs = Set(merged.map(\.id))
        for row in AniListHomeRow.all where !existingIDs.contains(AniListService.catalogRowID(row)) {
            let key = AniListService.catalogSettingsKey(row)
            guard !deletedKeys.contains(AniListService.catalogRowID(row)), !deletedKeys.contains(key) else { continue }
            merged.append(
                TVHomeCatalogOrder.SnapshotRow(
                    id: AniListService.catalogRowID(row),
                    title: AniListService.catalogDisplayTitle(row),
                    addonName: AniListService.addonName,
                    addonId: AniListService.addonID,
                    contentType: AniListService.homeContentType,
                    catalogId: row.id,
                    settingsKey: key
                )
            )
        }
    }

    if AniListSettings.showsListRows {
        // The viewer's AniList lists, when logged in.
        let existingIDs = Set(merged.map(\.id))
        for row in AniListAccount.listRows where !existingIDs.contains(AniListService.listRowID(row.id)) {
            let key = AniListService.listSettingsKey(row.id)
            guard !deletedKeys.contains(AniListService.listRowID(row.id)), !deletedKeys.contains(key) else { continue }
            merged.append(
                TVHomeCatalogOrder.SnapshotRow(
                    id: AniListService.listRowID(row.id),
                    title: AniListService.listDisplayTitle(row.id, title: row.title),
                    addonName: AniListService.addonName,
                    addonId: AniListService.addonID,
                    contentType: AniListService.homeContentType,
                    catalogId: row.id,
                    settingsKey: key
                )
            )
        }
    }

    if MALSettings.isEnabled {
        // Settings → Anime Integrations → MAL Catalogs (under AniList's add-on id: they open as AniList titles).
        let existingIDs = Set(merged.map(\.id))
        for choice in MALCatalogs.chosen() where !existingIDs.contains(MALCatalogs.rowID(choice.id)) {
            guard !MALCatalogs.isList(choice.id) || MALAccount.isLoggedIn else { continue }
            let key = MALCatalogs.settingsKey(choice.id)
            guard !deletedKeys.contains(MALCatalogs.rowID(choice.id)), !deletedKeys.contains(key) else { continue }
            merged.append(
                TVHomeCatalogOrder.SnapshotRow(
                    id: MALCatalogs.rowID(choice.id),
                    title: MALCatalogs.displayTitle(choice),
                    addonName: MALCatalogs.addonName,
                    addonId: AniListService.addonID,
                    contentType: AniListService.homeContentType,
                    catalogId: choice.id,
                    settingsKey: key
                )
            )
        }
    }

    if KitsuSettings.isEnabled {
        // Settings → Anime Integrations → Kitsu Catalogs (under AniList's add-on id).
        let existingIDs = Set(merged.map(\.id))
        for choice in KitsuCatalogs.chosen() where !existingIDs.contains(KitsuCatalogs.rowID(choice.id)) {
            guard !KitsuCatalogs.isList(choice.id) || KitsuAccount.isLoggedIn else { continue }
            let key = KitsuCatalogs.settingsKey(choice.id)
            guard !deletedKeys.contains(KitsuCatalogs.rowID(choice.id)), !deletedKeys.contains(key) else { continue }
            merged.append(
                TVHomeCatalogOrder.SnapshotRow(
                    id: KitsuCatalogs.rowID(choice.id),
                    title: KitsuCatalogs.displayTitle(choice),
                    addonName: KitsuCatalogs.addonName,
                    addonId: AniListService.addonID,
                    contentType: AniListService.homeContentType,
                    catalogId: choice.id,
                    settingsKey: key
                )
            )
        }
    }

    let orderKeys = TVHomeCatalogOrder.effectiveOrderKeys()
    if !orderKeys.isEmpty {
        var indexByKey: [String: Int] = [:]
        for (idx, key) in orderKeys.enumerated() where indexByKey[key] == nil {
            indexByKey[key] = idx
        }
        func rowOrderKeys(_ row: TVHomeCatalogOrder.SnapshotRow) -> [String] {
            var keys = [row.id]
            let normalized = TVHomeCatalogOrder.sectionOrderKey(row.id)
            if normalized != row.id { keys.append(normalized) }
            if let sk = row.settingsKey, !keys.contains(sk) { keys.append(sk) }
            return keys
        }
        func bestIndex(_ row: TVHomeCatalogOrder.SnapshotRow) -> Int? {
            for key in rowOrderKeys(row) {
                if let idx = indexByKey[key] { return idx }
            }
            return nil
        }
        let known = merged.filter { bestIndex($0) != nil }.sorted {
            (bestIndex($0) ?? 0) < (bestIndex($1) ?? 0)
        }
        let unknown = merged.filter { bestIndex($0) == nil }
        merged = known + unknown
    }
    return merged
}

private enum HomeCatalogOrderFocus: Hashable {
    case refresh
    case row(String)
}

/// Settings → Layout → Home Catalogs: reorder the rows Home shows. The list
/// comes from the snapshot Home writes on every load; moves persist to the
/// active profile's settings and re-apply to a mounted Home immediately.
@MainActor
private struct HomeCatalogOrderSection: View {
    let accentColor: Color
    @AppStorage(SettingsKey.catalogAutoRefreshInterval) private var catalogAutoRefreshInterval = "30 Minutes"
    private let catalogAutoRefreshOptions = ["Disabled", "15 Minutes", "30 Minutes", "1 Hour", "Always"]
    @State private var rows: [TVHomeCatalogOrder.SnapshotRow] = []
    @FocusState private var focusedControl: HomeCatalogOrderFocus?
    @State private var deletionFocusRequest: DeletionFocusRequest?

    private struct DeletionFocusRequest: Equatable {
        let target: HomeCatalogOrderFocus
        let profileID: String?
    }

    /// Enabled state per row, read once on appear and updated by the taps here.
    /// Kept beside `rows` rather than re-read per redraw: each read decodes two
    /// JSON blobs out of the profile's settings.
    @State private var enabledByRowId: [String: Bool] = [:]

    var body: some View {
        SettingsGroup(title: L10n.string("tvos_settings_home_catalogs", fallback: "Home Catalogs"), subtitle: L10n.string("tvos_settings_controls_catalog_and_collection_row_orde_b7069193", fallback: "Controls catalog and collection row order on Home")) {
            SettingsActionRow(
                title: L10n.string("settings_refresh_all_catalogs_now", fallback: "Refresh All Catalogs"),
                subtitle: L10n.string("settings_refresh_all_catalogs_subtitle", fallback: "Reload fresh items from all add-ons now"),
                value: L10n.string("settings_refresh_action", fallback: "Refresh"),
                accentColor: accentColor
            ) {
                NotificationCenter.default.post(name: TVHomeCatalogOrder.forceRefreshNotification, object: nil)
            }
            .focused($focusedControl, equals: .refresh)

            SettingsOptionRow(
                title: L10n.string("settings_catalog_auto_refresh", fallback: "Auto-Refresh Catalogs"),
                subtitle: L10n.string("settings_catalog_auto_refresh_subtitle", fallback: "Reload catalogs after inactivity when returning to Home"),
                selection: $catalogAutoRefreshInterval,
                options: catalogAutoRefreshOptions,
                accentColor: accentColor
            )

            if rows.isEmpty {
                SettingsInfoRow(title: L10n.string("tvos_settings_no_rows_recorded_yet", fallback: "No rows recorded yet"), value: L10n.string("tvos_settings_open_home_once", fallback: "Open Home once"))
            } else {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    HomeCatalogOrderRow(
                        rowID: row.id,
                        focus: $focusedControl,
                        title: row.title,
                        addonName: row.addonName,
                        isEnabled: enabledByRowId[row.id] ?? true,
                        canToggle: row.settingsKey != nil,
                        accentColor: accentColor,
                        canMoveUp: index > 0,
                        canMoveDown: index < rows.count - 1,
                        canDelete: row.settingsKey != nil,
                        onToggle: { setEnabled(row, isEnabled: !(enabledByRowId[row.id] ?? true)) },
                        onDelete: row.settingsKey != nil ? { deleteRow(row) } : nil,
                        onMove: { up in move(index, up: up) }
                    )
                }
            }
        }
        .onAppear(perform: reload)
        .onDisappear { deletionFocusRequest = nil }
        .task(id: deletionFocusRequest) {
            guard let request = deletionFocusRequest else { return }
            // Let SwiftUI remove the deleted button and bind the surviving row
            // before handing focus back to the list.
            await Task.yield()
            guard !Task.isCancelled else { return }
            guard ProfileSettings.activeProfileID == request.profileID else {
                deletionFocusRequest = nil
                return
            }
            if case .row(let id) = request.target,
               !rows.contains(where: { $0.id == id && $0.settingsKey != nil }) {
                focusedControl = .refresh
            } else {
                focusedControl = request.target
            }
            deletionFocusRequest = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: NuvioSyncManager.addonOrderChangedNotification).receive(on: RunLoop.main)) { _ in
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: NuvioSyncManager.homeContentSyncedNotification).receive(on: RunLoop.main)) { _ in
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: TVHomeCatalogOrder.changedNotification).receive(on: RunLoop.main)) { _ in
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: TVHomeCatalogOrder.snapshotChangedNotification).receive(on: RunLoop.main)) { _ in
            reload()
        }
    }

    private func reload() {
        rows = layoutVisibleHomeCatalogRows()
        let visibility = TVHomeCatalogOrder.homeVisibilityContext()
        enabledByRowId = Dictionary(
            uniqueKeysWithValues: rows.map { ($0.id, TVHomeCatalogOrder.isRowEnabled($0, context: visibility)) }
        )
    }

    private func setEnabled(_ row: TVHomeCatalogOrder.SnapshotRow, isEnabled: Bool) {
        guard row.settingsKey != nil else { return }
        enabledByRowId[row.id] = isEnabled
        TVHomeCatalogOrder.setRowEnabled(row, isEnabled: isEnabled)
        // Home keys its load on this revision, so the row leaves (or comes back
        // to) the mounted Home instead of waiting for the next launch.
        NuvioSyncManager.current?.noteHomeCatalogSettingsChangedLocally()
    }

    private func deleteRow(_ row: TVHomeCatalogOrder.SnapshotRow) {
        guard row.settingsKey != nil,
              let index = rows.firstIndex(where: { $0.id == row.id }) else { return }
        let neighbor = rows.dropFirst(index + 1).first(where: { $0.settingsKey != nil })
            ?? rows.prefix(index).last(where: { $0.settingsKey != nil })
        let request = DeletionFocusRequest(
            target: neighbor.map { .row($0.id) } ?? .refresh,
            profileID: ProfileSettings.activeProfileID
        )
        rows.removeAll { $0.id == row.id }
        enabledByRowId.removeValue(forKey: row.id)
        TVHomeCatalogOrder.deleteRow(row)
        NuvioSyncManager.current?.noteHomeCatalogSettingsChangedLocally()
        deletionFocusRequest = request
    }

    private func move(_ index: Int, up: Bool) {
        let target = up ? index - 1 : index + 1
        guard rows.indices.contains(index), rows.indices.contains(target) else { return }
        rows.swapAt(index, target)
        TVHomeCatalogOrder.save(rows.map(\.id))
        TVHomeCatalogOrder.writeSnapshotRows(rows)
        NuvioSyncManager.current?.noteHomeCatalogSettingsChangedLocally()
    }
}

private struct HomeCatalogOrderRow: View {
    let rowID: String
    let focus: FocusState<HomeCatalogOrderFocus?>.Binding
    let title: String
    let addonName: String?
    let isEnabled: Bool
    /// False for a row that is not a catalog (Continue Watching): it stays put
    /// and reads "Always on" rather than offering a toggle that does nothing.
    let canToggle: Bool
    let accentColor: Color
    let canMoveUp: Bool
    let canMoveDown: Bool
    var canDelete: Bool = true
    let onToggle: () -> Void
    var onDelete: (() -> Void)? = nil
    let onMove: (Bool) -> Void

    private var isFocused: Bool { focus.wrappedValue == .row(rowID) }

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onToggle) {
                SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(isEnabled ? .white : .white.opacity(0.46))
                            .lineLimit(1)
                        if let addonName, !addonName.isEmpty {
                            Text(addonName)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white.opacity(isEnabled ? 0.56 : 0.36))
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 20)

                    Text(statusText)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(statusColor)
                        .lineLimit(1)
                }
            }
            .buttonStyle(PosterCardButtonStyle())
            .disabled(!canToggle)
            .focused(focus, equals: .row(rowID))
            .focusEffectDisabledIfAvailable()
            .entryLockable()

            if let onDelete {
                AddonReorderButton(systemImage: "trash", disabled: !canDelete, action: onDelete)
            }
            AddonReorderButton(systemImage: "chevron.up", disabled: !canMoveUp) { onMove(true) }
            AddonReorderButton(systemImage: "chevron.down", disabled: !canMoveDown) { onMove(false) }
        }
    }

    private var statusText: String {
        guard canToggle else {
            return L10n.string("tvos_settings_row_always_on", fallback: "Always on")
        }
        return isEnabled
            ? L10n.string("settings_fusion_badge_url_active", fallback: "Active")
            : L10n.string("tvos_settings_disabled", fallback: "Disabled")
    }

    private var statusColor: Color {
        guard canToggle else { return .white.opacity(0.42) }
        return isEnabled ? .white.opacity(0.7) : .white.opacity(0.42)
    }
}

// MARK: - Details Sections manager

@MainActor
private struct DetailsSectionsOrderSection: View {
    let accentColor: Color
    @State private var sections: [TVDetailsSection] = []
    @State private var disabledSections: Set<TVDetailsSection> = []
    @FocusState private var focusedControl: DetailsSectionOrderFocus?

    enum DetailsSectionOrderFocus: Hashable {
        case reset
        case section(String)
    }

    var body: some View {
        SettingsGroup(
            title: L10n.string("tvos_settings_details_sections", fallback: "Details Sections"),
            subtitle: L10n.string("tvos_settings_details_sections_sheet_subtitle", fallback: "Reorder and toggle sections on Details screens")
        ) {
            SettingsActionRow(
                title: L10n.string("action_reset", fallback: "Reset"),
                subtitle: L10n.string("tvos_settings_reset_details_sections_subtitle", fallback: "Restore the default Details page section order and visibility"),
                value: L10n.string("action_reset", fallback: "Reset"),
                accentColor: accentColor
            ) {
                reset()
            }
            .focused($focusedControl, equals: .reset)

            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                DetailsSectionOrderRow(
                    section: section,
                    focus: $focusedControl,
                    isEnabled: !disabledSections.contains(section),
                    accentColor: accentColor,
                    canMoveUp: index > 0,
                    canMoveDown: index < sections.count - 1,
                    onToggle: {
                        toggleSection(section)
                    },
                    onMove: { up in
                        move(index, up: up)
                    }
                )
            }
        }
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: TVDetailsSectionOrder.changedNotification).receive(on: RunLoop.main)) { _ in
            reload()
        }
    }

    private func reload() {
        sections = TVDetailsSectionOrder.currentOrder()
        disabledSections = TVDetailsSectionOrder.disabledSections()
    }

    private func toggleSection(_ section: TVDetailsSection) {
        let isCurrentlyEnabled = !disabledSections.contains(section)
        TVDetailsSectionOrder.setSectionEnabled(section, isEnabled: !isCurrentlyEnabled)
        disabledSections = TVDetailsSectionOrder.disabledSections()
    }

    private func move(_ index: Int, up: Bool) {
        let target = up ? index - 1 : index + 1
        guard sections.indices.contains(index), sections.indices.contains(target) else { return }
        sections.swapAt(index, target)
        TVDetailsSectionOrder.saveOrder(sections)
    }

    private func reset() {
        TVDetailsSectionOrder.resetToDefaults()
        reload()
    }
}

private struct DetailsSectionOrderRow: View {
    let section: TVDetailsSection
    let focus: FocusState<DetailsSectionsOrderSection.DetailsSectionOrderFocus?>.Binding
    let isEnabled: Bool
    let accentColor: Color
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onToggle: () -> Void
    let onMove: (Bool) -> Void

    private var isFocused: Bool { focus.wrappedValue == .section(section.id) }

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onToggle) {
                SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(section.title)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(isEnabled ? .white : .white.opacity(0.46))
                            .lineLimit(1)

                        Text(section.subtitle)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white.opacity(isEnabled ? 0.56 : 0.36))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 20)

                    Text(statusText)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(statusColor)
                        .lineLimit(1)
                }
            }
            .buttonStyle(PosterCardButtonStyle())
            .focused(focus, equals: .section(section.id))
            .focusEffectDisabledIfAvailable()
            .entryLockable()

            AddonReorderButton(systemImage: "chevron.up", disabled: !canMoveUp) { onMove(true) }
            AddonReorderButton(systemImage: "chevron.down", disabled: !canMoveDown) { onMove(false) }
        }
    }

    private var statusText: String {
        isEnabled
            ? L10n.string("settings_fusion_badge_url_active", fallback: "Active")
            : L10n.string("tvos_settings_disabled", fallback: "Disabled")
    }

    private var statusColor: Color {
        isEnabled ? .white.opacity(0.7) : .white.opacity(0.42)
    }
}
