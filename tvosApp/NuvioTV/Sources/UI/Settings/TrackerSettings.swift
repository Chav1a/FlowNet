import SwiftUI

struct TraktConnectionSettingsCard: View {
    @ObservedObject var viewModel: TraktSettingsViewModel
    let accentColor: Color
    let credentialsReady: Bool
    let onStartLogin: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            IntegrationStatusRow(logo: .trakt, title: statusTitle, subtitle: statusSubtitle)

            switch viewModel.mode {
            case .disconnected, .awaitingApproval:
                SettingsActionRow(
                    title: viewModel.mode == .awaitingApproval ? L10n.string("tvos_settings_continue_trakt_login", fallback: "Continue Trakt Login") : L10n.string("tvos_settings_connect_with_trakt", fallback: "Connect with Trakt"),
                    subtitle: credentialsReady
                        ? L10n.string("tvos_settings_scan_qr_or_enter_code_trakt", fallback: "Scan the QR or enter the code at trakt.tv/activate")
                        : L10n.string("tvos_settings_enter_trakt_credentials_first", fallback: "Enter your Trakt Client ID first"),
                    value: viewModel.mode == .awaitingApproval ? L10n.string("tvos_settings_resume", fallback: "Resume") : L10n.string("tvos_settings_connect", fallback: "Connect"),
                    accentColor: accentColor
                ) {
                    onStartLogin()
                }
                .opacity(credentialsReady ? 1 : 0.5)
                .disabled(!credentialsReady)
            case .connected:
                connectedBody
            }

            if let message = viewModel.statusMessage, !message.isEmpty, viewModel.mode == .connected {
                Text(message)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
            }

            if let error = viewModel.errorMessage, !error.isEmpty, viewModel.mode != .awaitingApproval {
                Text(error)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
            }
        }
    }

    private var connectedBody: some View {
        SettingsActionRow(
            title: L10n.string("tvos_settings_trakt_settings_title", fallback: "Trakt Settings"),
            subtitle: L10n.string("tvos_settings_trakt_settings_subtitle", fallback: "Account status, watched statistics, library, progress, comments, and recommendations"),
            value: L10n.string("tvos_settings_open", fallback: "Open"),
            accentColor: accentColor,
            action: onOpenSettings
        )
    }

    private var statusTitle: String {
        switch viewModel.mode {
        case .disconnected:
            return L10n.string("tvos_settings_not_connected", fallback: "Not connected")
        case .awaitingApproval:
            return L10n.string("tvos_settings_waiting_for_approval", fallback: "Waiting for approval")
        case .connected:
            let name = viewModel.resolvedDisplayName ?? "Trakt User"
            return L10n.format(
                "tvos_settings_connected_as_user",
                fallback: "Connected as %@",
                name
            )
        }
    }

    private var statusSubtitle: String {
        switch viewModel.mode {
        case .disconnected:
            return L10n.string(
                "tvos_settings_connect_trakt_qr_hint",
                fallback: "Connect with a QR code or activation code at trakt.tv/activate."
            )
        case .awaitingApproval:
            return L10n.string(
                "tvos_settings_finish_approving_trakt",
                fallback: "Finish approving this Apple TV in Trakt, or resume the login sheet."
            )
        case .connected:
            return L10n.string(
                "tvos_settings_trakt_profile_ready",
                fallback: "This profile can use Trakt-backed sync and metadata settings."
            )
        }
    }

}

/// Dedicated post-login Trakt page, matching the Android TV account screen.
struct TraktConnectedSettingsSheet: View {
    @ObservedObject var viewModel: TraktSettingsViewModel
    let accentColor: Color
    @Binding var watchProgressSource: TraktWatchProgressSource

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @State private var now = Date()
    @State private var showingDisconnectConfirmation = false

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Trakt")
                                .font(.system(size: 36, weight: .bold))
                                .foregroundColor(.white)

                            Text(connectedUsername.isEmpty == false
                                ? L10n.format("tvos_settings_simkl_manage_user_desc", fallback: "Connected as %@. Manage sync, metadata, and account options.", connectedUsername)
                                : L10n.string("tvos_settings_simkl_manage_desc", fallback: "Manage Trakt sync, metadata, and account options."))
                                .font(.system(size: 20, weight: .medium))
                                .foregroundColor(.white.opacity(0.62))
                        }

                        SettingsGroup(
                            title: L10n.string("account_title", fallback: "Account"),
                            subtitle: L10n.string("tvos_settings_trakt_account_info_subtitle", fallback: "Account information returned by Trakt")
                        ) {
                            if let displayName = viewModel.resolvedDisplayName {
                                SettingsInfoRow(title: L10n.string("account_username", fallback: "Username"), value: displayName)
                            }
                            SettingsInfoRow(
                                title: "Auth Protocol",
                                value: "OAuth 2.0 (Device Flow)"
                            )
                            if let expiresAt = viewModel.tokenExpiresAtMillis {
                                let seconds = max(Int((expiresAt - now.timeIntervalSince1970 * 1000) / 1000), 0)
                                let label = seconds == 0
                                    ? "Access token refresh is due"
                                    : "Access token refreshes in \(durationLabel(seconds: seconds))"
                                SettingsInfoRow(title: "Token Status", value: label)
                            }
                        }

                        SettingsGroup(
                            title: L10n.string("tvos_settings_watch_stats", fallback: "Watch Stats"),
                            subtitle: L10n.string("tvos_settings_trakt_watch_stats_subtitle", fallback: "Watched activity returned from your Trakt account")
                        ) {
                            TraktConnectedStatsStrip(
                                stats: viewModel.connectedStats,
                                isLoading: viewModel.isStatsLoading
                            )

                            SettingsActionRow(
                                title: L10n.string("tvos_settings_sync_now", fallback: "Sync Now"),
                                subtitle: L10n.string(
                                    "tvos_settings_refresh_trakt_user_info_and_cached_stats",
                                    fallback: "Refresh Trakt watch progress, account information, and watch stats"
                                ),
                                value: viewModel.isLoading
                                    ? L10n.string("tvos_settings_syncing", fallback: "Syncing")
                                    : L10n.string("tvos_settings_refresh", fallback: "Refresh"),
                                accentColor: accentColor
                            ) {
                                viewModel.refreshNow()
                            }
                            .disabled(viewModel.isLoading)
                        }

                        SettingsGroup(
                            title: L10n.string("tvos_settings_trakt_features", fallback: "Trakt Features"),
                            subtitle: L10n.string("tvos_settings_trakt_features_subtitle", fallback: "Choose how Trakt is used throughout FlowNet")
                        ) {
                            if watchProgressSource != .trakt {
                                SettingsToggleRow(
                                    title: L10n.string("tvos_settings_trakt_scrobble", fallback: "Scrobble Playback"),
                                    subtitle: L10n.string(
                                        "tvos_settings_trakt_scrobble_sheet_subtitle",
                                        fallback: "Send playback progress and watched updates to your Trakt account"
                                    ),
                                    isOn: Binding(
                                        get: { RemoteTrackingState.isScrobbleEnabled(for: .trakt) },
                                        set: { RemoteTrackingState.setScrobbleEnabled($0, for: .trakt) }
                                    ),
                                    accentColor: accentColor
                                )
                            }

                            SettingsChoiceRow(
                                title: L10n.string("trakt_library_source_dialog_title", fallback: "Library Source"),
                                subtitle: L10n.string("tvos_settings_trakt_library_source_subtitle", fallback: "Choose which library to use for saving and viewing your collection"),
                                selection: librarySourceSelection,
                                options: RemoteTrackingState.availableLibrarySources().map(\.label),
                                accentColor: accentColor
                            )

                            SettingsChoiceRow(
                                title: L10n.string("trakt_watch_progress_dialog_title", fallback: "Watch Progress"),
                                subtitle: L10n.string(
                                    "tvos_settings_choose_the_source_for_resume_and_continu_53af657c",
                                    fallback: "Choose the source for Resume, Continue Watching, and watched updates"
                                ),
                                selection: watchProgressSelection,
                                options: RemoteTrackingState.availableProgressSources().map(\.label),
                                accentColor: accentColor
                            )

                            ContinueWatchingWindowChoiceRow(viewModel: viewModel, accentColor: accentColor)

                            SettingsChoiceRow(
                                title: L10n.string("trakt_comments_dialog_title", fallback: "Comments"),
                                subtitle: L10n.string(
                                    "tvos_settings_show_trakt_reviews_on_metadata_screens",
                                    fallback: "Show Trakt reviews on metadata screens"
                                ),
                                selection: commentsSelection,
                                options: [onLabel, offLabel],
                                accentColor: accentColor
                            )

                            if !RemoteTrackingState.availableMoreLikeThisSources().isEmpty {
                                SettingsChoiceRow(
                                    title: L10n.string("tmdb_more_like_this_title", fallback: "More Like This"),
                                    subtitle: L10n.string(
                                        "tvos_settings_recommendation_source_for_related_titles",
                                        fallback: "Choose where recommendations come from on detail pages"
                                    ),
                                    selection: moreLikeThisSelection,
                                    options: RemoteTrackingState.availableMoreLikeThisSources().map(\.label),
                                    accentColor: accentColor
                                )
                            }
                        }

                        SettingsGroup(
                            title: L10n.string("account_login", fallback: "Account Login"),
                            subtitle: L10n.string("tvos_settings_trakt_account_login_subtitle", fallback: "Manage the Trakt connection for this FlowNet profile")
                        ) {
                            SettingsActionRow(
                                title: L10n.string("debrid_disconnect", fallback: "Disconnect"),
                                subtitle: L10n.string(
                                    "tvos_settings_remove_this_profile_s_trakt_tokens_from__60ff1f28",
                                    fallback: "Remove this profile's Trakt tokens from this Apple TV"
                                ),
                                value: L10n.string("debrid_disconnect", fallback: "Disconnect"),
                                accentColor: accentColor
                            ) {
                                showingDisconnectConfirmation = true
                            }
                            .disabled(viewModel.isLoading)
                        }

                        if let message = viewModel.statusMessage, !message.isEmpty {
                            Text(message)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.white.opacity(0.62))
                        }
                        if let error = viewModel.errorMessage, !error.isEmpty {
                            Text(error)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.red.opacity(0.9))
                        }
                    }
                    .frame(width: 1_000, alignment: .leading)
                    .padding(.horizontal, 52)
                    .padding(.vertical, 38)
                }
                .focusSection()
            }
        }
        .onExitCommand { dismiss() }
        .task {
            viewModel.reload()
            viewModel.loadConnectedData()
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                } catch {
                    return
                }
                now = Date()
            }
        }
        .onChange(of: viewModel.mode) { _, mode in
            if mode != .connected { dismiss() }
        }
        .confirmationDialog(
            "Disconnect Trakt?",
            isPresented: $showingDisconnectConfirmation,
            titleVisibility: .visible
        ) {
            Button(L10n.string("debrid_disconnect", fallback: "Disconnect"), role: .destructive) {
                viewModel.disconnect()
            }
            Button(L10n.string("action_cancel", fallback: "Cancel"), role: .cancel) {}
        }
    }

    private var connectedUsername: String {
        viewModel.resolvedDisplayName ?? "Trakt User"
    }

    private func durationLabel(seconds: Int) -> String {
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }

    private var librarySourceSelection: Binding<String> {
        Binding(
            get: { viewModel.librarySourceMode.label },
            set: { label in
                viewModel.setLibrarySourceMode(
                    TraktLibrarySourceMode.allCases.first { $0.label == label } ?? .local
                )
            }
        )
    }

    private var watchProgressSelection: Binding<String> {
        Binding(
            get: { viewModel.watchProgressSource.label },
            set: { label in
                viewModel.setWatchProgressSource(
                    TraktWatchProgressSource.allCases.first { $0.label == label } ?? .nuvioSync
                )
            }
        )
    }

    private var commentsSelection: Binding<String> {
        Binding(
            get: { viewModel.showMetaComments ? onLabel : offLabel },
            set: { viewModel.setShowMetaComments($0 == onLabel) }
        )
    }

    private var moreLikeThisSelection: Binding<String> {
        Binding(
            get: { viewModel.moreLikeThisSource.label },
            set: { label in
                viewModel.setMoreLikeThisSource(
                    TraktMoreLikeThisSource.allCases.first { $0.label == label } ?? .tmdb
                )
            }
        )
    }

    private var onLabel: String { L10n.string("subtitle_on", fallback: "On") }
    private var offLabel: String { L10n.string("playback_afr_off", fallback: "Off") }

}

