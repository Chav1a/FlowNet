import SwiftUI
#if canImport(AetherEngine)
import AetherEngine
#endif

struct PlaybackSettingsView: View {
    let accentColor: Color
    let languageFocus: FocusState<LanguagePickerKind?>.Binding
    let onAudioLanguage: () -> Void
    let onSubtitleLanguages: () -> Void

    @AppStorage(SettingsKey.playerEngine) private var playerEngine = "Auto"
    @AppStorage(SettingsKey.externalPlayer) private var externalPlayer = ExternalPlayer.builtIn.rawValue
    @AppStorage(SettingsKey.externalPlayerForwardSubtitles) private var externalPlayerForwardSubtitles = true
    @AppStorage(SettingsKey.smartStreamSelection) private var smartStreamSelection = false
    @AppStorage(SettingsKey.reuseLastLink) private var reuseLastLink = false
    @AppStorage(SettingsKey.reuseLastLinkCacheHours) private var reuseLastLinkCacheHours = 24
    @AppStorage(SettingsKey.rememberLastSourceFocus) private var rememberLastSourceFocus = false
    @AppStorage(SettingsKey.smartStreamUseTopResult) private var smartStreamUseTopResult = false
    @AppStorage(SettingsKey.backgroundStreamPreFetch) private var backgroundStreamPreFetch = true
    @AppStorage(SettingsKey.smartSubtitleMatching) private var smartSubtitleMatching = true
    @AppStorage(SettingsKey.cachedOnlyStreams) private var cachedOnlyStreams = false
    @AppStorage(SettingsKey.preferHardwareDecodedStreams) private var preferHardwareDecodedStreams = true
    @AppStorage(SettingsKey.preserveAddonStreamOrder) private var preserveAddonStreamOrder = false
    @AppStorage(SettingsKey.streamSortOption) private var streamSortOption = StreamSortOption.quality.rawValue
    @AppStorage(SettingsKey.recommendedStreamSort) private var recommendedStreamSort = false
    @AppStorage(SettingsKey.autoPlayNext) private var autoPlayNext = true
    @AppStorage(SettingsKey.autoSkipIntro) private var autoSkipIntro = false
    @AppStorage(SettingsKey.autoSkipRecap) private var autoSkipRecap = false
    @AppStorage(SettingsKey.autoSkipOutro) private var autoSkipOutro = false
    @AppStorage(SettingsKey.autoSkipMovieCredits) private var autoSkipMovieCredits = false
    @AppStorage(SettingsKey.streamAutoPlayPreferBingeGroup) private var streamAutoPlayPreferBingeGroup = true
    @AppStorage(SettingsKey.streamAutoPlayReuseBingeGroup) private var streamAutoPlayReuseBingeGroup = true
    @AppStorage(SettingsKey.seekPreviewEnabled) private var seekPreviewEnabled = true
    @AppStorage(SettingsKey.seekPreviewBeyondBuffer) private var seekPreviewBeyondBuffer = false
    @State private var seekrApiKey = ""
    @AppStorage(SettingsKey.seekrEnabled) private var seekrEnabled = false
    @AppStorage(SettingsKey.timelineOpeningColor) private var timelineOpeningColor = PlaybackChapters.defaultOpeningColor
    @AppStorage(SettingsKey.timelineEndingColor) private var timelineEndingColor = PlaybackChapters.defaultEndingColor
    @AppStorage(SettingsKey.timelineSegmentsEnabled) private var timelineSegmentsEnabled = false
    @AppStorage(SettingsKey.subtitleAutoSync) private var subtitleAutoSync = false
    @AppStorage(SettingsKey.subtitleAutoSyncToleranceMs) private var subtitleAutoSyncToleranceMs = 0
    @State private var seekrKeyCheck: SeekrKeyCheck = .unchecked
    @State private var seekrKeyCheckTask: Task<Void, Never>?
    @AppStorage(SettingsKey.showLoadingStatus) private var showLoadingStatus = true
    @AppStorage(SettingsKey.postPlayRecommendationsEnabled) private var postPlayRecommendationsEnabled = true
    @AppStorage(SettingsKey.trailersEnabled) private var trailersEnabled = true
    @AppStorage(SettingsKey.backgroundTrailersEnabled) private var backgroundTrailersEnabled = false
    @AppStorage(SettingsKey.trailerPreviewSound) private var trailerPreviewSound = false
    @AppStorage(SettingsKey.trailerSound) private var trailerSound = false
    @AppStorage(SettingsKey.trailerDelay) private var trailerDelay = 7
    @AppStorage(SettingsKey.trailerSource) private var trailerSource = TrailerSourceMode.auto.rawValue
    @AppStorage(SettingsKey.trailerLanguage) private var trailerLanguage = TrailerLanguagePreference.autoValue
    @AppStorage(SettingsKey.audioLanguage) private var audioLanguage = "System"
    @AppStorage(SettingsKey.subtitleLanguages) private var subtitleLanguages = ""
    @AppStorage(SettingsKey.subtitleLanguage) private var subtitleLanguage = "System"
    @AppStorage(SettingsKey.subtitleLanguageSecondary) private var subtitleLanguageSecondary = "None"
    @AppStorage(SettingsKey.subtitleLanguageTertiary) private var subtitleLanguageTertiary = "None"
    @AppStorage(SettingsKey.forcedSubtitles) private var forcedSubtitles = true
    @AppStorage(SettingsKey.preferExternalSubtitles) private var preferExternalSubtitles = false
    @AppStorage(SettingsKey.preferredSubtitleFormat) private var preferredSubtitleFormat = SubtitleFormatPreference.auto.rawValue
    @AppStorage(SettingsKey.frameRateMatching) private var frameRateMatching = "Always"
    @AppStorage(SettingsKey.networkCache) private var networkCache = "Auto"
    @AppStorage(SettingsKey.assOverrideMode) private var assOverrideMode = "Off"
    @AppStorage(SettingsKey.playerShowPiP) private var playerShowPiP = true
    @AppStorage(SettingsKey.playerShowEpisodes) private var playerShowEpisodes = true
    @AppStorage(SettingsKey.playerShowSources) private var playerShowSources = true
    @AppStorage(SettingsKey.playerShowSubtitles) private var playerShowSubtitles = true
    @AppStorage(SettingsKey.playerShowAudio) private var playerShowAudio = true
    @AppStorage(SettingsKey.playerShowSpeed) private var playerShowSpeed = true
    @AppStorage(SettingsKey.playerShowFinishTime) private var playerShowFinishTime = true
    @AppStorage(SettingsKey.shuffleAllSeries) private var shuffleAllSeries = false
    @AppStorage(SettingsKey.sceneFeatureEnabled) private var sceneFeatureEnabled = true

    @State private var showingAudioVideoProcessingSettings = false
    @State private var showingPlayerButtonSettings = false
    @State private var showingInSightSectionsSettings = false
    @State private var inSightSectionsEnabledCount = TVSceneTabOrder.enabledTabCount()

    private let engines = ["Auto", "AetherEngine", "MPVKit"]
    private let externalPlayers = ExternalPlayer.settingsOptions
    /// Players whose app is not on this Apple TV. The External Player row
    /// skips them.
    private var uninstalledExternalPlayers: Set<String> {
        Set(ExternalPlayer.allCases.filter { !$0.isInstalled }.map(\.rawValue))
    }
    private let frameRateModes = ["Off", "On start/stop", "Always"]
    /// Buffer profiles: Auto scales to RAM; Conservative/Large match product names;
    /// legacy Small/Medium/Large keys still work via PlaybackCacheSettings.
    private let cacheModes = ["Auto", "Conservative", "Medium", "Large", "Max", "Ultra"]
    private let assModes = ["Off", "Strip", "Scale", "Force"]
    private let streamSortModes = StreamSortOption.allCases.filter { $0 != .recommended }.map(\.rawValue)
    private let lastLinkCacheOptions = ["1 Hour", "6 Hours", "12 Hours", "1 Day", "2 Days", "3 Days", "7 Days"]

