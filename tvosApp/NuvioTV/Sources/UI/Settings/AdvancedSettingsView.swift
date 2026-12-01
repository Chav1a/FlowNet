import SwiftUI

struct AdvancedSettingsView: View {
    let accentColor: Color

    @AppStorage(PlaybackTimelineRecorder.enabledKey) private var timelineEnabled = false
    @State private var showingPlaybackHistory = false
    @AppStorage(SettingsKey.fastNavigation) private var fastNavigation = false
    @AppStorage(SettingsKey.playbackDiagnostics) private var playbackDiagnostics = false
    @AppStorage(SettingsKey.playbackDebug) private var playbackDebug = false
    @State private var isClearingCache = false
    @State private var clearedCacheStatus: String?
    @AppStorage(SettingsKey.focusHighlighter) private var focusHighlighter = false
    @State private var continueWatchingRowDiagnostic: String?
    @State private var lastTrailerDiagnostic: String = TrailerPlaybackDiagnostics.shared.settingsSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(
                title: L10n.string("advanced_section_performance", fallback: "Navigation"),
                subtitle: L10n.string(
                    "tvos_advanced_focus",
                    fallback: "Remote focus behavior for dense rows"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("advanced_fast_horizontal_navigation", fallback: "Fast Horizontal Navigation"),
                    subtitle: L10n.string("tvos_settings_move_through_long_poster_rows_more_aggressively", fallback: "Move through long poster rows more aggressively"),
                    isOn: $fastNavigation,
                    accentColor: accentColor
                )
                .settingsEntryAnchor()
            }

            SettingsGroup(
                title: L10n.string("advanced_section_diagnostics", fallback: "Diagnostics"),
                subtitle: L10n.string(
                    "tvos_advanced_diagnostics",
                    fallback: "Local tools for debugging playback and focus"
                )
            ) {
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_playback_issue_reports", fallback: "Playback Issue Reports"),
                    subtitle: L10n.string("tvos_settings_keep_diagnostic_snapshots_after_failed_p_cd841397", fallback: "Keep diagnostic snapshots after failed playback attempts"),
                    isOn: $playbackDiagnostics,
                    accentColor: accentColor
                )