struct ContinueWatchingWindowChoiceRow: View {
    @ObservedObject var viewModel: TraktSettingsViewModel
    let accentColor: Color
    private let options = [14, 30, 60, 90, 180, 365, TraktDefaults.continueWatchingDaysCapAll]

    var body: some View {
        SettingsChoiceRow(
            title: L10n.string("trakt_continue_watching_window", fallback: "Continue Watching Window"),
            subtitle: L10n.string("tvos_settings_continue_watching_window_subtitle", fallback: "Choose how much activity appears in Continue Watching"),
            selection: Binding(
                get: { label(viewModel.continueWatchingDaysCap) },
                set: { selected in
                    guard let days = options.first(where: { label($0) == selected }) else { return }
                    viewModel.setContinueWatchingDaysCap(days)
                }
            ),
            options: options.map(label),
            accentColor: accentColor
        )
    }

    private func label(_ days: Int) -> String {
        days == TraktDefaults.continueWatchingDaysCapAll ? "All history" : "\(days) days"
    }
}

private struct TraktConnectedStatsStrip: View {
    let stats: TraktCachedStats?
    let isLoading: Bool

    var body: some View {
        HStack(spacing: 0) {
            stat(value: stats?.moviesWatched, label: L10n.string("nav_movies", fallback: "Movies"))
            divider
            stat(value: stats?.showsWatched, label: L10n.string("trakt_stat_shows", fallback: "Shows"))
            divider
            stat(value: stats?.episodesWatched, label: L10n.string("tmdb_episodes_title", fallback: "Episodes"))
            divider
            stat(
                text: stats?.totalWatchedHours.map { "\($0)h" },
                label: L10n.string("tvos_settings_hours", fallback: "Watched Hours")
            )
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) { Divider().overlay(Color.white.opacity(0.16)) }
        .overlay(alignment: .bottom) { Divider().overlay(Color.white.opacity(0.16)) }
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.16))
            .frame(width: 1, height: 72)
    }

    private func stat(value: Int?, label: String) -> some View {
        stat(text: value.map(String.init), label: label)
    }

    private func stat(text: String?, label: String) -> some View {
        VStack(spacing: 7) {
            Text(text ?? (isLoading ? "..." : "-"))
                .font(.system(size: 27, weight: .semibold))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(.white.opacity(0.62))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct MdbListConnectedStatsStrip: View {
    let stats: MdbListWatchStats?
    let isLoading: Bool

    var body: some View {
        HStack(spacing: 0) {
            stat(value: stats?.moviesWatched, label: L10n.string("nav_movies", fallback: "Movies"))
            divider
            stat(value: stats?.showsWatched, label: L10n.string("trakt_stat_shows", fallback: "Shows"))
            divider
            stat(value: stats?.episodesWatched, label: L10n.string("tmdb_episodes_title", fallback: "Episodes"))
            divider
            stat(
                text: stats?.totalWatchedHours.map { "\($0)h" },
                label: L10n.string("tvos_settings_hours", fallback: "Watched Hours")
            )
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) { Divider().overlay(Color.white.opacity(0.16)) }
        .overlay(alignment: .bottom) { Divider().overlay(Color.white.opacity(0.16)) }
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.16))
            .frame(width: 1, height: 72)
    }

    private func stat(value: Int?, label: String) -> some View {
        stat(text: value.map(String.init), label: label)
    }

    private func stat(text: String?, label: String) -> some View {
        VStack(spacing: 7) {
            Text(text ?? (isLoading ? "..." : "-"))
                .font(.system(size: 27, weight: .semibold))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(.white.opacity(0.62))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Full-screen-style device login: large QR + activation code + auto-poll.
struct TraktDeviceLoginSheet: View {
    @ObservedObject var viewModel: TraktSettingsViewModel
    let accentColor: Color
    @Environment(\.dismiss) private var dismiss

    private var activationURL: String {
        if let code = viewModel.deviceUserCode, !code.isEmpty {
            return "https://trakt.tv/activate/\(code)"
        }
        return viewModel.verificationURL ?? "https://trakt.tv/activate"
    }

    var body: some View {
        VStack(spacing: 28) {
            Text(viewModel.mode == .connected ? L10n.string("tvos_settings_trakt_connected", fallback: "Trakt Connected") : L10n.string("tvos_settings_connect_trakt", fallback: "Connect Trakt"))
                .font(.system(size: 42, weight: .regular))
                .foregroundColor(.white)

            if viewModel.mode == .connected {
                if let displayName = viewModel.resolvedDisplayName {
                    Text(L10n.format("tvos_settings_signed_in_as", fallback: "Signed in as %@", displayName))
                        .font(.system(size: 23, weight: .medium))
                        .foregroundColor(.white.opacity(0.66))
                        .multilineTextAlignment(.center)
                } else {
                    Text(L10n.string(
                        "tvos_settings_this_apple_tv_is_linked_to_trakt",
                        fallback: "This Apple TV is linked to Trakt."
                    ))
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(.white.opacity(0.66))
                    .multilineTextAlignment(.center)
                }
                dialogButton(title: L10n.string("tvos_settings_done", fallback: "Done"), isPrimary: true) { dismiss() }
            } else if viewModel.deviceUserCode == nil && viewModel.errorMessage == nil {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                    .frame(height: 320)
                Text(viewModel.statusMessage ?? L10n.string("tvos_settings_starting_trakt_login", fallback: "Starting Trakt login…"))
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.white.opacity(0.64))
                dialogButton(title: L10n.string("action_cancel", fallback: "Cancel"), isPrimary: false) {
                    viewModel.cancelDeviceFlow()
                    dismiss()
                }
            } else if let code = viewModel.deviceUserCode, !code.isEmpty {
                Text(L10n.string("tvos_settings_trakt_qr_scan_hint", fallback: "Scan the QR on your phone, or open trakt.tv/activate and enter the code."))
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(.white.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if let image = QRCode.image(from: activationURL, scale: 10) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 300, height: 300)
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }

                VStack(spacing: 12) {
                    Text(code)
                        .font(.system(size: 54, weight: .bold, design: .rounded))
                        .tracking(4)
                        .foregroundColor(.white)
                        .accessibilityLabel(
                            L10n.format(
                                "tvos_settings_trakt_activation_code",
                                fallback: "Trakt activation code %@",
                                code
                            )
                        )
                    Text(activationURL)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.54))
                        .lineLimit(1)
                }

                HStack(spacing: 10) {
                    if viewModel.isPolling { ProgressView().tint(.white) }
                    Text(viewModel.statusMessage ?? L10n.string("trakt_waiting_approval", fallback: "Waiting for approval…"))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.64))
                }

                if let error = viewModel.errorMessage, !error.isEmpty {
                    Text(error)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 18) {
                    dialogButton(title: L10n.string("action_cancel", fallback: "Cancel"), isPrimary: false) {
                        viewModel.cancelDeviceFlow()
                        dismiss()
                    }
                    dialogButton(title: L10n.string("action_retry", fallback: "Retry"), isPrimary: true) {
                        viewModel.cancelDeviceFlow()
                        viewModel.connect()
                    }
                }
            } else {
                Text(viewModel.errorMessage ?? L10n.string("tvos_settings_unable_to_start_trakt_login", fallback: "Unable to start Trakt login."))
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
                    .multilineTextAlignment(.center)
                HStack(spacing: 18) {
                    dialogButton(title: L10n.string("action_close", fallback: "Close"), isPrimary: false) { dismiss() }
                    dialogButton(title: L10n.string("action_retry", fallback: "Retry"), isPrimary: true) { viewModel.connect() }
                }
            }
        }
        .frame(width: 960)
        .padding(.horizontal, 88)
        .padding(.vertical, 64)
        .onAppear {
            if viewModel.mode != .connected && viewModel.deviceUserCode == nil {
                viewModel.connect()
            } else if viewModel.mode == .awaitingApproval {
                viewModel.retryPolling()
            }
        }
        .onChange(of: viewModel.mode) { _, mode in
            if mode == .connected {
                // Brief success state then close.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    dismiss()
                }
            }
        }
    }

    @ViewBuilder
    private func dialogButton(title: String, isPrimary: Bool, action: @escaping () -> Void) -> some View {
        ProviderLoginGlassButton(title: title, isPrimary: isPrimary, action: action)
    }
}