    private enum SeekrKeyCheck {
        case unchecked, checking, valid, invalid, unreachable
    }

    /// The key's check after "Saved in your Nuvio account.", colored: green accepted, red not.
    private var seekrKeyStatus: (text: String, color: Color)? {
        switch seekrKeyCheck {
        case .unchecked:
            return nil
        case .checking:
            return (L10n.string("tvos_settings_seekr_checking", fallback: "Checking the key with Seekr…"),
                    .white.opacity(0.56))
        case .valid:
            return ("✓ " + L10n.string("tvos_settings_seekr_valid", fallback: "Seekr accepts the key."),
                    Color(red: 0.30, green: 0.85, blue: 0.45))
        case .invalid:
            return ("✕ " + L10n.string("tvos_settings_seekr_invalid", fallback: "Seekr doesn't accept this key."),
                    Color(red: 1.0, green: 0.42, blue: 0.40))
        case .unreachable:
            return (L10n.string("tvos_settings_seekr_unreachable", fallback: "Seekr couldn't be reached to check the key."),
                    Color(red: 1.0, green: 0.78, blue: 0.30))
        }
    }

    private func commitSeekrApiKey() {
        let key = seekrApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let store = ProfileSettings.current
        let profileScope = ProfileSettings.activeProfileScope
        if ProviderCredentialStore.set(
            key.isEmpty ? nil : key,
            forKey: SettingsKey.seekrApiKey,
            in: store,
            profileScope: profileScope
        ) {
            seekrApiKey = key
        } else {
            seekrApiKey = ProviderCredentialStore.string(
                forKey: SettingsKey.seekrApiKey,
                in: store,
                profileScope: profileScope
            ) ?? ""
        }
        checkSeekrApiKey()
    }