                #if os(tvOS)
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_persistent_playback_history", fallback: "Persistent Playback History"),
                    subtitle: L10n.string("tvos_settings_persistent_playback_history_detail", fallback: "Save recent playback actions on this Apple TV for troubleshooting. Off by default; no automatic upload."),
                    isOn: Binding(get: { timelineEnabled }, set: { enabled in
                        PlaybackTimelineRecorder.setEnabled(enabled)
                        timelineEnabled = enabled
                    }),
                    accentColor: accentColor
                )
                SettingsActionRow(
                    title: L10n.string("tvos_settings_view_playback_history", fallback: "View / Export Diagnostic History"),
                    subtitle: L10n.string("tvos_settings_view_playback_history_detail", fallback: "Inspect, delete or download recent diagnostic history from this Apple TV"),
                    value: L10n.string("action_open", fallback: "Open"),
                    accentColor: accentColor,
                    action: { showingPlaybackHistory = true }
                )
                #endif

                // Whether the app can hand its rows to the Top Shelf extension: a sideloaded
                // build only can when its signing kept the extension and the App Group in
                // both. When it did not, the subtitle says what is missing.
                SettingsActionRow(
                    title: L10n.string("tvos_settings_topshelf_status", fallback: "Top Shelf"),
                    subtitle: TopShelfSigningCheck.installed.problemDescription ?? L10n.format(
                        "tvos_settings_topshelf_status_detail",
                        fallback: "Data shared with the home screen row (App Group %@)",
                        topShelfAppGroupID
                    ),
                    value: TopShelfSigningCheck.installed.problem == nil
                        ? L10n.string("tvos_settings_topshelf_available", fallback: "OK")
                        : L10n.string("tvos_settings_topshelf_unavailable", fallback: "Unavailable"),
                    accentColor: accentColor,
                    action: {}
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_playback_debug_overlay", fallback: "Playback Debug Overlay"),
                    subtitle: L10n.string("tvos_settings_show_live_playback_engine_details", fallback: "Show live engine, pipeline, codec, HDR, resolution, frame-rate, audio and policy details while playing"),
                    isOn: $playbackDebug,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_focus_highlighter", fallback: "Focus Highlighter"),
                    subtitle: L10n.string("tvos_settings_draw_extra_focus_outlines_for_layout_debugging", fallback: "Draw extra focus outlines for layout debugging"),
                    isOn: $focusHighlighter,
                    accentColor: accentColor
                )

                // The pull either ran or it did not. Without this, a session the
                // server rejects looks identical to an account with no history:
                // both render an empty Continue Watching row.
                SettingsInfoRow(
                    title: L10n.string("tvos_settings_account_sync", fallback: "Account Sync"),
                    value: NuvioSyncManager.accountSyncDiagnostic,
                    isDiagnostic: true
                )

                SettingsInfoRow(
                    title: L10n.string("tvos_settings_addon_sync", fallback: "Add-on Sync"),
                    value: NuvioSyncManager.addonSyncDiagnostic,
                    isDiagnostic: true
                )

                // Reports how many synced rows arrived versus how many could be
                // rendered. A large "awaiting metadata" count means add-ons could
                // not resolve those titles — the history itself is still stored.
                SettingsInfoRow(
                    title: L10n.string("tvos_settings_watch_progress_sync", fallback: "Watch Progress Sync"),
                    value: NuvioSyncManager.progressSyncDiagnostic,
                    isDiagnostic: true
                )

                // Why the row holds what it holds: how many entries survived
                // each stage between the ledger and the screen.
                SettingsInfoRow(
                    title: L10n.string("tvos_settings_continue_watching_row", fallback: "Continue Watching Row"),
                    value: continueWatchingRowDiagnostic ?? "…",
                    isDiagnostic: true
                )
                .task {
                    // Read once as the row appears, away from the main thread: read in the
                    // body, every Continue Watching entry was decoded on each redraw.
                    continueWatchingRowDiagnostic = await ContinueWatchingStore.rowDiagnosticInBackground()
                }

                SettingsInfoRow(
                    title: L10n.string("tvos_settings_last_trailer_diagnostic", fallback: "Last Trailer"),
                    value: lastTrailerDiagnostic,
                    isDiagnostic: true
                )
                .onAppear {
                    lastTrailerDiagnostic = TrailerPlaybackDiagnostics.shared.settingsSummary
                }
                .onReceive(NotificationCenter.default.publisher(for: TrailerPlaybackDiagnostics.didUpdateNotification).receive(on: RunLoop.main)) { _ in
                    lastTrailerDiagnostic = TrailerPlaybackDiagnostics.shared.settingsSummary
                }
            }

            SettingsGroup(
                title: L10n.string("settings_cache_title", fallback: "Cache"),
                subtitle: L10n.string(
                    "settings_cache_subtitle",
                    fallback: "Temporary poster artwork, catalog order, and row data"
                )
            ) {
                SettingsActionRow(
                    title: L10n.string("settings_clear_cache", fallback: "Clear Cache"),
                    subtitle: L10n.string(
                        "settings_clear_cache_description",
                        fallback: "Keeps your settings and logins, but wipes cached posters, catalog order, and rows, then pulls fresh data from your account"
                    ),
                    value: cacheActionValue,
                    accentColor: accentColor,
                    action: clearCache
                )
            }

            SettingsGroup(title: L10n.string("subtitle_style_reset", fallback: "Reset"), subtitle: L10n.string("tvos_settings_clear_local_tvos_settings_saved_by_this_screen", fallback: "Clear local tvOS settings saved by this screen")) {
                SettingsActionRow(
                    title: L10n.string("tvos_settings_reset_settings", fallback: "Reset Settings"),
                    subtitle: L10n.string("tvos_settings_restore_the_core_settings_defaults", fallback: "Restore the core settings defaults"),
                    value: L10n.string("subtitle_style_reset", fallback: "Reset"),
                    accentColor: accentColor,
                    action: resetSettings
                )
            }
        }
        #if os(tvOS)
        .fullScreenCover(isPresented: $showingPlaybackHistory) {
            PlaybackDiagnosticHistoryView(accentColor: accentColor)
        }
        #endif
    }

    private var cacheActionValue: String {
        if isClearingCache {
            return L10n.string("action_clearing", fallback: "Clearing…")
        }
        if let status = clearedCacheStatus {
            return status
        }
        return L10n.string("action_clear", fallback: "Clear")
    }

    private func clearCache() {
        guard !isClearingCache else { return }
        isClearingCache = true
        clearedCacheStatus = nil
        Task { @MainActor in
            await AppCacheManager.clearCache()
            isClearingCache = false
            clearedCacheStatus = L10n.string("action_cleared", fallback: "Cleared")
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            clearedCacheStatus = nil
        }
    }

    private func resetSettings() {
        // Reset only the active profile's settings, not other profiles'.
        let defaults = ProfileSettings.current
        PlaybackTimelineRecorder.setEnabled(false)
        defaults.removeObject(forKey: PlaybackTimelineRecorder.enabledKey)
        _ = ProviderCredentialStore.removeAll(in: defaults, profileScope: ProfileSettings.activeProfileScope)
        ProviderCredentialStore.keys.forEach { defaults.removeObject(forKey: $0) }
        SettingsKey.all
            .filter {
                !SettingsKey.syncedViaAddonRPC.contains($0)
                    && !ProviderCredentialStore.keys.contains($0)
            }
            .forEach { defaults.removeObject(forKey: $0) }
        ProfileSettings.resetTrailerSoundPreference(in: defaults)
        defaults.removeObject(forKey: SettingsKey.homeCatalogDisabledAddonIDs)
        defaults.removeObject(forKey: SettingsKey.homeCatalogDisabledAddonNames)
        AISubtitleKeyStore.remove()
        Task { await AISubtitleTranslationCache.shared.removeAll(profileScope: ProfileSettings.activeProfileScope) }
    }
}