struct SimklConnectionSettingsCard: View {
    @ObservedObject var viewModel: SimklSettingsViewModel
    let accentColor: Color
    let credentialsReady: Bool
    let onStartLogin: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            IntegrationStatusRow(logo: .simkl, title: statusTitle, subtitle: statusSubtitle)

            switch viewModel.mode {
            case .disconnected, .awaitingApproval:
                SettingsActionRow(
                    title: viewModel.mode == .awaitingApproval
                        ? L10n.string("tvos_settings_continue_simkl_login", fallback: "Continue Simkl Login")
                        : L10n.string("tvos_settings_connect_with_simkl", fallback: "Connect with Simkl"),
                    subtitle: credentialsReady
                        ? L10n.string("tvos_settings_simkl_scan_qr_hint", fallback: "Scan the QR or enter the PIN at simkl.com/pin")
                        : L10n.string("tvos_settings_simkl_enter_credentials_first", fallback: "Enter your Simkl Client ID first"),
                    value: viewModel.mode == .awaitingApproval
                        ? L10n.string("tvos_settings_resume", fallback: "Resume")
                        : L10n.string("tvos_settings_connect", fallback: "Connect"),
                    accentColor: accentColor
                ) {
                    onStartLogin()
                }
                .opacity(credentialsReady ? 1 : 0.5)
                .disabled(!credentialsReady)
            case .connected:
                SettingsActionRow(
                    title: L10n.string("tvos_settings_simkl_account_title", fallback: "Simkl Account"),
                    subtitle: L10n.string("tvos_settings_simkl_account_subtitle", fallback: "View the connected account or disconnect this profile"),
                    value: L10n.string("tvos_settings_open", fallback: "Open"),
                    accentColor: accentColor,
                    action: onOpenSettings
                )
            }

            if viewModel.mode == .connected && viewModel.isLegacyV1 {
                Text("Using legacy V1 Client ID. Register a V2 app at simkl.com/settings/developer and enter its Client ID above to enable OAuth 2.0.")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color(red: 1.0, green: 0.75, blue: 0.2))
            }

            if let message = viewModel.statusMessage,
               !message.isEmpty,
               viewModel.mode == .connected {
                Text(message)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
            }

            if let error = viewModel.errorMessage,
               !error.isEmpty,
               viewModel.mode != .awaitingApproval {
                Text(error)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
            }
        }
    }

    private var statusTitle: String {
        switch viewModel.mode {
        case .disconnected:
            return L10n.string("tvos_settings_not_connected", fallback: "Not connected")
        case .awaitingApproval:
            return L10n.string("tvos_settings_waiting_for_approval", fallback: "Waiting for approval")
        case .connected:
            let name = viewModel.username?.isEmpty == false
                ? (viewModel.username ?? "Simkl User")
                : "Simkl User"
            return L10n.format("tvos_settings_connected_as_user", fallback: "Connected as %@", name)
        }
    }

    private var statusSubtitle: String {
        switch viewModel.mode {
        case .disconnected:
            return L10n.string("tvos_settings_simkl_qr_hint", fallback: "Connect with a QR code and PIN at simkl.com/pin.")
        case .awaitingApproval:
            return L10n.string("tvos_settings_simkl_finish_approving", fallback: "Finish approving this Apple TV in Simkl, or resume the login sheet.")
        case .connected:
            return L10n.string("tvos_settings_simkl_connected_profile", fallback: "This profile is connected to Simkl.")
        }
    }
}

struct MdbListConnectionSettingsCard: View {
    @ObservedObject var viewModel: MdbListSettingsViewModel
    let accentColor: Color
    let onStartLogin: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            IntegrationStatusRow(logo: .mdblist, title: statusTitle, subtitle: statusSubtitle)

            switch viewModel.mode {
            case .disconnected, .awaitingApproval:
                SettingsActionRow(
                    title: viewModel.mode == .awaitingApproval
                        ? "Continue MDBList Login"
                        : "Connect MDBList Account",
                    subtitle: viewModel.hasAPIKey
                        ? "An API key is available for playback; account login adds account status and renewable access."
                        : "Scan the QR code and approve MDBList on your phone.",
                    value: viewModel.mode == .awaitingApproval ? "Resume" : "Connect",
                    accentColor: accentColor
                ) {
                    onStartLogin()
                }
            case .connected:
                SettingsActionRow(
                    title: "MDBList Account",
                    subtitle: "Manage playback, watched history, and the connected account.",
                    value: "Open",
                    accentColor: accentColor,
                    action: onOpenSettings
                )
            }

            if let message = viewModel.statusMessage, !message.isEmpty, viewModel.mode == .connected {
                Text(message)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
            }

            if let error = viewModel.errorMessage, !error.isEmpty, viewModel.mode != .awaitingApproval {
                Text(error)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
            }
        }
    }

    private var statusTitle: String {
        switch viewModel.mode {
        case .disconnected:
            return viewModel.hasAPIKey ? "API key ready" : "Not connected"
        case .awaitingApproval:
            return "Waiting for approval"
        case .connected:
            let name = viewModel.displayName?.isEmpty == false
                ? (viewModel.displayName ?? "MDBList User")
                : (viewModel.username ?? "MDBList User")
            return "Connected as \(name)"
        }
    }

    private var statusSubtitle: String {
        switch viewModel.mode {
        case .disconnected:
            return "MDBList can provide remote Continue Watching and watched-state sync."
        case .awaitingApproval:
            return "Finish approving this Apple TV in MDBList, or resume the login sheet."
        case .connected:
            return "This profile can use MDBList-backed playback and watched history."
        }
    }
}

struct MdbListConnectedSettingsSheet: View {
    @ObservedObject var viewModel: MdbListSettingsViewModel
    let accentColor: Color
    @Binding var watchProgressSource: TraktWatchProgressSource

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @State private var showingDisconnectConfirmation = false

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("MDBList")
                                .font(.system(size: 36, weight: .bold))
                                .foregroundColor(.white)