    /// Asks Seekr whether it accepts the key: when the settings open, on Done, and a moment
    /// after any other change (the iPhone keyboard, the account sync). No preview lookup.
    private func checkSeekrApiKey(afterNanoseconds delay: UInt64 = 0) {
        seekrKeyCheckTask?.cancel()
        let key = seekrApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            seekrKeyCheckTask = nil
            seekrKeyCheck = .unchecked
            return
        }
        seekrKeyCheckTask = Task { @MainActor in
            if delay > 0 { try? await Task.sleep(nanoseconds: delay) }
            guard !Task.isCancelled else { return }
            seekrKeyCheck = .checking
            let valid = await SeekrTrickplay.validate(apiKey: key)
            guard !Task.isCancelled,
                  seekrApiKey.trimmingCharacters(in: .whitespacesAndNewlines) == key else { return }
            seekrKeyCheck = valid.map { $0 ? SeekrKeyCheck.valid : SeekrKeyCheck.invalid } ?? .unreachable
        }
    }

    private func lastLinkCacheLabel(for hours: Int) -> String {
        switch hours {
        case 1: return "1 Hour"
        case 6: return "6 Hours"
        case 12: return "12 Hours"
        case 24: return "1 Day"
        case 48: return "2 Days"
        case 72: return "3 Days"
        case 168: return "7 Days"
        default:
            if hours > 0 && hours % 24 == 0 {
                let days = hours / 24
                return "\(days) \(days == 1 ? "Day" : "Days")"
            }
            return "\(hours) \(hours == 1 ? "Hour" : "Hours")"
        }
    }

    private func lastLinkCacheHours(from label: String) -> Int {
        switch label.trimmingCharacters(in: .whitespaces).lowercased() {
        case "1 hour", "1 hr": return 1
        case "6 hours", "6 hrs": return 6
        case "12 hours", "12 hrs": return 12
        case "1 day", "24 hours", "24 hrs": return 24
        case "2 days", "48 hours", "48 hrs": return 48
        case "3 days", "72 hours", "72 hrs": return 72
        case "7 days", "168 hours", "168 hrs", "1 week": return 168
        default: return 24
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(
                title: L10n.string("tvos_settings_player_audio_video", fallback: "Player & Audio/Video"),
                subtitle: L10n.string(
                    "tvos_settings_player_audio_video_subtitle",
                    fallback: "Engine, audio, and video output"
                )
            ) {
                SettingsOptionRow(
                    title: L10n.string("tvos_settings_player_engine", fallback: "Player Engine"),
                    subtitle: L10n.string(
                        "tvos_settings_player_engine_aether",
                        fallback: "Auto: AetherEngine with one-way MPVKit fallback. Force AetherEngine or MPVKit for playback."
                    ),
                    selection: $playerEngine,
                    options: engines,
                    accentColor: accentColor
                )
                .settingsEntryAnchor()

                SettingsOptionRow(
                    title: L10n.string("tvos_settings_external_player", fallback: "External Player"),
                    subtitle: L10n.string(
                        "tvos_settings_external_player_handoff_description",
                        fallback: "Hand streams to an installed playback app. Native Player requires version 1.1.3 or later."
                    ),
                    selection: $externalPlayer,
                    options: externalPlayers,
                    disabledOptions: uninstalledExternalPlayers,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_forward_subtitles_externally", fallback: "Forward Subtitles Externally"),
                    subtitle: L10n.string("tvos_settings_pass_preferred_subtitle_urls_to_infuse_v_c96faef0", fallback: "Pass preferred subtitle URLs to Infuse/VLC when handing off"),
                    isOn: $externalPlayerForwardSubtitles,
                    accentColor: accentColor
                )
                .opacity(externalPlayer == ExternalPlayer.builtIn.rawValue ? 0.46 : 1)
                .disabled(externalPlayer == ExternalPlayer.builtIn.rawValue)

                SettingsOptionRow(
                    title: L10n.string("tvos_settings_frame_rate_matching", fallback: "Frame Rate Matching"),
                    subtitle: L10n.string("tvos_settings_match_display_refresh_to_video_apple_tv__eb667d81", fallback: "Match display refresh to video; Apple TV Match Content must also be enabled"),
                    selection: $frameRateMatching,
                    options: frameRateModes,
                    accentColor: accentColor
                )

                SettingsOptionRow(
                    title: L10n.string("tvos_settings_buffer_profile", fallback: "Buffer Profile"),
                    subtitle: L10n.string(
                        "tvos_settings_buffer_profile_aether",
                        fallback: "Aether stores stream segments on disk; MPV caches packet payloads on disk."
                    ),
                    selection: $networkCache,
                    options: cacheModes,
                    accentColor: accentColor
                )

                SettingsActionRow(
                    title: L10n.string("tvos_settings_audio_video_processing", fallback: "Audio & Video Processing"),
                    subtitle: L10n.string(
                        "tvos_settings_audio_video_processing_subtitle",
                        fallback: "Spatial audio, lossless audio bridge, Dolby Vision FEL, upscaling, and disk cache"
                    ),
                    value: L10n.string("tvos_settings_open", fallback: "Open"),
                    accentColor: accentColor,
                    action: { showingAudioVideoProcessingSettings = true }
                )
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_seeking_previews", fallback: "Seeking Previews"),
                subtitle: L10n.string(
                    "tvos_settings_seeking_previews_subtitle",
                    fallback: "Thumbnail previews and Seekr setup"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_seeking_preview", fallback: "Seeking Preview"),
                    subtitle: L10n.string("tvos_settings_seeking_preview_subtitle", fallback: "Show thumbnail previews while scrubbing through video"),
                    isOn: $seekPreviewEnabled,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_seeking_preview_beyond_buffer", fallback: "Previews Beyond the Buffer"),
                    subtitle: L10n.string(
                        "tvos_settings_seeking_preview_beyond_buffer_subtitle",
                        fallback: "Also load previews from the server during playback, over a separate connection, while the buffer is healthy. Off: only while paused."
                    ),
                    isOn: $seekPreviewBeyondBuffer,
                    accentColor: accentColor
                )
                .disabled(!seekPreviewEnabled)

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_seekr_enabled", fallback: "Use Seekr"),
                    subtitle: L10n.string(
                        "tvos_settings_seekr_enabled_subtitle",
                        fallback: "Seekr (seekr.tv) serves ready-made seek-preview thumbnails for movies and series."
                    ),
                    isOn: $seekrEnabled,
                    accentColor: accentColor,
                    isAvailable: !seekrApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
                .disabled(!seekPreviewEnabled)

                SettingsNativeTextFieldRow(
                    title: L10n.string("tvos_settings_seekr_api_key", fallback: "Seekr API Key"),
                    subtitle: L10n.string(
                        "tvos_settings_seekr_api_key_local_subtitle",
                        fallback: "Get your API key at seekr.tv/join. Stored on this Apple TV."
                    ),
                    placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                    text: $seekrApiKey,
                    isSecure: true,
                    status: seekrKeyStatus?.text,
                    statusColor: seekrKeyStatus?.color ?? .white.opacity(0.56),
                    onCommit: commitSeekrApiKey
                )
                .disabled(!seekPreviewEnabled)
                .onAppear {
                    seekrApiKey = ProviderCredentialStore.string(
                        forKey: SettingsKey.seekrApiKey,
                        in: ProfileSettings.current,
                        profileScope: ProfileSettings.activeProfileScope
                    ) ?? ""
                    if seekrKeyCheck == .unchecked { checkSeekrApiKey() }
                }
                .onReceive(NotificationCenter.default.publisher(for: ProviderCredentialStore.changedNotification).receive(on: RunLoop.main)) { _ in
                    seekrApiKey = ProviderCredentialStore.string(
                        forKey: SettingsKey.seekrApiKey,
                        in: ProfileSettings.current,
                        profileScope: ProfileSettings.activeProfileScope
                    ) ?? ""
                }
                .onReceive(NotificationCenter.default.publisher(for: ProfileSettings.activeProfileChangedNotification).receive(on: RunLoop.main)) { _ in
                    seekrApiKey = ProviderCredentialStore.string(
                        forKey: SettingsKey.seekrApiKey,
                        in: ProfileSettings.current,
                        profileScope: ProfileSettings.activeProfileScope
                    ) ?? ""
                }
                .onChange(of: seekrApiKey) { _, _ in
                    checkSeekrApiKey(afterNanoseconds: 1_000_000_000)
                }
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_subtitle_autosync_title", fallback: "AutoSubSync"),
                subtitle: L10n.string(
                    "tvos_settings_subtitle_autosync_subtitle",
                    fallback: "Lines add-on subtitles up with the timing of the subtitles embedded in the video (MKV). Only the subtitle you play is checked; it switches to the synced copy within seconds. A different intro or a cut scene gets a shift of its own."
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_subtitle_autosync", fallback: "Use AutoSubSync"),
                    subtitle: L10n.string(
                        "tvos_settings_subtitle_autosync_toggle_subtitle",
                        fallback: "Debrid, Usenet and media servers. The original timing stays available in the player's subtitle settings."
                    ),
                    isOn: $subtitleAutoSync,
                    accentColor: accentColor
                )

                SettingsOptionRow(
                    title: L10n.string("tvos_settings_subtitle_autosync_tolerance", fallback: "AutoSubSync Tolerance"),
                    subtitle: L10n.string(
                        "tvos_settings_subtitle_autosync_tolerance_subtitle",
                        fallback: "Keep the subtitle's own timing when the correction is this small or smaller."
                    ),
                    selection: Binding(
                        get: { "\(subtitleAutoSyncToleranceMs) ms" },
                        set: { value in
                            subtitleAutoSyncToleranceMs = Int(value.replacingOccurrences(of: " ms", with: "")) ?? 0
                        }
                    ),
                    options: SubtitleAutoSyncSettings.toleranceChoicesMs.map { "\($0) ms" },
                    accentColor: accentColor
                )
                .disabled(!subtitleAutoSync)
            }

            SettingsFeatureSummaryCard(
                featureName: L10n.string("tvos_playback_player_buttons", fallback: "Player Buttons"),
                status: settingsCountSummary(visiblePlayerButtonCount, singular: "active player button", plural: "active player buttons"),
                actionSubtitle: L10n.string(
                    "tvos_settings_player_buttons_manage_subtitle",
                    fallback: "Choose which player buttons appear and arrange their left-to-right order"
                ),
                accentColor: accentColor
            ) {
                showingPlayerButtonSettings = true
            }

            SettingsFeatureSummaryCard(
                featureName: L10n.string("tvos_settings_insight_sections", fallback: "InSight Sections"),
                status: settingsCountSummary(inSightSectionsEnabledCount, singular: "section enabled", plural: "sections enabled"),
                actionSubtitle: L10n.string(
                    "tvos_settings_insight_sections_manage_subtitle",
                    fallback: "Enable InSight, choose its tabs, and arrange them in the panel"
                ),
                accentColor: accentColor
            ) {
                showingInSightSectionsSettings = true
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_playback_behavior", fallback: "Playback Behavior"),
                subtitle: L10n.string(
                    "tvos_settings_playback_behavior_subtitle",
                    fallback: "Queue progression, recommendations, and player display"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_auto_play_next_episode", fallback: "Auto-Play Next Episode"),
                    subtitle: L10n.string(
                        "tvos_settings_auto_play_next_after_end_subtitle",
                        fallback: "Play the next episode after the current episode fully ends. You can cancel from the Next Episode prompt."
                    ),
                    isOn: $autoPlayNext,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_post_play_recommendations", fallback: "Post-Play Recommendations"),
                    subtitle: L10n.string(
                        "tvos_settings_post_play_recommendations_subtitle",
                        fallback: "Show paged recommendations with trailer previews and quick play when reaching the end of movies or series."
                    ),
                    isOn: $postPlayRecommendationsEnabled,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("player_show_finish_time", fallback: "Show estimated finish time"),
                    subtitle: L10n.string("player_show_finish_time_subtitle", fallback: "Show when the current video is expected to finish in the player controls."),
                    isOn: $playerShowFinishTime,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("playback_show_loading_status", fallback: "Show loading status"),
                    subtitle: L10n.string(
                        "playback_show_loading_status_sub",
                        fallback: "Display step-by-step progress while the player is initializing."
                    ),
                    isOn: $showLoadingStatus,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("details_shuffle_all_series", fallback: "Shuffle for all series"),
                    subtitle: L10n.string(
                        "details_shuffle_all_series_subtitle",
                        fallback: "The Shuffle button normally appears only on shows with stand-alone episodes, such as sitcoms. Turn this on to show it on every series."
                    ),
                    isOn: $shuffleAllSeries,
                    accentColor: accentColor
                )
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_chapters_skip", fallback: "Chapters & Skip"),
                subtitle: L10n.string(
                    "tvos_settings_chapters_skip_subtitle",
                    fallback: "Timeline chapter markers and automatic segment skipping"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_timeline_segments", fallback: "Opening & Ending on the Timeline"),
                    subtitle: L10n.string(
                        "tvos_settings_timeline_segments_subtitle",
                        fallback: "Color the opening and the ending on the timeline"
                    ),
                    isOn: $timelineSegmentsEnabled,
                    accentColor: accentColor
                )

                SubtitleColorRow(
                    title: L10n.string("tvos_settings_timeline_opening_color", fallback: "Opening Color"),
                    subtitle: L10n.string(
                        "tvos_settings_timeline_opening_color_subtitle",
                        fallback: "The opening on the timeline and its badge in Chapters"
                    ),
                    selection: $timelineOpeningColor,
                    accentColor: accentColor,
                    colors: PlaybackChapters.colorChoices
                )

                SubtitleColorRow(
                    title: L10n.string("tvos_settings_timeline_ending_color", fallback: "Ending Color"),
                    subtitle: L10n.string(
                        "tvos_settings_timeline_ending_color_subtitle",
                        fallback: "The ending on the timeline and its badge in Chapters"
                    ),
                    selection: $timelineEndingColor,
                    accentColor: accentColor,
                    colors: PlaybackChapters.colorChoices
                )

                SettingsToggleRow(
                    title: L10n.string("auto_skip_intro", fallback: "Intro / Opening"),
                    subtitle: L10n.string(
                        "auto_skip_intro_sub",
                        fallback: "Skip intros and anime openings automatically"
                    ),
                    isOn: $autoSkipIntro,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("auto_skip_recap", fallback: "Recap"),
                    subtitle: L10n.string(
                        "auto_skip_recap_sub",
                        fallback: "Skip recap segments automatically"
                    ),
                    isOn: $autoSkipRecap,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("auto_skip_outro", fallback: "Outro / Ending"),
                    subtitle: L10n.string(
                        "auto_skip_outro_sub",
                        fallback: "Skip outros and anime endings automatically"
                    ),
                    isOn: $autoSkipOutro,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("auto_skip_movie_credits", fallback: "End Credits"),
                    subtitle: L10n.string(
                        "auto_skip_movie_credits_sub",
                        fallback: "Skip movie credits automatically, keeping post-credits scenes."
                    ),
                    isOn: $autoSkipMovieCredits,
                    accentColor: accentColor
                )
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_trailers_previews", fallback: "Trailers & Previews"),
                subtitle: L10n.string(
                    "tvos_settings_trailers_previews_subtitle",
                    fallback: "Automatic trailer previews on Home cards and Details view"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_autoplay_trailers", fallback: "Autoplay Trailers"),
                    subtitle: L10n.string("tvos_settings_start_previews_after_focus_settles", fallback: "Start previews after focus settles"),
                    isOn: $trailersEnabled,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_background_trailers", fallback: "Background Trailers"),
                    subtitle: L10n.string("tvos_settings_background_trailers_subtitle", fallback: "Play automatic trailers in the background on detail pages"),
                    isOn: $backgroundTrailersEnabled,
                    accentColor: accentColor
                )
                .opacity(trailersEnabled ? 1 : 0.46)
                .disabled(!trailersEnabled)

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_card_trailer_sound", fallback: "Card Trailer Sound"),
                    subtitle: L10n.string("tvos_settings_play_sound_for_focused_card_trailers", fallback: "Play sound for focused-card trailers"),
                    isOn: $trailerPreviewSound,
                    accentColor: accentColor
                )
                .opacity(trailersEnabled ? 1 : 0.46)
                .disabled(!trailersEnabled)

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_trailer_sound", fallback: "Trailer Sound"),
                    subtitle: L10n.string(
                        "tvos_settings_trailer_sound_description",
                        fallback: "Play sound for Details background trailers, post-play trailers, and the Grid hero carousel."
                    ),
                    isOn: Binding(
                        get: { trailerSound },
                        set: { soundEnabled in
                            trailerSound = soundEnabled
                            ProfileSettings.markTrailerSoundExplicit(in: ProfileSettings.current)
                        }
                    ),
                    accentColor: accentColor
                )

                SettingsStepperRow(
                    title: L10n.string("tvos_settings_trailer_delay", fallback: "Trailer Delay"),
                    subtitle: L10n.string("tvos_settings_seconds_before_autoplay_starts", fallback: "Seconds before autoplay starts"),
                    value: $trailerDelay,
                    range: 0...15,
                    step: 1,
                    suffix: "s",
                    accentColor: accentColor
                )
                .opacity(trailersEnabled ? 1 : 0.46)
                .disabled(!trailersEnabled)

                SettingsChoiceRow(
                    title: L10n.string("tvos_settings_trailer_source", fallback: "Trailer Source"),
                    subtitle: L10n.string(
                        "tvos_settings_trailer_source_subtitle",
                        fallback: "Auto prefers direct add-on trailerStreams, then Trailerio, IMDb, or YouTube by language. Trailerio Only disables IMDb and YouTube fallback."
                    ),
                    selection: $trailerSource,
                    options: trailerSourceOptions,
                    optionLabels: trailerSourceLabels,
                    accentColor: accentColor
                )

                SettingsChoiceRow(
                    title: L10n.string("tvos_settings_trailer_language", fallback: "Trailer Language"),
                    subtitle: L10n.string(
                        "tvos_settings_trailer_language_subtitle",
                        fallback: "Independent of TMDB metadata and artwork language. Auto uses English when TMDB trailers are inactive."
                    ),
                    selection: trailerLanguageSelection,
                    options: trailerLanguageOptions,
                    optionLabels: trailerLanguageLabels,
                    accentColor: accentColor
                )
                .opacity(TrailerSourceMode.fromStored(trailerSource) == .trailerioOnly ? 0.46 : 1)
                .disabled(TrailerSourceMode.fromStored(trailerSource) == .trailerioOnly)
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_smart_stream_selection", fallback: "Smart Stream Selection"),
                subtitle: L10n.string(
                    "tvos_settings_smart_stream_selection_subtitle",
                    fallback: "Automatically resolve and launch the best link for instant playback"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_auto_select_stream", fallback: "Auto Select Stream"),
                    subtitle: L10n.string("tvos_settings_skip_the_stream_picker_and_choose_the_be_da51db1f", fallback: "Skip the stream picker and choose the best link. Hold Play on details to pick manually."),
                    isOn: $smartStreamSelection,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_use_top_result", fallback: "Use Top Result"),
                    subtitle: L10n.string(
                        "tvos_settings_use_top_result_shared_sort_subtitle",
                        fallback: "Use the source list order for auto-play. Turn this off to prefer a subtitle match when quality is tied."
                    ),
                    isOn: $smartStreamUseTopResult,
                    accentColor: accentColor
                )
                .opacity(smartStreamSelection ? 1 : 0.46)
                .disabled(!smartStreamSelection)

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_reuse_last_link", fallback: "Reuse Last Link"),
                    subtitle: L10n.string(
                        "tvos_settings_reuse_last_link_subtitle",
                        fallback: "Auto-play your last working stream for this same movie/episode when cache is still valid"
                    ),
                    isOn: $reuseLastLink,
                    accentColor: accentColor
                )

                SettingsOptionRow(
                    title: L10n.string("tvos_settings_last_link_cache", fallback: "Last Link Cache"),
                    subtitle: L10n.string(
                        "tvos_settings_last_link_cache_subtitle",
                        fallback: "How long to keep the last played link for a movie or episode before re-resolving"
                    ),
                    selection: Binding(
                        get: { lastLinkCacheLabel(for: reuseLastLinkCacheHours) },
                        set: { reuseLastLinkCacheHours = lastLinkCacheHours(from: $0) }
                    ),
                    options: lastLinkCacheOptions,
                    accentColor: accentColor
                )
                .opacity(reuseLastLink ? 1 : 0.46)
                .disabled(!reuseLastLink)

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_prefer_binge_group", fallback: "Prefer Same Source / Binge Group"),
                    subtitle: L10n.string(
                        "tvos_settings_prefer_binge_group_subtitle",
                        fallback: "Automatically match and play streams from the same release group, add-on, and resolution across consecutive episodes and continue watching."
                    ),
                    isOn: Binding(
                        get: { streamAutoPlayPreferBingeGroup || streamAutoPlayReuseBingeGroup },
                        set: { newValue in
                            streamAutoPlayPreferBingeGroup = newValue
                            streamAutoPlayReuseBingeGroup = newValue
                        }
                    ),
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_remember_last_source_focus", fallback: "Remember Last Source Focus"),
                    subtitle: L10n.string(
                        "tvos_settings_remember_last_source_focus_subtitle",
                        fallback: "Focus the last-played source when picking manually for this movie or episode. Does not start playback. Off by default."
                    ),
                    isOn: $rememberLastSourceFocus,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_background_prefetch", fallback: "Background Pre-fetch"),
                    subtitle: L10n.string(
                        "tvos_settings_background_prefetch_subtitle",
                        fallback: "Pre-fetch sources and pre-resolve the best stream on details view for instant playback"
                    ),
                    isOn: $backgroundStreamPreFetch,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_match_subtitle_language", fallback: "Match Subtitle Language"),
                    // The player half (auto-selecting the subtitle track) applies to every playback,
                    // including manual stream picks, so the row is never locked.
                    subtitle: L10n.string(
                        "tvos_settings_match_subtitle_language_subtitle",
                        fallback: "Turn on the subtitle track matching Preferred Subtitle in the player. With Auto Select Stream, also prefer links that have it."
                    ),
                    isOn: $smartSubtitleMatching,
                    accentColor: accentColor
                )
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_stream_sources_sorting", fallback: "Source Filters & Sorting"),
                subtitle: L10n.string(
                    "tvos_settings_stream_sources_sorting_subtitle",
                    fallback: "Stream ranking, debrid cache filters, and codec priorities"
                )
            ) {
                SettingsOptionRow(
                    title: L10n.string("tvos_settings_stream_sort", fallback: "Stream Sort"),
                    subtitle: L10n.string("tvos_settings_stream_sort_subtitle", fallback: "Default ordering when opening sources (Quality merges all add-ons and ranks by 4K/1080p)"),
                    selection: $streamSortOption,
                    options: streamSortModes,
                    accentColor: accentColor
                )
                .disabled(recommendedStreamSort)

                SettingsToggleRow(
                    title: L10n.string("stream_sort_recommended", fallback: "Nuvio Recommended"),
                    subtitle: L10n.string("stream_sort_recommended_setting_subtitle", fallback: "Ranks available sources using information reported by add-ons. Metadata may be incomplete or inaccurate; playback quality is not guaranteed."),
                    isOn: $recommendedStreamSort,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_cached_only", fallback: "Cached Only"),
                    subtitle: L10n.string("tvos_settings_prefer_debrid_cached_links_in_auto_selec_57c11672", fallback: "Prefer debrid-cached links in auto-select and the stream picker filter"),
                    isOn: $cachedOnlyStreams,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_prefer_hardware_codecs", fallback: "Prefer Hardware Decoded Streams"),
                    subtitle: L10n.string("tvos_settings_prefer_hardware_codecs_subtitle", fallback: "Prioritize HEVC and H.264 streams over AV1 for 4K content to prevent high CPU load (300%+), reduce heat, and ensure native Dolby Vision and HDR support on Apple TV"),
                    isOn: $preferHardwareDecodedStreams,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_preserve_addon_order", fallback: "Preserve Addon Results & Order"),
                    subtitle: L10n.string("tvos_settings_preserve_addon_order_subtitle", fallback: "Use add-on stream results directly without quality-based filtering or reordering (ideal for AIOStreams and pre-filtered setups)"),
                    isOn: $preserveAddonStreamOrder,
                    accentColor: accentColor
                )
            }

            SettingsGroup(
                title: L10n.string("tvos_playback_audio_subtitles", fallback: "Audio & Subtitle Languages"),
                subtitle: L10n.string(
                    "tvos_playback_audio_subtitles_subtitle",
                    fallback: "Default language preferences for audio and subtitle tracks"
                )
            ) {
                SettingsActionRow(
                    title: L10n.string("tvos_playback_preferred_audio", fallback: "Preferred Audio"),
                    subtitle: L10n.string(
                        "tvos_playback_preferred_audio_subtitle",
                        fallback: "Default audio language"
                    ),
                    value: audioLanguageSummary,
                    accentColor: accentColor
                ) {
                    onAudioLanguage()
                }
                .focused(languageFocus, equals: .audio)

                SettingsActionRow(
                    title: L10n.string(
                        "tvos_playback_preferred_subtitle",
                        fallback: "Preferred Subtitle"
                    ),
                    subtitle: L10n.string(
                        "tvos_playback_preferred_subtitle_subtitle",
                        fallback: "Choose any number of languages in priority order"
                    ),
                    value: subtitleLanguageSummary,
                    accentColor: accentColor
                ) {
                    onSubtitleLanguages()
                }
                .focused(languageFocus, equals: .subtitles)

                SettingsToggleRow(
                    title: L10n.string("tvos_playback_forced_subtitles", fallback: "Forced Subtitles"),
                    subtitle: L10n.string(
                        "tvos_playback_forced_subtitles_subtitle",
                        fallback: "Use forced subtitles when a matching track exists"
                    ),
                    isOn: $forcedSubtitles,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_playback_prefer_external_subtitles", fallback: "Prefer External Subtitles"),
                    subtitle: L10n.string(
                        "tvos_playback_prefer_external_subtitles_subtitle",
                        fallback: "Prefer add-on subtitles over embedded file subtitles when matching your preferred language"
                    ),
                    isOn: $preferExternalSubtitles,
                    accentColor: accentColor
                )

                SettingsChoiceRow(
                    title: L10n.string("tvos_playback_preferred_subtitle_format", fallback: "Preferred Subtitle Format"),
                    subtitle: L10n.string(
                        "tvos_playback_preferred_subtitle_format_subtitle",
                        fallback: "Prefer a subtitle format when multiple tracks match your language. Falls back if unavailable."
                    ),
                    selection: $preferredSubtitleFormat,
                    options: SubtitleFormatPreference.allCases.map(\.rawValue),
                    optionLabels: Dictionary(
                        uniqueKeysWithValues: SubtitleFormatPreference.allCases.map { ($0.rawValue, $0.displayTitle) }
                    ),
                    accentColor: accentColor
                )

                SettingsOptionRow(
                    title: L10n.string("tvos_settings_ass_ssa_override", fallback: "ASS/SSA Override"),
                    subtitle: L10n.string("tvos_settings_ass_ssa_override_subtitle", fallback: "Off preserves authored styling and positioning. Strip forces dialogue into app style. Scale keeps layout with size adjust. Force applies style aggressively."),
                    selection: $assOverrideMode,
                    options: assModes,
                    accentColor: accentColor
                )
            }

        }
        .onReceive(NotificationCenter.default.publisher(for: TVSceneTabOrder.changedNotification).receive(on: RunLoop.main)) { _ in
            refreshInSightSectionsSummary()
        }
        .onReceive(NotificationCenter.default.publisher(for: ProfileSettings.settingsChangedNotification).receive(on: RunLoop.main)) { _ in
            refreshInSightSectionsSummary()
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
            refreshInSightSectionsSummary()
        }
        .onAppear {
            refreshInSightSectionsSummary()
            let canonical = PlayerEngineSetting.migrated(from: playerEngine).settingsRawValue
            if playerEngine != canonical {
                playerEngine = canonical
            }
        }
        .fullScreenCover(isPresented: $showingPlayerButtonSettings) {
            SettingsFeatureSettingsSheet(
                title: L10n.string("tvos_playback_player_buttons", fallback: "Player Buttons"),
                subtitle: L10n.string(
                    "tvos_settings_player_buttons_manage_subtitle",
                    fallback: "Choose which player buttons appear and arrange their left-to-right order"
                )
            ) {
                PlayerButtonsSettingsSection(
                    accentColor: accentColor,
                    playerShowPiP: $playerShowPiP,
                    playerShowEpisodes: $playerShowEpisodes,
                    playerShowSources: $playerShowSources,
                    playerShowSubtitles: $playerShowSubtitles,
                    playerShowAudio: $playerShowAudio,
                    playerShowSpeed: $playerShowSpeed
                )
            }
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .fullScreenCover(isPresented: $showingInSightSectionsSettings) {
            SettingsFeatureSettingsSheet(
                title: L10n.string("tvos_settings_insight_sections", fallback: "InSight Sections"),
                subtitle: L10n.string(
                    "tvos_settings_insight_sections_manage_subtitle",
                    fallback: "Enable InSight, choose its tabs, and arrange them in the panel"
                )
            ) {
                InSightSectionsSettingsSection(
                    accentColor: accentColor,
                    sceneFeatureEnabled: $sceneFeatureEnabled
                )
            }
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .fullScreenCover(isPresented: $showingAudioVideoProcessingSettings) {
            SettingsFeatureSettingsSheet(
                title: L10n.string("tvos_settings_audio_video_processing", fallback: "Audio & Video Processing"),
                subtitle: L10n.string(
                    "tvos_settings_audio_video_processing_manage_subtitle",
                    fallback: "Advanced audio and video rendering, HDR/FEL reshaping, upscaling, and disk caching"
                )
            ) {
                AudioVideoProcessingSettingsSection(accentColor: accentColor)
            }
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }

    private var visiblePlayerButtonCount: Int {
        [playerShowPiP, playerShowEpisodes, playerShowSources, playerShowSubtitles, playerShowAudio, playerShowSpeed]
            .filter { $0 }
            .count
    }

    private func refreshInSightSectionsSummary() {
        let count = TVSceneTabOrder.enabledTabCount()
        guard inSightSectionsEnabledCount != count else { return }
        inSightSectionsEnabledCount = count
    }

    private var audioLanguageSummary: String {
        SubtitleLanguagePreferences.audioSettingsOptions.contains(audioLanguage)
            ? audioLanguage
            : "System"
    }

    private var trailerSourceOptions: [String] {
        TrailerSourceMode.allCases.map(\.rawValue)
    }

    private var trailerSourceLabels: [String: String] {
        Dictionary(uniqueKeysWithValues: TrailerSourceMode.allCases.map { ($0.rawValue, $0.displayTitle) })
    }

    private var trailerLanguageOptions: [String] {
        [TrailerLanguagePreference.autoValue, TrailerLanguagePreference.followAppValue]
            + AppLanguage.pickerLanguages.filter { $0 != .system }.map(\.tag)
    }

    private var trailerLanguageLabels: [String: String] {
        var labels: [String: String] = [
            TrailerLanguagePreference.autoValue: L10n.string("tvos_settings_option_auto", fallback: "Auto"),
            TrailerLanguagePreference.followAppValue: L10n.string("appearance_language", fallback: "App Language")
        ]
        for language in AppLanguage.pickerLanguages where language != .system {
            labels[language.tag] = language.nativeDisplayName
        }
        return labels
    }

    private var trailerLanguageSelection: Binding<String> {
        Binding(
            get: {
                let trimmed = trailerLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty || trimmed.caseInsensitiveCompare(TrailerLanguagePreference.autoValue) == .orderedSame {
                    return TrailerLanguagePreference.autoValue
                }
                if trimmed.caseInsensitiveCompare(TrailerLanguagePreference.followAppValue) == .orderedSame {
                    return TrailerLanguagePreference.followAppValue
                }
                let matched = AppLanguage.fromStored(trimmed)
                if matched != .system {
                    return matched.tag
                }
                if let base = trimmed.replacingOccurrences(of: "_", with: "-").split(separator: "-").first.map(String.init) {
                    let baseMatch = AppLanguage.fromStored(base)
                    if baseMatch != .system {
                        return baseMatch.tag
                    }
                }
                return TrailerLanguagePreference.autoValue
            },
            set: { newValue in
                trailerLanguage = newValue
            }
        )
    }

    private var subtitleLanguageSummary: String {
        let ordered = SubtitleLanguagePreferences.ordered(
            encoded: subtitleLanguages,
            primary: subtitleLanguage,
            secondary: subtitleLanguageSecondary,
            tertiary: subtitleLanguageTertiary
        )
        guard !ordered.isEmpty else { return L10n.string("tvos_settings_system", fallback: "System") }
        guard ordered.count > 2 else { return ordered.joined(separator: ", ") }
        return "\(ordered[0]), \(ordered[1]) +\(ordered.count - 2)"
    }
}

@MainActor
private struct AudioVideoProcessingSettingsSection: View {
    let accentColor: Color

    @AppStorage(SettingsKey.trueHDSpatialAudio) private var trueHDSpatialAudio = false
    @AppStorage(SettingsKey.losslessAudioBridge) private var losslessAudioBridge = false
    @AppStorage(SettingsKey.preserveSubwooferBassInStereo) private var preserveSubwooferBassInStereo = false
    @AppStorage(SettingsKey.loudnessNormalizer) private var loudnessNormalizer = false
    @AppStorage(SettingsKey.loudnessTargetPreset) private var loudnessTargetPreset = "standard"
    @AppStorage(SettingsKey.preferDualLayerDolbyVision) private var preferDualLayerDolbyVision = false
    @AppStorage(SettingsKey.dualLayerRoute) private var dualLayerRoute = "softwareHost"
    @AppStorage(SettingsKey.foldsDolbyVisionFEL) private var foldsDolbyVisionFEL = false
    @AppStorage(SettingsKey.lowResUpscaling) private var lowResUpscaling = true
    @AppStorage(SettingsKey.upscaleScaler) private var upscaleScaler = "smart"
    @AppStorage(SettingsKey.hybridDiskCacheEnabled) private var hybridDiskCacheEnabled = false
    @AppStorage(SettingsKey.hybridDiskCacheLimitGB) private var hybridDiskCacheLimitGB = 20

    private let dualLayerRoutes = ["softwareHost", "avPlayerOutput"]
    private let upscaleScalers = ["smart", "lineArt", "automatic", "off"]
    private let loudnessTargetPresets = ["standard", "night", "boost"]
    private let diskCacheLimitOptions = ["5 GB", "10 GB", "20 GB", "30 GB", "50 GB"]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(
                title: L10n.string("tvos_settings_audio_processing", fallback: "Audio Processing"),
                subtitle: L10n.string(
                    "tvos_settings_audio_processing_subtitle",
                    fallback: "Spatial audio, lossless audio bridge, bass downmixing, and loudness normalization"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_truehd_spatial_audio", fallback: "Atmos & DTS:X Spatial Audio (Beta)"),
                    subtitle: L10n.string(
                        "tvos_settings_truehd_spatial_audio_subtitle",
                        fallback: "Render TrueHD Atmos and DTS:X to 9.1.6 using lossy APAC. Requires tvOS 26+ and AetherEngine; applies to the next playback."
                    ),
                    isOn: $trueHDSpatialAudio,
                    accentColor: accentColor
                )
                .settingsEntryAnchor()
                .disabled(!SpatialAudioSettings.isSupported)
                .opacity(SpatialAudioSettings.isSupported ? 1 : 0.46)

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_lossless_audio_bridge",
                        fallback: "Lossless Audio Bridge (eARC / AVR)"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_lossless_audio_bridge_subtitle",
                        fallback: "AetherEngine only. Transcodes non-streamable surround audio (TrueHD, DTS-HD MA, Opus) to 24-bit 7.1 LPCM for AVRs and eARC soundbars. Off uses 5.1 Dolby Digital Plus for ARC compatibility."
                    ),
                    isOn: $losslessAudioBridge,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_preserve_subwoofer_bass",
                        fallback: "Preserve Subwoofer Bass in Stereo"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_preserve_subwoofer_bass_subtitle",
                        fallback: "AetherEngine only. When downmixing surround (5.1/7.1) to stereo for soundbars, headphones, or 2.1 systems, folds the LFE subwoofer channel into stereo instead of discarding it."
                    ),
                    isOn: $preserveSubwooferBassInStereo,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_loudness_normalizer",
                        fallback: "Audio Loudness Normalizer (EBU R128)"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_loudness_normalizer_subtitle",
                        fallback: "AetherEngine only. Automatically lifts quiet audio and dialogue up to +18 dB using real-time EBU R128 integrated loudness tracking without latency or distortion."
                    ),
                    isOn: $loudnessNormalizer,
                    accentColor: accentColor
                )

                if loudnessNormalizer {
                    SettingsOptionRow(
                        title: L10n.string("tvos_settings_loudness_target", fallback: "Loudness Target"),
                        subtitle: L10n.string(
                            "tvos_settings_loudness_target_subtitle",
                            fallback: "Standard (-24 LUFS) is the broadcast reference. Night (-20 LUFS) provides extra dialogue lift for quiet environments. Boost (-16 LUFS) provides maximum gain for quiet movies."
                        ),
                        selection: $loudnessTargetPreset,
                        options: loudnessTargetPresets,
                        accentColor: accentColor,
                        optionLabel: { preset in
                            switch preset {
                            case "night":
                                return "Night Listening (-20 LUFS)"
                            case "boost":
                                return "Quiet Source Boost (-16 LUFS)"
                            default:
                                return "Cinema / Standard (-24 LUFS)"
                            }
                        }
                    )
                }
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_video_processing", fallback: "Video Processing"),
                subtitle: L10n.string(
                    "tvos_settings_video_processing_subtitle",
                    fallback: "Profile 7 Dolby Vision FEL, dynamic curves, and intelligent upscaling"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_prefer_dual_layer_dolby_vision",
                        fallback: "Full Dolby Vision P7 FEL (Experimental)"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_prefer_dual_layer_dolby_vision_subtitle",
                        fallback: "AetherEngine only. When off, Profile 7 FEL uses native hardware decoding with fast single-layer conversion. Turn on for full pixel-level dual-layer composition. Applies next playback."
                    ),
                    isOn: Binding(
                        get: { preferDualLayerDolbyVision },
                        set: { newValue in
                            preferDualLayerDolbyVision = newValue
                            if newValue {
                                #if canImport(AetherEngine)
                                Task(priority: .utility) {
                                    await AetherEngine.prewarmDualLayerDolbyVision()
                                }
                                #endif
                            }
                        }
                    ),
                    accentColor: accentColor
                )

                if preferDualLayerDolbyVision {
                    SettingsOptionRow(
                        title: L10n.string("tvos_settings_dual_layer_route", fallback: "Dual-Layer Route"),
                        subtitle: L10n.string(
                            "tvos_settings_dual_layer_route_subtitle",
                            fallback: "Software Host decodes both layers via CPU/Metal (default). AVPlayer Output composes over native hardware video output (lower memory)."
                        ),
                        selection: $dualLayerRoute,
                        options: dualLayerRoutes,
                        accentColor: accentColor,
                        optionLabel: { route in
                            switch route {
                            case "avPlayerOutput":
                                return "AVPlayer Output (Lower Memory)"
                            default:
                                return "Software Host (Default)"
                            }
                        }
                    )
                }

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_folds_dolby_vision_fel",
                        fallback: "Dolby Vision FEL Dynamic Curves"
                    ),
                    subtitle: L10n.string(
                        "tvos_settings_folds_dolby_vision_fel_subtitle",
                        fallback: "AetherEngine only. On performs full scene-by-scene Profile 7 FEL curve reshaping for HDR displays. Off uses fast Profile 8.1 fallback for instantaneous seeks on 4K remuxes."
                    ),
                    isOn: $foldsDolbyVisionFEL,
                    accentColor: accentColor
                )

                SettingsOptionRow(
                    title: L10n.string("tvos_settings_upscale_scaler", fallback: "Upscaling Mode"),
                    subtitle: L10n.string(
                        "tvos_settings_upscale_scaler_subtitle",
                        fallback: "AetherEngine only. Auto applies Anime4K to animation, MetalFX below 1080p, and Lanczos-3 for 1080p SDR movies & TV shows. You can also force a specific engine or turn upscaling off."
                    ),
                    selection: Binding(
                        get: {
                            lowResUpscaling ? upscaleScaler : "off"
                        },
                        set: { newValue in
                            if newValue == "off" {
                                lowResUpscaling = false
                                upscaleScaler = "off"
                            } else {
                                lowResUpscaling = true
                                upscaleScaler = newValue
                            }
                        }
                    ),
                    options: upscaleScalers,
                    accentColor: accentColor,
                    optionLabel: { scaler in
                        switch scaler {
                        case "smart":
                            return L10n.string("tvos_settings_upscale_auto", fallback: "Auto (Content-Adaptive)")
                        case "lineArt":
                            return L10n.string("tvos_settings_upscale_anime", fallback: "Anime (Anime4K)")
                        case "automatic":
                            return L10n.string("tvos_settings_upscale_metal", fallback: "MetalFX (Super Resolution)")
                        case "off":
                            return L10n.string("tvos_settings_upscale_off", fallback: "Off")
                        default:
                            return L10n.string("tvos_settings_upscale_auto", fallback: "Auto (Content-Adaptive)")
                        }
                    }
                )
            }

            SettingsGroup(
                title: L10n.string("tvos_settings_stream_disk_cache", fallback: "Disk Cache"),
                subtitle: L10n.string(
                    "tvos_settings_stream_disk_cache_subtitle",
                    fallback: "Persistent stream cache on Apple TV SSD for instant seeks and rewinds"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_hybrid_disk_cache", fallback: "Hybrid Disk Cache"),
                    subtitle: L10n.string(
                        "tvos_settings_hybrid_disk_cache_subtitle",
                        fallback: "3-tier cache to Apple TV SSD (Demand, 10-min forward fill, whole-file background archive) with instant seek and rewind."
                    ),
                    isOn: $hybridDiskCacheEnabled,
                    accentColor: accentColor
                )

                if hybridDiskCacheEnabled {
                    SettingsOptionRow(
                        title: L10n.string("tvos_settings_disk_cache_limit", fallback: "Disk Cache Limit"),
                        subtitle: L10n.string(
                            "tvos_settings_disk_cache_limit_subtitle",
                            fallback: "Maximum storage allocated for stream disk cache. Older titles are pruned automatically."
                        ),
                        selection: Binding(
                            get: { "\(hybridDiskCacheLimitGB) GB" },
                            set: { newValue in
                                hybridDiskCacheLimitGB = Int(newValue.replacingOccurrences(of: " GB", with: "")) ?? 20
                            }
                        ),
                        options: diskCacheLimitOptions,
                        accentColor: accentColor
                    )
                }
            }
        }
    }
}