                            Text(connectedUsername.isEmpty == false
                                ? L10n.format("tvos_settings_simkl_manage_user_desc", fallback: "Connected as %@. Manage sync and account options.", connectedUsername)
                                : L10n.string("tvos_settings_simkl_manage_desc", fallback: "Manage MDBList sync and account options."))
                                .font(.system(size: 20, weight: .medium))
                                .foregroundColor(.white.opacity(0.62))
                        }

                        SettingsGroup(
                            title: L10n.string("account_title", fallback: "Account"),
                            subtitle: L10n.string("tvos_settings_mdblist_account_info_subtitle", fallback: "Account information returned by MDBList")
                        ) {
                            if let username = viewModel.username, !username.isEmpty {
                                SettingsInfoRow(title: L10n.string("account_username", fallback: "Username"), value: username)
                            }
                            if let displayName = viewModel.displayName, !displayName.isEmpty, displayName != viewModel.username {
                                SettingsInfoRow(title: "Display Name", value: displayName)
                            }
                            if let accountID = viewModel.accountID, !accountID.isEmpty {
                                SettingsInfoRow(title: L10n.string("account_id", fallback: "Account ID"), value: accountID)
                            }
                            SettingsInfoRow(
                                title: "Auth Protocol",
                                value: viewModel.hasAPIKey && viewModel.mode != .connected ? "API Key" : "OAuth 2.0 (Device Flow)"
                            )
                        }

                        SettingsGroup(
                            title: L10n.string("tvos_settings_watch_stats", fallback: "Watch Stats"),
                            subtitle: L10n.string("tvos_settings_mdblist_watch_stats_subtitle", fallback: "Watched activity returned from your MDBList account")
                        ) {
                            MdbListConnectedStatsStrip(
                                stats: viewModel.connectedStats,
                                isLoading: viewModel.isStatsLoading
                            )

                            SettingsActionRow(
                                title: L10n.string("tvos_settings_sync_now", fallback: "Sync Now"),
                                subtitle: L10n.string("tvos_settings_mdblist_sync_watch_stats_subtitle", fallback: "Refresh MDBList watch progress, account information, and watch stats"),
                                value: (viewModel.isLoading || viewModel.isStatsLoading)
                                    ? L10n.string("tvos_settings_syncing", fallback: "Syncing")
                                    : L10n.string("tvos_settings_refresh", fallback: "Refresh"),
                                accentColor: accentColor
                            ) {
                                viewModel.refreshNow()
                            }
                            .disabled(viewModel.isLoading || viewModel.isStatsLoading)
                        }

                        SettingsGroup(
                            title: L10n.string("tvos_settings_mdblist_features", fallback: "MDBList Features"),
                            subtitle: L10n.string("tvos_settings_mdblist_features_subtitle", fallback: "Choose where playback, watched updates, and the Library are stored")
                        ) {
                            if watchProgressSource != .mdblist {
                                SettingsToggleRow(
                                    title: L10n.string("tvos_settings_mdblist_scrobble", fallback: "Scrobble Playback"),
                                    subtitle: L10n.string(
                                        "tvos_settings_mdblist_scrobble_sheet_subtitle",
                                        fallback: "Send playback progress and watched updates to your MDBList account"
                                    ),
                                    isOn: Binding(
                                        get: { RemoteTrackingState.isScrobbleEnabled(for: .mdblist) },
                                        set: { RemoteTrackingState.setScrobbleEnabled($0, for: .mdblist) }
                                    ),
                                    accentColor: accentColor
                                )
                            }

                            SettingsChoiceRow(
                                title: L10n.string("trakt_library_source_dialog_title", fallback: "Library Source"),
                                subtitle: L10n.string("tvos_settings_mdblist_library_source_subtitle", fallback: "Use MDBList collection and watchlist as your Nuvio library"),
                                selection: librarySourceSelection,
                                options: RemoteTrackingState.availableLibrarySources().map(\.label),
                                accentColor: accentColor
                            )

                            SettingsChoiceRow(
                                title: L10n.string("trakt_watch_progress_dialog_title", fallback: "Watch Progress"),
                                subtitle: L10n.string("tvos_settings_mdblist_watch_progress_subtitle", fallback: "Use MDBList for remote playback progress and watched updates"),
                                selection: watchProgressSelection,
                                options: RemoteTrackingState.availableProgressSources().map(\.label),
                                accentColor: accentColor
                            )
                        }

                        SettingsGroup(
                            title: L10n.string("account_login", fallback: "Account Login"),
                            subtitle: L10n.string("tvos_settings_mdblist_account_login_subtitle", fallback: "Manage the MDBList connection for this FlowNet profile")
                        ) {
                            SettingsActionRow(
                                title: L10n.string("debrid_disconnect", fallback: "Disconnect"),
                                subtitle: L10n.string("tvos_settings_mdblist_disconnect_subtitle", fallback: "Remove this profile's MDBList tokens from this Apple TV"),
                                value: L10n.string("debrid_disconnect", fallback: "Disconnect"),
                                accentColor: accentColor
                            ) {
                                showingDisconnectConfirmation = true
                            }
                            .disabled(viewModel.isLoading || viewModel.isStatsLoading)
                        }

                        if let message = viewModel.statusMessage, !message.isEmpty {
                            Text(message)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.white.opacity(0.62))
                        }
                        if let error = viewModel.errorMessage, !error.isEmpty {
                            Text(error)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.red.opacity(0.9))
                        }
                    }
                    .frame(width: 1_000, alignment: .leading)
                    .padding(.horizontal, 52)
                    .padding(.vertical, 38)
                }
                .focusSection()
            }
        }
        .onExitCommand { dismiss() }
        .task {
            viewModel.reload()
            viewModel.loadConnectedData()
        }
        .onChange(of: viewModel.mode) { _, mode in
            if mode != .connected { dismiss() }
        }
        .confirmationDialog(
            "Disconnect MDBList?",
            isPresented: $showingDisconnectConfirmation,
            titleVisibility: .visible
        ) {
            Button(L10n.string("debrid_disconnect", fallback: "Disconnect"), role: .destructive) {
                viewModel.disconnect()
            }
            Button(L10n.string("action_cancel", fallback: "Cancel"), role: .cancel) {}
        }
    }

    private var connectedUsername: String {
        let username = (viewModel.displayName ?? viewModel.username ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return username.isEmpty ? "MDBList User" : username
    }

    private var watchProgressSelection: Binding<String> {
        Binding(
            get: { TraktSettingsStore.watchProgressSource.label },
            set: { label in
                TraktSettingsStore.markWatchProgressSourceChosenByUser()
                TraktSettingsStore.watchProgressSource =
                    TraktWatchProgressSource.allCases.first { $0.label == label } ?? .mdblist
            }
        )
    }

    private var librarySourceSelection: Binding<String> {
        Binding(
            get: { TraktSettingsStore.librarySourceMode.label },
            set: { label in
                TraktSettingsStore.librarySourceMode =
                    TraktLibrarySourceMode.allCases.first { $0.label == label } ?? .local
            }
        )
    }

}

struct MdbListDeviceLoginSheet: View {
    @ObservedObject var viewModel: MdbListSettingsViewModel
    let accentColor: Color

    @Environment(\.dismiss) private var dismiss

    private var activationURL: String {
        viewModel.verificationURL ?? MdbListConfig.deviceLoginURL
    }

    var body: some View {
        VStack(spacing: 28) {
            Text(viewModel.mode == .connected ? "MDBList Connected" : "Connect MDBList")
                .font(.system(size: 42, weight: .regular))
                .foregroundColor(.white)

            if viewModel.mode == .connected {
                Text((viewModel.displayName ?? viewModel.username).map { "Signed in as \($0)" } ?? "This Apple TV is linked to MDBList.")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(.white.opacity(0.66))
                    .multilineTextAlignment(.center)
                dialogButton(title: L10n.string("tvos_common_done", fallback: "Done"), isPrimary: true) { dismiss() }
            } else if let code = viewModel.deviceUserCode, !code.isEmpty {
                Text(L10n.string("settings_mdblist_qr_hint", fallback: "Scan the QR on your phone, or open the MDBList sign-in page and enter the code."))
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(.white.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if let image = QRCode.image(from: activationURL, scale: 10) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 300, height: 300)
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }

                VStack(spacing: 12) {
                    Text(code)
                        .font(.system(size: 54, weight: .bold, design: .rounded))
                        .tracking(4)
                        .foregroundColor(.white)
                        .accessibilityLabel("MDBList activation code \(code)")
                    Text(activationURL)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.54))
                        .lineLimit(1)
                }

                HStack(spacing: 10) {
                    if viewModel.isPolling { ProgressView().tint(.white) }
                    Text(viewModel.statusMessage ?? "Waiting for approval…")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.64))
                }

                if let error = viewModel.errorMessage, !error.isEmpty {
                    Text(error)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 18) {
                    dialogButton(title: "Cancel", isPrimary: false) {
                        viewModel.cancelLogin()
                        dismiss()
                    }
                    dialogButton(title: "Retry", isPrimary: true) {
                        viewModel.cancelLogin()
                        viewModel.connect()
                    }
                }
            } else if viewModel.errorMessage == nil {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                    .frame(height: 320)
                Text(viewModel.statusMessage ?? "Starting MDBList login…")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.white.opacity(0.64))
                dialogButton(title: "Cancel", isPrimary: false) {
                    viewModel.cancelLogin()
                    dismiss()
                }
            } else {
                Text(viewModel.errorMessage ?? "Unable to start MDBList login.")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
                    .multilineTextAlignment(.center)
                HStack(spacing: 18) {
                    dialogButton(title: "Close", isPrimary: false) { dismiss() }
                    dialogButton(title: "Retry", isPrimary: true) { viewModel.connect() }
                }
            }
        }
        .frame(width: 960)
        .padding(.horizontal, 88)
        .padding(.vertical, 64)
        .onAppear {
            viewModel.reload()
            if viewModel.mode == .disconnected && viewModel.deviceUserCode == nil {
                viewModel.connect()
            }
        }
        .onChange(of: viewModel.mode) { _, mode in
            if mode == .connected {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    dismiss()
                }
            }
        }
    }

    @ViewBuilder
    private func dialogButton(title: String, isPrimary: Bool, action: @escaping () -> Void) -> some View {
        ProviderLoginGlassButton(title: title, isPrimary: isPrimary, action: action)
    }
}

struct SimklConnectedSettingsSheet: View {
    @ObservedObject var viewModel: SimklSettingsViewModel
    let accentColor: Color
    @Binding var watchProgressSource: TraktWatchProgressSource
    var onReconnect: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.simklPlanToWatchHomeCatalogs) private var simklPlanToWatchHomeCatalogs = false
    @State private var showingDisconnectConfirmation = false
    @State private var showingHistoryTransferSources = false
    @State private var showingLibraryTransferSources = false
    @State private var showingProgressTransferSources = false

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Simkl")
                                .font(.system(size: 36, weight: .bold))
                                .foregroundColor(.white)

                            Text(viewModel.username?.isEmpty == false
                                ? L10n.format("tvos_settings_simkl_manage_user_desc", fallback: "Connected as %@. Manage sync, transfers, and account options.", viewModel.username ?? "Simkl User")
                                : L10n.string("tvos_settings_simkl_manage_desc", fallback: "Manage Simkl sync, transfers, and account options."))
                                .font(.system(size: 20, weight: .medium))
                                .foregroundColor(.white.opacity(0.62))
                        }

                        SettingsGroup(
                            title: L10n.string("account_title", fallback: "Account"),
                            subtitle: L10n.string("tvos_settings_simkl_account_info_subtitle", fallback: "Account information returned by Simkl")
                        ) {
                            if let username = viewModel.username, !username.isEmpty {
                                SettingsInfoRow(title: L10n.string("account_username", fallback: "Username"), value: username)
                            }
                            if let plan = viewModel.accountPlan, !plan.isEmpty {
                                SettingsInfoRow(title: L10n.string("account_plan", fallback: "Plan"), value: plan.uppercased())
                            }
                            if let accountID = viewModel.accountID, !accountID.isEmpty {
                                SettingsInfoRow(title: L10n.string("account_id", fallback: "Account ID"), value: accountID)
                            }
                            SettingsInfoRow(
                                title: "Auth Protocol",
                                value: viewModel.isLegacyV1 ? "OAuth 1.0 (Legacy)" : "OAuth 2.0 (RFC 8628)"
                            )
                            if viewModel.isLegacyV1 {
                                SettingsInfoRow(
                                    title: "V1 Client ID",
                                    value: "Simkl requires a new V2 Client ID (simkl.com/settings/developer) to upgrade."
                                )
                            }
                        }

                        SettingsGroup(
                            title: L10n.string("tvos_settings_watch_stats", fallback: "Watch Stats"),
                            subtitle: L10n.string("tvos_settings_simkl_watch_stats_subtitle", fallback: "Watched activity returned from your Simkl account")
                        ) {
                            SimklConnectedStatsStrip(
                                stats: viewModel.connectedStats,
                                isLoading: viewModel.isStatsLoading
                            )

                            SettingsActionRow(
                                title: L10n.string("tvos_settings_sync_now", fallback: "Sync Now"),
                                subtitle: L10n.string("tvos_settings_simkl_sync_watch_stats_subtitle", fallback: "Refresh Simkl watch progress, account information, and watch stats"),
                                value: viewModel.isLoading
                                    ? L10n.string("tvos_settings_syncing", fallback: "Syncing")
                                    : L10n.string("tvos_settings_refresh", fallback: "Refresh"),
                                accentColor: accentColor
                            ) {
                                viewModel.refreshNow()
                            }
                            .disabled(
                                viewModel.isLoading
                                    || viewModel.isTransferringHistory
                                    || viewModel.isTransferringLibrary
                                    || viewModel.isTransferringProgress
                            )
                        }

                        SettingsGroup(
                            title: L10n.string("tvos_settings_simkl_features", fallback: "Simkl Features"),
                            subtitle: L10n.string("tvos_settings_simkl_features_subtitle", fallback: "Choose how Simkl is used throughout FlowNet")
                        ) {
                            if watchProgressSource != .simkl {
                                SettingsToggleRow(
                                    title: L10n.string("tvos_settings_simkl_scrobble", fallback: "Scrobble Playback"),
                                    subtitle: L10n.string(
                                        "tvos_settings_simkl_scrobble_sheet_subtitle",
                                        fallback: "Send playback progress and watched updates to your Simkl account"
                                    ),
                                    isOn: Binding(
                                        get: { RemoteTrackingState.isScrobbleEnabled(for: .simkl) },
                                        set: { RemoteTrackingState.setScrobbleEnabled($0, for: .simkl) }
                                    ),
                                    accentColor: accentColor
                                )
                            }

                            SettingsChoiceRow(
                                title: L10n.string("trakt_library_source_dialog_title", fallback: "Library Source"),
                                subtitle: L10n.string("tvos_settings_simkl_library_source_subtitle", fallback: "Use Simkl Plan to Watch as your Nuvio library"),
                                selection: librarySourceSelection,
                                options: RemoteTrackingState.availableLibrarySources().map(\.label),
                                accentColor: accentColor
                            )
                            .disabled(
                                viewModel.isTransferringHistory
                                    || viewModel.isTransferringLibrary
                                    || viewModel.isTransferringProgress
                            )

                            SettingsChoiceRow(
                                title: L10n.string("trakt_watch_progress_dialog_title", fallback: "Watch Progress"),
                                subtitle: L10n.string("tvos_settings_simkl_watch_progress_subtitle", fallback: "Use Simkl for Resume, Continue Watching, and watched updates"),
                                selection: watchProgressSelection,
                                options: RemoteTrackingState.availableProgressSources().map(\.label),
                                accentColor: accentColor
                            )
                            .disabled(
                                viewModel.isTransferringHistory
                                    || viewModel.isTransferringLibrary
                                    || viewModel.isTransferringProgress
                            )

                            if !RemoteTrackingState.availableMoreLikeThisSources().isEmpty {
                                SettingsChoiceRow(
                                    title: L10n.string("settings_tmdb_module_more_like_this", fallback: "More Like This"),
                                    subtitle: L10n.string("tvos_settings_simkl_more_like_this_subtitle", fallback: "Choose where recommendations come from on detail pages"),
                                    selection: moreLikeThisSelection,
                                    options: RemoteTrackingState.availableMoreLikeThisSources().map(\.label),
                                    accentColor: accentColor
                                )
                            }

                            SettingsToggleRow(
                                title: L10n.string("tvos_settings_simkl_plan_to_watch_home", fallback: "Plan to Watch on Home"),
                                subtitle: L10n.string(
                                    "tvos_settings_simkl_plan_to_watch_home_subtitle",
                                    fallback: "Add Plan to Watch Movies and Series as separate catalogs on Home"
                                ),
                                isOn: $simklPlanToWatchHomeCatalogs,
                                accentColor: accentColor
                            )
                        }

                        SettingsGroup(
                            title: L10n.string("tvos_settings_simkl_transfer_watch_history", fallback: "Transfer Watch History"),
                            subtitle: L10n.string("tvos_settings_simkl_transfer_watch_history_subtitle", fallback: "Copy watched movies and episodes into Simkl without deleting existing Simkl history")
                        ) {
                            SettingsActionRow(
                                title: L10n.string("tvos_settings_simkl_transfer_to_simkl", fallback: "Transfer to Simkl"),
                                subtitle: L10n.string("tvos_settings_simkl_transfer_source_subtitle", fallback: "Choose Nuvio Sync or a connected Trakt account as the source"),
                                value: viewModel.isTransferringHistory
                                    ? "\(viewModel.historyTransferProgress ?? 1)%"
                                    : L10n.string("tvos_settings_choose_source", fallback: "Choose Source"),
                                accentColor: accentColor
                            ) {
                                showingHistoryTransferSources = true
                            }
                            .disabled(
                                viewModel.isLoading
                                    || viewModel.isTransferringHistory
                                    || viewModel.isTransferringLibrary
                                    || viewModel.isTransferringProgress
                            )

                            if let progress = viewModel.historyTransferProgress {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        Text("\(viewModel.historyTransferSourceLabel ?? "History") → Simkl")
                                            .font(.system(size: 19, weight: .semibold))
                                            .foregroundColor(.white.opacity(0.76))
                                        Spacer()
                                        Text("\(progress)%")
                                            .font(.system(size: 20, weight: .bold, design: .rounded))
                                            .foregroundColor(progress == 100 ? .green : accentColor)
                                    }

                                    ProgressView(value: Double(progress), total: 100)
                                        .tint(progress == 100 ? .green : accentColor)
                                }
                                .padding(.horizontal, 22)
                                .padding(.vertical, 18)
                                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                            }
                        }

                        SettingsGroup(
                            title: L10n.string("tvos_settings_simkl_transfer_library", fallback: "Transfer Library"),
                            subtitle: L10n.string("tvos_settings_simkl_transfer_library_subtitle", fallback: "Copy library items into Simkl Plan to Watch without removing existing Simkl items")
                        ) {
                            SettingsActionRow(
                                title: L10n.string("tvos_settings_simkl_transfer_to_plan_to_watch", fallback: "Transfer to Simkl Plan to Watch"),
                                subtitle: L10n.string("tvos_settings_simkl_transfer_library_source_subtitle", fallback: "Choose Nuvio Library or a connected Trakt account as the source"),
                                value: viewModel.isTransferringLibrary
                                    ? "\(viewModel.libraryTransferProgress ?? 1)%"
                                    : L10n.string("tvos_settings_choose_source", fallback: "Choose Source"),
                                accentColor: accentColor
                            ) {
                                showingLibraryTransferSources = true
                            }
                            .disabled(
                                viewModel.isLoading
                                    || viewModel.isTransferringHistory
                                    || viewModel.isTransferringLibrary
                                    || viewModel.isTransferringProgress
                            )

                            if let progress = viewModel.libraryTransferProgress {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        Text("\(viewModel.libraryTransferSourceLabel ?? "Library") → Simkl Plan to Watch")
                                            .font(.system(size: 19, weight: .semibold))
                                            .foregroundColor(.white.opacity(0.76))
                                        Spacer()
                                        Text("\(progress)%")
                                            .font(.system(size: 20, weight: .bold, design: .rounded))
                                            .foregroundColor(progress == 100 ? .green : accentColor)
                                    }

                                    ProgressView(value: Double(progress), total: 100)
                                        .tint(progress == 100 ? .green : accentColor)
                                }
                                .padding(.horizontal, 22)
                                .padding(.vertical, 18)
                                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                            }
                        }

                        SettingsGroup(
                            title: L10n.string("tvos_settings_simkl_transfer_continue_watching", fallback: "Transfer Continue Watching"),
                            subtitle: L10n.string("tvos_settings_simkl_transfer_continue_watching_subtitle", fallback: "Copy unfinished playback positions into Simkl for cross-device resume")
                        ) {
                            SettingsActionRow(
                                title: L10n.string("tvos_settings_simkl_transfer_progress_to_simkl", fallback: "Transfer Progress to Simkl"),
                                subtitle: L10n.string("tvos_settings_simkl_transfer_source_subtitle", fallback: "Choose Nuvio Sync or a connected Trakt account as the source"),
                                value: viewModel.isTransferringProgress
                                    ? "\(viewModel.progressTransferProgress ?? 1)%"
                                    : L10n.string("tvos_settings_choose_source", fallback: "Choose Source"),
                                accentColor: accentColor
                            ) {
                                showingProgressTransferSources = true
                            }
                            .disabled(
                                viewModel.isLoading
                                    || viewModel.isTransferringHistory
                                    || viewModel.isTransferringLibrary
                                    || viewModel.isTransferringProgress
                            )

                            if let progress = viewModel.progressTransferProgress {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        Text("\(viewModel.progressTransferSourceLabel ?? "Progress") → Simkl")
                                            .font(.system(size: 19, weight: .semibold))
                                            .foregroundColor(.white.opacity(0.76))
                                        Spacer()
                                        Text("\(progress)%")
                                            .font(.system(size: 20, weight: .bold, design: .rounded))
                                            .foregroundColor(progress == 100 ? .green : accentColor)
                                    }

                                    ProgressView(value: Double(progress), total: 100)
                                        .tint(progress == 100 ? .green : accentColor)
                                }
                                .padding(.horizontal, 22)
                                .padding(.vertical, 18)
                                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                            }
                        }

                        SettingsGroup(
                            title: L10n.string("account_login", fallback: "Account Login"),
                            subtitle: L10n.string("tvos_settings_simkl_account_login_subtitle", fallback: "Manage the Simkl connection for this FlowNet profile")
                        ) {
                            if viewModel.isLegacyV1, let onReconnect {
                                SettingsActionRow(
                                    title: "Upgrade to OAuth 2.0",
                                    subtitle: "Reconnect your Simkl account using the new QR device flow",
                                    value: "Reconnect",
                                    accentColor: accentColor
                                ) {
                                    viewModel.disconnect()
                                    onReconnect()
                                }
                                .disabled(
                                    viewModel.isLoading
                                        || viewModel.isTransferringHistory
                                        || viewModel.isTransferringLibrary
                                        || viewModel.isTransferringProgress
                                )
                            }

                            SettingsActionRow(
                                title: L10n.string("debrid_disconnect", fallback: "Disconnect"),
                                subtitle: L10n.string("tvos_settings_simkl_disconnect_subtitle", fallback: "Remove this profile's Simkl token from this Apple TV"),
                                value: L10n.string("debrid_disconnect", fallback: "Disconnect"),
                                accentColor: accentColor
                            ) {
                                showingDisconnectConfirmation = true
                            }
                            .disabled(
                                viewModel.isLoading
                                    || viewModel.isTransferringHistory
                                    || viewModel.isTransferringLibrary
                                    || viewModel.isTransferringProgress
                            )
                        }

                        if let message = viewModel.statusMessage, !message.isEmpty {
                            Text(message)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.white.opacity(0.62))
                        }
                        if let error = viewModel.errorMessage, !error.isEmpty {
                            Text(error)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.red.opacity(0.9))
                        }
                        if let report = viewModel.loadingDebugInfo, !report.isEmpty {
                            SimklLoadingDebugReport(report: report)
                        }
                    }
                    .frame(width: 1_000, alignment: .leading)
                    .padding(.horizontal, 52)
                    .padding(.vertical, 38)
                }
                .focusSection()
            }
        }
        .onExitCommand { dismiss() }
        .task {
            viewModel.reload()
            viewModel.loadConnectedData()
        }
        .onChange(of: simklPlanToWatchHomeCatalogs) { _, _ in
            NotificationCenter.default.post(name: TVHomeCatalogOrder.changedNotification, object: nil)
            NotificationCenter.default.post(name: TVHomeCatalogOrder.snapshotChangedNotification, object: nil)
        }
        .onChange(of: viewModel.mode) { _, mode in
            if mode != .connected { dismiss() }
        }
        .confirmationDialog(
            "Disconnect Simkl?",
            isPresented: $showingDisconnectConfirmation,
            titleVisibility: .visible
        ) {
            Button(L10n.string("debrid_disconnect", fallback: "Disconnect"), role: .destructive) {
                viewModel.disconnect()
            }
            Button(L10n.string("action_cancel", fallback: "Cancel"), role: .cancel) {}
        }
        .confirmationDialog(
            L10n.string("simkl_transfer_history_title", fallback: "Transfer Watch History to Simkl"),
            isPresented: $showingHistoryTransferSources,
            titleVisibility: .visible
        ) {
            Button(FlowNetAccountMode.isLocal
                   ? L10n.string("flownet_simkl_transfer_from_local", fallback: "From Local")
                   : L10n.string("simkl_transfer_from_nuvio_sync", fallback: "From Nuvio Sync")) {
                viewModel.transferWatchHistory(from: .nuvioSync)
            }
            if viewModel.isTraktTransferAvailable {
                Button(L10n.string("simkl_transfer_from_trakt", fallback: "From Trakt")) {
                    viewModel.transferWatchHistory(from: .trakt)
                }
            }
            Button(L10n.string("action_cancel", fallback: "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.string("simkl_transfer_history_msg", fallback: "This only adds watched history to Simkl. Existing Simkl history is not removed."))
        }
        .confirmationDialog(
            L10n.string("simkl_transfer_library_title", fallback: "Transfer Library to Simkl"),
            isPresented: $showingLibraryTransferSources,
            titleVisibility: .visible
        ) {
            Button(FlowNetAccountMode.isLocal
                   ? L10n.string("flownet_simkl_transfer_from_local", fallback: "From Local")
                   : L10n.string("simkl_transfer_from_nuvio_library", fallback: "From Nuvio Library")) {
                viewModel.transferLibrary(from: .nuvioLibrary)
            }
            if viewModel.isTraktTransferAvailable {
                Button(L10n.string("simkl_transfer_from_trakt", fallback: "From Trakt")) {
                    viewModel.transferLibrary(from: .trakt)
                }
            }
            Button(L10n.string("action_cancel", fallback: "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.string("simkl_transfer_library_msg", fallback: "This adds library items to Simkl Plan to Watch. Existing Simkl lists and history are not removed."))
        }
        .confirmationDialog(
            L10n.string("simkl_transfer_cw_title", fallback: "Transfer Continue Watching to Simkl"),
            isPresented: $showingProgressTransferSources,
            titleVisibility: .visible
        ) {
            Button(FlowNetAccountMode.isLocal
                   ? L10n.string("flownet_simkl_transfer_from_local", fallback: "From Local")
                   : L10n.string("simkl_transfer_from_nuvio_sync", fallback: "From Nuvio Sync")) {
                viewModel.transferProgress(from: .nuvioSync)
            }
            if viewModel.isTraktTransferAvailable {
                Button(L10n.string("simkl_transfer_from_trakt", fallback: "From Trakt")) {
                    viewModel.transferProgress(from: .trakt)
                }
            }
            Button(L10n.string("action_cancel", fallback: "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.string("simkl_transfer_cw_msg", fallback: "This saves unfinished playback positions in Simkl. Completed history and existing Simkl lists are unchanged."))
        }
    }

    private var librarySourceSelection: Binding<String> {
        Binding(
            get: { TraktSettingsStore.librarySourceMode.label },
            set: { label in
                TraktSettingsStore.librarySourceMode =
                    TraktLibrarySourceMode.allCases.first { $0.label == label } ?? .local
            }
        )
    }

    private var watchProgressSelection: Binding<String> {
        Binding(
            get: { TraktSettingsStore.watchProgressSource.label },
            set: { label in
                TraktSettingsStore.markWatchProgressSourceChosenByUser()
                TraktSettingsStore.watchProgressSource =
                    TraktWatchProgressSource.allCases.first { $0.label == label } ?? .nuvioSync
            }
        )
    }

    private var moreLikeThisSelection: Binding<String> {
        Binding(
            get: { TraktSettingsStore.moreLikeThisSource.label },
            set: { label in
                TraktSettingsStore.moreLikeThisSource =
                    TraktMoreLikeThisSource.allCases.first { $0.label == label } ?? .tmdb
            }
        )
    }
}

private struct SimklConnectedStatsStrip: View {
    let stats: SimklCachedStats?
    let isLoading: Bool

    var body: some View {
        HStack(spacing: 0) {
            stat(value: stats?.moviesWatched, label: L10n.string("nav_movies", fallback: "Movies"))
            divider
            stat(value: stats?.showsWatched, label: L10n.string("trakt_stat_shows", fallback: "Shows"))
            divider
            stat(value: stats?.episodesWatched, label: L10n.string("tmdb_episodes_title", fallback: "Episodes"))
            divider
            stat(
                text: stats?.totalWatchedHours.map { "\($0)h" },
                label: L10n.string("tvos_settings_hours", fallback: "Watched Hours")
            )
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) { Divider().overlay(Color.white.opacity(0.16)) }
        .overlay(alignment: .bottom) { Divider().overlay(Color.white.opacity(0.16)) }
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.16))
            .frame(width: 1, height: 72)
    }

    private func stat(value: Int?, label: String) -> some View {
        stat(text: value.map(String.init), label: label)
    }

    private func stat(text: String?, label: String) -> some View {
        VStack(spacing: 7) {
            Text(text ?? (isLoading ? "..." : "-"))
                .font(.system(size: 27, weight: .semibold))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(.white.opacity(0.62))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

struct SimklPINLoginSheet: View {
    @ObservedObject var viewModel: SimklSettingsViewModel
    let accentColor: Color
    @Environment(\.dismiss) private var dismiss

    private var verificationURI: String {
        let value = viewModel.verificationURI?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? SimklConfig.pinVerificationURL : value
    }

    private var qrURI: String {
        if let complete = viewModel.verificationURIComplete?.trimmingCharacters(in: .whitespacesAndNewlines),
           !complete.isEmpty {
            return complete
        }
        return verificationURI
    }

    var body: some View {
        VStack(spacing: 28) {
            Text(viewModel.mode == .connected ? "Simkl Connected" : "Connect Simkl")
                .font(.system(size: 42, weight: .regular))
                .foregroundColor(.white)

            if viewModel.mode == .connected {
                Text(viewModel.username.map { "Signed in as \($0)" }
                    ?? "This Apple TV is linked to Simkl.")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(.white.opacity(0.66))
                    .multilineTextAlignment(.center)
                dialogButton(
                    title: L10n.string("tvos_settings_done", fallback: "Done"),
                    isPrimary: true
                ) {
                    dismiss()
                }
            } else if viewModel.deviceUserCode == nil && viewModel.errorMessage == nil {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                    .frame(height: 320)
                Text(viewModel.statusMessage ?? "Starting Simkl login…")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.white.opacity(0.64))
                debugReport
                dialogButton(
                    title: L10n.string("action_cancel", fallback: "Cancel"),
                    isPrimary: false
                ) {
                    viewModel.cancelPINFlow()
                    dismiss()
                }
            } else if let code = viewModel.deviceUserCode, !code.isEmpty {
                Text(viewModel.verificationURIComplete != nil
                    ? "Scan the QR code on your phone to authorize instantly, or visit the link below and enter the PIN."
                    : "Scan the QR on your phone, then enter the PIN shown below.")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(.white.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if let image = QRCode.image(from: qrURI, scale: 10) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 300, height: 300)
                        .padding(16)
                        .background(
                            Color.white,
                            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
                        )
                }

                VStack(spacing: 12) {
                    Text(code)
                        .font(.system(size: 54, weight: .bold, design: .rounded))
                        .tracking(4)
                        .foregroundColor(.white)
                        .accessibilityLabel("Simkl PIN \(code)")

                    Text(verificationURI)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.54))
                        .lineLimit(1)
                }

                HStack(spacing: 10) {
                    if viewModel.isPolling { ProgressView().tint(.white) }
                    Text(viewModel.statusMessage ?? "Waiting for approval…")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.64))
                }

                if let error = viewModel.errorMessage, !error.isEmpty {
                    Text(error)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 18) {
                    dialogButton(
                        title: L10n.string("action_cancel", fallback: "Cancel"),
                        isPrimary: false
                    ) {
                        viewModel.cancelPINFlow()
                        dismiss()
                    }
                    dialogButton(
                        title: L10n.string("action_retry", fallback: "Retry"),
                        isPrimary: true
                    ) {
                        viewModel.cancelPINFlow()
                        viewModel.connect()
                    }
                }
            } else {
                Text(viewModel.errorMessage ?? "Unable to start Simkl login.")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
                    .multilineTextAlignment(.center)
                debugReport
                HStack(spacing: 18) {
                    dialogButton(
                        title: L10n.string("action_close", fallback: "Close"),
                        isPrimary: false
                    ) {
                        dismiss()
                    }
                    dialogButton(
                        title: L10n.string("action_retry", fallback: "Retry"),
                        isPrimary: true
                    ) {
                        viewModel.connect()
                    }
                }
            }
        }
        .frame(width: 960)
        .padding(.horizontal, 88)
        .padding(.vertical, 64)
        .onAppear {
            if viewModel.mode != .connected && viewModel.deviceUserCode == nil {
                viewModel.connect()
            } else if viewModel.mode == .awaitingApproval {
                viewModel.retryPolling()
            }
        }
        .onChange(of: viewModel.mode) { _, mode in
            if mode == .connected {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    dismiss()
                }
            }
        }
    }

    @ViewBuilder
    private var debugReport: some View {
        if let report = viewModel.loadingDebugInfo, !report.isEmpty {
            SimklLoadingDebugReport(report: report)
        }
    }

    @ViewBuilder
    private func dialogButton(
        title: String,
        isPrimary: Bool,
        action: @escaping () -> Void
    ) -> some View {
        ProviderLoginGlassButton(title: title, isPrimary: isPrimary, action: action)
    }
}