@MainActor
private struct PlayerButtonsSettingsSection: View {
    let accentColor: Color
    @Binding var playerShowPiP: Bool
    @Binding var playerShowEpisodes: Bool
    @Binding var playerShowSources: Bool
    @Binding var playerShowSubtitles: Bool
    @Binding var playerShowAudio: Bool
    @Binding var playerShowSpeed: Bool

    @State private var buttons: [TVPlayerButton] = TVPlayerButtonOrder.currentOrder()
    @FocusState private var focusedButtonID: String?

    var body: some View {
        SettingsGroup(
            title: L10n.string("tvos_settings_player_transport_controls", fallback: "Transport Controls"),
            subtitle: L10n.string(
                "tvos_settings_player_transport_controls_subtitle",
                fallback: "Enable and order the PiP, Episodes, Sources, Subtitles, Audio, and Speed buttons."
            )
        ) {
            SettingsActionRow(
                title: L10n.string("action_reset", fallback: "Reset"),
                subtitle: L10n.string(
                    "tvos_settings_reset_player_buttons_subtitle",
                    fallback: "Restore the default button order and visibility"
                ),
                value: L10n.string("action_reset", fallback: "Reset"),
                accentColor: accentColor
            ) {
                reset()
            }

            ForEach(Array(buttons.enumerated()), id: \.element.id) { index, button in
                HStack(spacing: 14) {
                    Button {
                        toggle(button)
                    } label: {
                        SettingsRowShell(isFocused: focusedButtonID == button.id, accentColor: accentColor) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(button.title)
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundColor(isEnabled(button) ? .white : .white.opacity(0.46))
                                    .lineLimit(1)

                                Text(subtitle(for: button))
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.white.opacity(isEnabled(button) ? 0.56 : 0.36))
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 20)

                            Text(isEnabled(button)
                                 ? L10n.string("settings_fusion_badge_url_active", fallback: "Active")
                                 : L10n.string("tvos_settings_disabled", fallback: "Disabled"))
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(isEnabled(button) ? .white.opacity(0.7) : .white.opacity(0.42))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(PosterCardButtonStyle())
                    .focused($focusedButtonID, equals: button.id)
                    .focusEffectDisabledIfAvailable()
                    .entryLockable()

                    AddonReorderButton(systemImage: "chevron.up", disabled: index == 0) {
                        move(index, up: true)
                    }
                    AddonReorderButton(systemImage: "chevron.down", disabled: index == buttons.count - 1) {
                        move(index, up: false)
                    }
                }
                .id(button.id)
            }

        }
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: TVPlayerButtonOrder.changedNotification).receive(on: RunLoop.main)) { _ in
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: ProfileSettings.settingsChangedNotification).receive(on: RunLoop.main)) { _ in
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
            reload()
        }
    }

    private func reload() {
        let currentOrder = TVPlayerButtonOrder.currentOrder()
        guard buttons != currentOrder else { return }
        buttons = currentOrder
    }

    private func move(_ index: Int, up: Bool) {
        let target = up ? index - 1 : index + 1
        guard buttons.indices.contains(index), buttons.indices.contains(target) else { return }
        buttons.swapAt(index, target)
        TVPlayerButtonOrder.saveOrder(buttons)
    }

    private func isEnabled(_ button: TVPlayerButton) -> Bool {
        switch button {
        case .pip: return playerShowPiP
        case .episodes: return playerShowEpisodes
        case .sources: return playerShowSources
        case .subtitles: return playerShowSubtitles
        case .audio: return playerShowAudio
        case .speed: return playerShowSpeed
        }
    }

    private func toggle(_ button: TVPlayerButton) {
        switch button {
        case .pip: playerShowPiP.toggle()
        case .episodes: playerShowEpisodes.toggle()
        case .sources: playerShowSources.toggle()
        case .subtitles: playerShowSubtitles.toggle()
        case .audio: playerShowAudio.toggle()
        case .speed: playerShowSpeed.toggle()
        }
    }

    private func subtitle(for button: TVPlayerButton) -> String {
        switch button {
        case .pip:
            return L10n.string("tvos_settings_player_pip_subtitle", fallback: "Show the Picture in Picture button in player controls")
        case .episodes:
            return L10n.string("tvos_settings_player_episodes_subtitle", fallback: "Show the Episodes panel button when watching series")
        case .sources:
            return L10n.string("tvos_settings_player_sources_subtitle", fallback: "Show the alternate streams and sources button")
        case .subtitles:
            return L10n.string("tvos_settings_player_subtitles_subtitle", fallback: "Show the native subtitle selector button in player controls")
        case .audio:
            return L10n.string("tvos_settings_player_audio_subtitle", fallback: "Show the native audio and sound adjustments button in player controls")
        case .speed:
            return L10n.string("tvos_settings_player_speed_subtitle", fallback: "Show the quick playback speed button in player controls")
        }
    }

    private func reset() {
        playerShowPiP = true
        playerShowEpisodes = true
        playerShowSources = true
        playerShowSubtitles = true
        playerShowAudio = true
        playerShowSpeed = true
        TVPlayerButtonOrder.resetToDefaults()
        reload()
    }
}