private struct SimklLoadingDebugReport: View {
    let report: String

    var body: some View {
        VStack(spacing: 12) {
            Text("SIMKL DEBUG REPORT")
                .font(.system(size: 18, weight: .bold, design: .monospaced))
                .foregroundColor(.yellow)

            ScrollView {
                Text(report)
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundColor(.white.opacity(0.82))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 190)
            .padding(14)
            .background(Color.black.opacity(0.36), in: RoundedRectangle(cornerRadius: 12))

            Text(L10n.string("diagnostic_report_hint", fallback: "Read or screenshot this report and send it to the developer."))
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white.opacity(0.58))
        }
        .frame(maxWidth: 820)
    }
}

// MARK: - WeTrakr Views

struct WeTrakrConnectionSettingsCard: View {
    @ObservedObject var viewModel: WeTrakrSettingsViewModel
    let accentColor: Color
    let credentialsReady: Bool
    let onStartLogin: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            IntegrationStatusRow(logo: .wetrakr, title: statusTitle, subtitle: statusSubtitle)

            switch viewModel.mode {
            case .disconnected, .awaitingApproval:
                SettingsActionRow(
                    title: viewModel.mode == .awaitingApproval
                        ? "Continue WeTrakr Login"
                        : "Connect with WeTrakr",
                    subtitle: credentialsReady
                        ? "Scan the QR or enter the PIN at wetrakr.com/activate"
                        : "Enter your WeTrakr Client ID first",
                    value: viewModel.mode == .awaitingApproval
                        ? "Resume"
                        : "Connect",
                    accentColor: accentColor
                ) {
                    onStartLogin()
                }
                .opacity(credentialsReady ? 1 : 0.5)
                .disabled(!credentialsReady)
            case .connected:
                SettingsActionRow(
                    title: "WeTrakr Account",
                    subtitle: "View the connected account or disconnect this profile",
                    value: "Open",
                    accentColor: accentColor,
                    action: onOpenSettings
                )
            }

            if let message = viewModel.statusMessage, !message.isEmpty, viewModel.mode == .connected {
                Text(message)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
            }
            if let error = viewModel.errorMessage, !error.isEmpty, viewModel.mode != .awaitingApproval {
                Text(error)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
            }
        }
    }

    private var statusTitle: String {
        switch viewModel.mode {
        case .connected:
            let name = (viewModel.displayName ?? viewModel.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? "Connected" : "Connected as \(name)"
        case .awaitingApproval:
            return "Approval Pending"
        case .disconnected:
            return "Not Connected"
        }
    }

    private var statusSubtitle: String {
        switch viewModel.mode {
        case .connected:
            return "Tracks watch progress, scrobbling, and history seamlessly across devices."
        case .awaitingApproval:
            return "Authorization code active. Scan the QR or visit wetrakr.com/activate to finish."
        case .disconnected:
            return credentialsReady
                ? "Start the device pairing flow to sign in with your WeTrakr account."
                : "Enter your WeTrakr Client ID above to enable connection."
        }
    }
}

struct WeTrakrDeviceLoginSheet: View {
    @ObservedObject var viewModel: WeTrakrSettingsViewModel
    let accentColor: Color

    @Environment(\.dismiss) private var dismiss

    private var activationURL: String {
        viewModel.verificationURI ?? WeTrakrConfig.activationURL
    }

    var body: some View {
        VStack(spacing: 28) {
            Text(viewModel.mode == .connected ? "WeTrakr Connected" : "Connect WeTrakr")
                .font(.system(size: 42, weight: .regular))
                .foregroundColor(.white)

            if viewModel.mode == .connected {
                Text((viewModel.displayName ?? viewModel.username).map { "Signed in as \($0)" } ?? "This Apple TV is linked to WeTrakr.")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(.white.opacity(0.66))
                    .multilineTextAlignment(.center)
                dialogButton(title: L10n.string("tvos_common_done", fallback: "Done"), isPrimary: true) { dismiss() }
            } else if let code = viewModel.deviceUserCode, !code.isEmpty {
                Text(L10n.string("settings_qr_activation_hint", fallback: "Scan the QR code on your phone, or open the link below and enter the activation code."))
                    .font(.system(size: 23, weight: .medium))
                    .foregroundColor(.white.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if let image = QRCode.image(from: activationURL, scale: 10) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 300, height: 300)
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }

                VStack(spacing: 12) {
                    Text(code)
                        .font(.system(size: 54, weight: .bold, design: .rounded))
                        .tracking(4)
                        .foregroundColor(.white)
                        .accessibilityLabel("WeTrakr activation code \(code)")
                    Text(activationURL)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.54))
                        .lineLimit(1)
                }