@MainActor
private struct InSightSectionsSettingsSection: View {
    let accentColor: Color
    @Binding var sceneFeatureEnabled: Bool

    @State private var tabs: [SceneTab] = TVSceneTabOrder.currentOrder()
    @State private var disabledTabs: Set<SceneTab> = TVSceneTabOrder.disabledTabs()
    @FocusState private var focusedTabID: String?

    var body: some View {
        SettingsGroup(
            title: L10n.string("tvos_settings_insight_sections", fallback: "InSight Sections"),
            subtitle: L10n.string(
                "tvos_settings_insight_sections_subtitle",
                fallback: "Choose which InSight panel tabs appear and set their order"
            )
        ) {
            SettingsToggleRow(
                title: L10n.string("tvos_settings_enable_insight", fallback: "Enable InSight"),
                subtitle: L10n.string(
                    "tvos_settings_enable_insight_subtitle",
                    fallback: "Allow opening the InSight panel during playback"
                ),
                isOn: $sceneFeatureEnabled,
                accentColor: accentColor
            )

            SettingsActionRow(
                title: L10n.string("action_reset", fallback: "Reset"),
                subtitle: L10n.string(
                    "tvos_settings_reset_insight_sections_subtitle",
                    fallback: "Restore the default section order and visibility, and enable InSight"
                ),
                value: L10n.string("action_reset", fallback: "Reset"),
                accentColor: accentColor
            ) {
                reset()
            }

            ForEach(Array(tabs.enumerated()), id: \.element.id) { index, tab in
                HStack(spacing: 14) {
                    Button {
                        toggle(tab)
                    } label: {
                        SettingsRowShell(isFocused: focusedTabID == tab.id, accentColor: accentColor) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(title(for: tab))
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundColor(isEnabled(tab) ? .white : .white.opacity(0.46))
                                    .lineLimit(1)

                                Text(subtitle(for: tab))
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.white.opacity(isEnabled(tab) ? 0.56 : 0.36))
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 20)

                            Text(isEnabled(tab)
                                 ? L10n.string("settings_fusion_badge_url_active", fallback: "Active")
                                 : L10n.string("tvos_settings_disabled", fallback: "Disabled"))
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(isEnabled(tab) ? .white.opacity(0.7) : .white.opacity(0.42))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(PosterCardButtonStyle())
                    .focused($focusedTabID, equals: tab.id)
                    .focusEffectDisabledIfAvailable()
                    .entryLockable()

                    AddonReorderButton(systemImage: "chevron.up", disabled: index == 0) {
                        move(index, up: true)
                    }
                    AddonReorderButton(systemImage: "chevron.down", disabled: index == tabs.count - 1) {
                        move(index, up: false)
                    }
                }
                .id(tab.id)
            }
        }
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: TVSceneTabOrder.changedNotification).receive(on: RunLoop.main)) { _ in
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: ProfileSettings.settingsChangedNotification).receive(on: RunLoop.main)) { _ in
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
            reload()
        }
    }

    private func reload() {
        let currentOrder = TVSceneTabOrder.currentOrder()
        if tabs != currentOrder {
            tabs = currentOrder
        }
        let currentDisabledTabs = TVSceneTabOrder.disabledTabs()
        if disabledTabs != currentDisabledTabs {
            disabledTabs = currentDisabledTabs
        }
    }

    private func isEnabled(_ tab: SceneTab) -> Bool {
        !disabledTabs.contains(tab)
    }

    private func toggle(_ tab: SceneTab) {
        TVSceneTabOrder.setTabEnabled(tab, isEnabled: !isEnabled(tab))
        reload()
    }

    private func move(_ index: Int, up: Bool) {
        let target = up ? index - 1 : index + 1
        guard tabs.indices.contains(index), tabs.indices.contains(target) else { return }
        tabs.swapAt(index, target)
        TVSceneTabOrder.saveOrder(tabs)
    }

    private func subtitle(for tab: SceneTab) -> String {
        switch tab {
        case .chapters:
            return L10n.string("tvos_settings_insight_chapters_subtitle", fallback: "The file's chapters, with stills")
        case .autoSync:
            return L10n.string("tvos_settings_insight_autosync_subtitle", fallback: "Sync add-on subtitles by hand, with diagnostics")
        case .scene:
            return L10n.string("tvos_settings_insight_scene_subtitle", fallback: "Cast and song recognition")
        case .info:
            return L10n.string("tvos_settings_insight_info_subtitle", fallback: "Playback engine and stream details")
        case .upNext:
            return L10n.string("tvos_settings_insight_up_next_subtitle", fallback: "Details for the next episode")
        case .watchParty:
            return L10n.string("tvos_settings_insight_watch_party_subtitle", fallback: "Watch Party session controls")
        }
    }

    private func title(for tab: SceneTab) -> String {
        if tab == .scene {
            return L10n.string("tvos_settings_player_scene", fallback: "Scene (InSight)")
        }
        return tab.localizedTitle
    }

    private func reset() {
        sceneFeatureEnabled = true
        TVSceneTabOrder.resetToDefaults()
        reload()
    }
}