                HStack(spacing: 10) {
                    if viewModel.isPolling { ProgressView().tint(.white) }
                    Text(viewModel.statusMessage ?? "Waiting for approval…")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.64))
                }

                if let error = viewModel.errorMessage, !error.isEmpty {
                    Text(error)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 18) {
                    dialogButton(title: "Cancel", isPrimary: false) {
                        viewModel.cancelLogin()
                        dismiss()
                    }
                    dialogButton(title: "Retry", isPrimary: true) {
                        viewModel.cancelLogin()
                        viewModel.startLogin()
                    }
                }
            } else if viewModel.errorMessage == nil {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                    .frame(height: 320)
                Text(viewModel.statusMessage ?? "Starting WeTrakr login…")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.white.opacity(0.64))
                dialogButton(title: "Cancel", isPrimary: false) {
                    viewModel.cancelLogin()
                    dismiss()
                }
            } else {
                Text(viewModel.errorMessage ?? "Unable to start WeTrakr login.")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
                    .multilineTextAlignment(.center)
                HStack(spacing: 18) {
                    dialogButton(title: "Close", isPrimary: false) { dismiss() }
                    dialogButton(title: "Retry", isPrimary: true) { viewModel.startLogin() }
                }
            }
        }
        .frame(width: 960)
        .padding(.horizontal, 88)
        .padding(.vertical, 64)
        .onAppear {
            viewModel.reload()
            if viewModel.mode == .disconnected && viewModel.deviceUserCode == nil {
                viewModel.startLogin()
            }
        }
        .onChange(of: viewModel.mode) { _, mode in
            if mode == .connected {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    dismiss()
                }
            }
        }
    }

    @ViewBuilder
    private func dialogButton(title: String, isPrimary: Bool, action: @escaping () -> Void) -> some View {
        ProviderLoginGlassButton(title: title, isPrimary: isPrimary, action: action)
    }
}

struct WeTrakrConnectedSettingsSheet: View {
    @ObservedObject var viewModel: WeTrakrSettingsViewModel
    let accentColor: Color
    @Binding var watchProgressSource: TraktWatchProgressSource

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @State private var showingDisconnectConfirmation = false

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("WeTrakr")
                                .font(.system(size: 36, weight: .bold))
                                .foregroundColor(.white)

                            Text(viewModel.username?.isEmpty == false
                                ? L10n.format("tvos_settings_simkl_manage_user_desc", fallback: "Connected as %@. Manage sync and account options.", viewModel.displayName ?? viewModel.username ?? "WeTrakr User")
                                : L10n.string("tvos_settings_simkl_manage_desc", fallback: "Manage WeTrakr sync and account options."))
                                .font(.system(size: 20, weight: .medium))
                                .foregroundColor(.white.opacity(0.62))
                        }

                        SettingsGroup(
                            title: L10n.string("account_title", fallback: "Account"),
                            subtitle: L10n.string("tvos_settings_wetrakr_account_info_subtitle", fallback: "Account information returned by WeTrakr")
                        ) {
                            if let username = viewModel.username, !username.isEmpty {
                                SettingsInfoRow(title: L10n.string("account_username", fallback: "Username"), value: username)
                            }
                            if let displayName = viewModel.displayName, !displayName.isEmpty {
                                SettingsInfoRow(title: "Display Name", value: displayName)
                            }
                            if let plan = viewModel.accountPlan, !plan.isEmpty {
                                SettingsInfoRow(title: L10n.string("account_plan", fallback: "Plan"), value: plan.uppercased())
                            }
                            if let accountID = viewModel.accountID, !accountID.isEmpty {
                                SettingsInfoRow(title: L10n.string("account_id", fallback: "Account ID"), value: accountID)
                            }
                            SettingsInfoRow(
                                title: "Auth Protocol",
                                value: "OAuth 2.0 (Device Flow)"
                            )
                        }

                        SettingsGroup(
                            title: L10n.string("tvos_settings_watch_stats", fallback: "Watch Stats"),
                            subtitle: L10n.string("tvos_settings_wetrakr_watch_stats_subtitle", fallback: "Watched activity returned from your WeTrakr account")
                        ) {
                            WeTrakrConnectedStatsStrip(
                                stats: viewModel.connectedStats,
                                isLoading: viewModel.isStatsLoading
                            )

                            SettingsActionRow(
                                title: L10n.string("tvos_settings_sync_now", fallback: "Sync Now"),
                                subtitle: L10n.string("tvos_settings_wetrakr_sync_watch_stats_subtitle", fallback: "Refresh WeTrakr watch progress, account information, and watch stats"),
                                value: viewModel.isLoading
                                    ? L10n.string("tvos_settings_syncing", fallback: "Syncing")
                                    : L10n.string("tvos_settings_refresh", fallback: "Refresh"),
                                accentColor: accentColor
                            ) {
                                viewModel.refreshNow()
                            }
                            .disabled(viewModel.isLoading)
                        }

                        SettingsGroup(
                            title: L10n.string("tvos_settings_wetrakr_features", fallback: "WeTrakr Features"),
                            subtitle: L10n.string("tvos_settings_wetrakr_features_subtitle", fallback: "Choose how WeTrakr is used throughout FlowNet")
                        ) {
                            if watchProgressSource != .wetrakr {
                                SettingsToggleRow(
                                    title: L10n.string("tvos_settings_wetrakr_scrobble", fallback: "Scrobble Playback"),
                                    subtitle: L10n.string(
                                        "tvos_settings_wetrakr_scrobble_sheet_subtitle",
                                        fallback: "Send playback progress and watched updates to your WeTrakr account"
                                    ),
                                    isOn: Binding(
                                        get: { RemoteTrackingState.isScrobbleEnabled(for: .wetrakr) },
                                        set: { RemoteTrackingState.setScrobbleEnabled($0, for: .wetrakr) }
                                    ),
                                    accentColor: accentColor
                                )
                            }

                            SettingsChoiceRow(
                                title: L10n.string("trakt_library_source_dialog_title", fallback: "Library Source"),
                                subtitle: L10n.string("tvos_settings_wetrakr_library_source_subtitle", fallback: "Use WeTrakr tracking lists as your Nuvio library"),
                                selection: librarySourceSelection,
                                options: RemoteTrackingState.availableLibrarySources().map(\.label),
                                accentColor: accentColor
                            )

                            SettingsChoiceRow(
                                title: L10n.string("trakt_watch_progress_dialog_title", fallback: "Watch Progress"),
                                subtitle: L10n.string("tvos_settings_wetrakr_watch_progress_subtitle", fallback: "Use WeTrakr for Resume, Continue Watching, and scrobbling"),
                                selection: watchProgressSelection,
                                options: RemoteTrackingState.availableProgressSources().map(\.label),
                                accentColor: accentColor
                            )
                        }

                        SettingsGroup(
                            title: L10n.string("account_login", fallback: "Account Login"),
                            subtitle: L10n.string("tvos_settings_wetrakr_account_login_subtitle", fallback: "Manage the WeTrakr connection for this FlowNet profile")
                        ) {
                            SettingsActionRow(
                                title: L10n.string("debrid_disconnect", fallback: "Disconnect"),
                                subtitle: L10n.string("tvos_settings_wetrakr_disconnect_subtitle", fallback: "Remove this profile's WeTrakr token from this Apple TV"),
                                value: L10n.string("debrid_disconnect", fallback: "Disconnect"),
                                accentColor: accentColor
                            ) {
                                showingDisconnectConfirmation = true
                            }
                            .disabled(viewModel.isLoading)
                        }

                        if let message = viewModel.statusMessage, !message.isEmpty {
                            Text(message)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.white.opacity(0.62))
                        }
                        if let error = viewModel.errorMessage, !error.isEmpty {
                            Text(error)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.red.opacity(0.9))
                        }
                    }
                    .frame(width: 1_000, alignment: .leading)
                    .padding(.horizontal, 52)
                    .padding(.vertical, 38)
                }
                .focusSection()
            }
        }
        .onExitCommand { dismiss() }
        .task {
            viewModel.reload()
            viewModel.loadConnectedData()
        }
        .onChange(of: viewModel.mode) { _, mode in
            if mode != .connected { dismiss() }
        }
        .confirmationDialog(
            "Disconnect WeTrakr?",
            isPresented: $showingDisconnectConfirmation,
            titleVisibility: .visible
        ) {
            Button(L10n.string("debrid_disconnect", fallback: "Disconnect"), role: .destructive) {
                viewModel.disconnect()
            }
            Button(L10n.string("action_cancel", fallback: "Cancel"), role: .cancel) {}
        }
    }

    private var watchProgressSelection: Binding<String> {
        Binding(
            get: { TraktSettingsStore.watchProgressSource.label },
            set: { label in
                TraktSettingsStore.markWatchProgressSourceChosenByUser()
                TraktSettingsStore.watchProgressSource =
                    TraktWatchProgressSource.allCases.first { $0.label == label } ?? .wetrakr
            }
        )
    }

    private var librarySourceSelection: Binding<String> {
        Binding(
            get: { TraktSettingsStore.librarySourceMode.label },
            set: { label in
                TraktSettingsStore.librarySourceMode =
                    TraktLibrarySourceMode.allCases.first { $0.label == label } ?? .local
            }
        )
    }
}

private struct WeTrakrConnectedStatsStrip: View {
    let stats: WeTrakrCachedStats?
    let isLoading: Bool

    var body: some View {
        HStack(spacing: 0) {
            stat(value: stats?.moviesWatched, label: L10n.string("nav_movies", fallback: "Movies"))
            divider
            stat(value: stats?.showsWatched, label: L10n.string("trakt_stat_shows", fallback: "Shows"))
            divider
            stat(value: stats?.episodesWatched, label: L10n.string("tmdb_episodes_title", fallback: "Episodes"))
            divider
            stat(
                text: stats?.totalWatchedHours.map { "\($0)h" },
                label: L10n.string("tvos_settings_hours", fallback: "Watched Hours")
            )
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) { Divider().overlay(Color.white.opacity(0.16)) }
        .overlay(alignment: .bottom) { Divider().overlay(Color.white.opacity(0.16)) }
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.16))
            .frame(width: 1, height: 72)
    }

    private func stat(value: Int?, label: String) -> some View {
        stat(text: value.map(String.init), label: label)
    }

    private func stat(text: String?, label: String) -> some View {
        VStack(spacing: 7) {
            Text(text ?? (isLoading ? "..." : "-"))
                .font(.system(size: 27, weight: .semibold))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(.white.opacity(0.62))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}
