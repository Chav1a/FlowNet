import SwiftUI

struct JellyfinSettingsSection: View {
    let accentColor: Color
    let profileID: String

    @ObservedObject private var serverStore = JellyfinServerStore.shared
    @ObservedObject private var sessionManager = JellyfinSessionManager.shared
    @State private var editingServer: JellyfinServerConfig?
    @State private var isAddingServer = false
    @State private var syncingServer: JellyfinServerConfig?
    @State private var deletionFailed = false

    private var connectedServers: [JellyfinServerConfig] {
        serverStore.servers.filter { sessionManager.connectionState(for: $0.id).isConnected }
    }

    private var statusTitle: String {
        IntegrationServerStatus.title(connectedNames: connectedServers.map(\.displayName))
    }

    private var statusSubtitle: String {
        if !connectedServers.isEmpty {
            return L10n.string("jellyfin_status_connected_subtitle", fallback: "This profile can browse and play the server's library.")
        }
        return serverStore.servers.isEmpty
            ? L10n.string("jellyfin_status_no_servers_subtitle", fallback: "Add a server below to browse and play its library.")
            : L10n.string("jellyfin_status_disconnected_subtitle", fallback: "Connect a server below to browse and play its library.")
    }

    var body: some View {
        SettingsGroup(
            title: L10n.string("jellyfin_group_title", fallback: "Jellyfin"),
            subtitle: L10n.string("jellyfin_group_subtitle", fallback: "Browse and play a self-hosted Jellyfin server's library")
        ) {
            IntegrationStatusRow(logo: .jellyfin, title: statusTitle, subtitle: statusSubtitle)

            SettingsActionRow(
                title: L10n.string("jellyfin_add_server", fallback: "Add Server"),
                subtitle: L10n.string("jellyfin_add_server_subtitle", fallback: "Connect a server by URL"),
                value: "",
                accentColor: accentColor
            ) {
                isAddingServer = true
            }

            ForEach(serverStore.servers) { server in
                JellyfinServerRow(
                    server: server,
                    accentColor: accentColor,
                    connectionState: sessionManager.connectionState(for: server.id),
                    syncState: sessionManager.syncState(for: server.id),
                    onEdit: { editingServer = server },
                    onConnect: { Task { await sessionManager.connect(server, profileID: profileID) } },
                    onDisconnect: { sessionManager.disconnect(server, profileID: profileID) },
                    onSync: { syncingServer = server },
                    onDelete: {
                        guard ProfileSettings.activeProfileID == profileID else { return }
                        sessionManager.disconnect(server, profileID: profileID)
                        deletionFailed = !serverStore.remove(server.id, profileID: profileID)
                    }
                )
            }
        }
        .alert(L10n.string("jellyfin_delete_error", fallback: "Could not remove the Jellyfin server."), isPresented: $deletionFailed) {
            Button(L10n.string("action_ok", fallback: "OK"), role: .cancel) {}
        }
        .sheet(isPresented: $isAddingServer) {
            JellyfinServerEditSheet(server: nil, accentColor: accentColor, profileID: profileID)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(item: $editingServer) { server in
            JellyfinServerEditSheet(server: server, accentColor: accentColor, profileID: profileID)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(item: $syncingServer) { server in
            JellyfinLibrarySelectionSheet(server: server, accentColor: accentColor, profileID: profileID)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }
}

/// One configured server: connection status plus Connect/Disconnect and
/// Sync — Sync stays disabled until the connection succeeds, same as
/// `SMBServerRow`'s Scan.
private struct JellyfinServerRow: View {
    let server: JellyfinServerConfig
    let accentColor: Color
    let connectionState: JellyfinConnectionState
    let syncState: JellyfinSyncState
    let onEdit: () -> Void
    let onConnect: () -> Void
    let onDisconnect: () -> Void
    let onSync: () -> Void
    let onDelete: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: onEdit) {
                SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                    SettingsRowText(title: server.displayName, subtitle: subtitleText)

                    Spacer(minLength: 24)

                    HStack(spacing: 8) {
                        Circle()
                            .fill(connectionState.isConnected ? Color.green : Color.white.opacity(0.3))
                            .frame(width: 10, height: 10)
                        Text(statusText)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))
                    }
                }
            }
            .buttonStyle(PosterCardButtonStyle())
            .focused($isFocused)
            .focusEffectDisabledIfAvailable()
            .entryLockable()

            HStack(spacing: 12) {
                if connectionState.isConnected {
                    SMBRowButton(title: L10n.string("smb_disconnect", fallback: "Disconnect"), accentColor: accentColor, action: onDisconnect)
                } else {
                    SMBRowButton(
                        title: connectionState == .connecting
                            ? L10n.string("smb_connecting", fallback: "Connecting…")
                            : L10n.string("smb_connect", fallback: "Connect"),
                        accentColor: accentColor,
                        isLoading: connectionState == .connecting,
                        action: onConnect
                    )
                }
                SMBRowButton(
                    title: syncTitle,
                    accentColor: accentColor,
                    enabled: connectionState.isConnected,
                    isLoading: isSyncing,
                    action: onSync
                )
                Spacer()
                SMBDeleteButton(action: onDelete)
            }
        }
        .padding(.bottom, 4)
    }

    private var subtitleText: String {
        var parts = ["\(server.authSummary) · \(server.baseURLString)"]
        if let count = server.lastSyncTitleCount {
            parts.append(L10n.format("smb_title_count", fallback: "%d titles", count))
        }
        if case .failed(let message) = connectionState {
            parts.append(message)
        }
        return parts.joined(separator: " — ")
    }

    private var statusText: String {
        switch connectionState {
        case .disconnected: return L10n.string("debrid_not_set", fallback: "Not set")
        case .connecting: return L10n.string("smb_connecting", fallback: "Connecting…")
        case .connected: return L10n.string("debrid_connected", fallback: "Connected")
        case .failed: return L10n.string("smb_failed", fallback: "Failed")
        }
    }

    private var isSyncing: Bool {
        if case .syncing = syncState { return true }
        return false
    }

    private var syncTitle: String {
        if case .syncing(let progress) = syncState {
            if let total = progress.total {
                return L10n.format("jellyfin_syncing_count_total", fallback: "Syncing (%d / %d)…", progress.found, total)
            }
            return L10n.format("jellyfin_syncing_count", fallback: "Syncing (%d)…", progress.found)
        }
        return L10n.string("jellyfin_sync", fallback: "Sync")
    }
}

/// Add or edit a server's connection settings. In `.login` mode, Save
/// exchanges the username/password for an access token immediately (so a
/// bad password is caught before the sheet closes) and writes the token to
/// Keychain; in `.apiKey` mode the pasted key is written as-is.
private struct JellyfinServerEditSheet: View {
    let server: JellyfinServerConfig?
    let accentColor: Color
    let profileID: String

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue

    @State private var displayName: String
    @State private var baseURLString: String
    @State private var authKind: JellyfinAuthKind
    @State private var username: String
    @State private var password: String
    @State private var apiKey: String
    @State private var syncAutomatically: Bool
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var saveTask: Task<Void, Never>?
    @State private var saveGeneration: UInt64 = 0

    init(server: JellyfinServerConfig?, accentColor: Color, profileID: String) {
        self.server = server
        self.accentColor = accentColor
        self.profileID = profileID
        _displayName = State(initialValue: server?.displayName ?? "")
        _baseURLString = State(initialValue: server?.baseURLString ?? "")
        _authKind = State(initialValue: server?.authKind ?? .apiKey)
        _username = State(initialValue: server?.username ?? "")
        let storedToken = server.map { JellyfinCredentialStore.token(forServerID: $0.id, profileScope: profileID) } ?? ""
        _password = State(initialValue: server?.authKind == .login ? storedToken : "")
        _apiKey = State(initialValue: server?.authKind == .apiKey ? storedToken : "")
        _syncAutomatically = State(initialValue: server?.syncAutomatically ?? true)
    }

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor).ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(server == nil ? L10n.string("jellyfin_add_server", fallback: "Add Server") : L10n.string("jellyfin_edit_server", fallback: "Edit Server"))
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.white)

                    SettingsGroup(
                        title: L10n.string("smb_connection", fallback: "Connection"),
                        subtitle: L10n.string("jellyfin_connection_subtitle", fallback: "URL of the Jellyfin server")
                    ) {
                        SettingsNativeTextFieldRow(
                            title: L10n.string("smb_display_name", fallback: "Name"),
                            subtitle: L10n.string("smb_display_name_subtitle", fallback: "Shown in Settings and on Home"),
                            placeholder: "Living Room Server",
                            text: $displayName
                        )
                        SettingsNativeTextFieldRow(
                            title: L10n.string("jellyfin_server_url", fallback: "Server URL"),
                            subtitle: L10n.string("jellyfin_server_url_subtitle", fallback: "e.g. http://192.168.1.10:8096"),
                            placeholder: "http://192.168.1.10:8096",
                            text: $baseURLString
                        )
                    }

                    SettingsGroup(
                        title: L10n.string("smb_authentication", fallback: "Authentication"),
                        subtitle: L10n.string("jellyfin_authentication_subtitle", fallback: "An API key (Dashboard → API Keys) avoids typing a password on the Apple TV keyboard")
                    ) {
                        SettingsChoiceRow(
                            title: L10n.string("smb_auth_mode", fallback: "Sign-in Method"),
                            subtitle: "",
                            selection: authKindSelection,
                            options: JellyfinAuthKind.allCases.map(\.title),
                            accentColor: accentColor
                        )
                        if authKind == .apiKey {
                            SettingsNativeTextFieldRow(
                                title: L10n.string("jellyfin_api_key", fallback: "API Key"),
                                subtitle: "",
                                placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                                text: $apiKey,
                                isSecure: true
                            )
                        } else {
                            SettingsNativeTextFieldRow(
                                title: L10n.string("smb_username", fallback: "Username"),
                                subtitle: "",
                                placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                                text: $username
                            )
                            SettingsNativeTextFieldRow(
                                title: L10n.string("smb_password", fallback: "Password"),
                                subtitle: L10n.string(
                                    "tvos_settings_stored_locally_on_this_apple_tv",
                                    fallback: "Stored locally on this Apple TV"
                                ),
                                placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                                text: $password,
                                isSecure: true
                            )
                        }
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.system(size: 15, weight: .regular))
                                .foregroundColor(.red.opacity(0.85))
                        }
                    }

                    SettingsGroup(
                        title: L10n.string("jellyfin_sync_group_title", fallback: "Library Sync"),
                        subtitle: L10n.string("jellyfin_sync_group_subtitle", fallback: "Automatically refresh library contents in the background")
                    ) {
                        SettingsToggleRow(
                            title: L10n.string("jellyfin_sync_automatically", fallback: "Sync Automatically"),
                            subtitle: L10n.string("jellyfin_sync_automatically_subtitle", fallback: "Refresh library content on launch and when returning to the app"),
                            isOn: $syncAutomatically,
                            accentColor: accentColor
                        )
                    }

                    HStack {
                        SMBDialogButton(title: L10n.string("action_cancel", fallback: "Cancel"), isPrimary: false) {
                            cancelPendingSave()
                            dismiss()
                        }
                        Spacer()
                        SMBDialogButton(
                            title: isSaving
                                ? L10n.string("smb_connecting", fallback: "Connecting…")
                                : L10n.string("action_save", fallback: "Save"),
                            isPrimary: true,
                            enabled: canSave && !isSaving
                        ) {
                            save()
                        }
                    }
                    .focusSection()
                }
                .padding(40)
            }
        }
        .onDisappear(perform: cancelPendingSave)
    }

    private var canSave: Bool {
        guard !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              URL(string: baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)) != nil else { return false }
        switch authKind {
        case .apiKey: return !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .login: return !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty
        }
    }

    private var authKindSelection: Binding<String> {
        Binding(
            get: { authKind.title },
            set: { title in
                authKind = JellyfinAuthKind.allCases.first { $0.title == title } ?? .apiKey
            }
        )
    }

    private func save() {
        guard let baseURL = URL(string: baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
        cancelPendingSave()
        let generation = saveGeneration
        isSaving = true
        errorMessage = nil
        let id = server?.id ?? UUID().uuidString
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        let selectedAuthKind = authKind
        let selectedAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let selectedUsername = username
        let selectedPassword = password
        saveTask = Task { @MainActor in
            defer {
                if generation == saveGeneration {
                    saveTask = nil
                    isSaving = false
                }
            }
            guard !Task.isCancelled, generation == saveGeneration,
                  ProfileSettings.activeProfileID == profileID,
                  !ProfileRetirement.isRetired(profileID) else { return }
            do {
                let token: String
                let userId: String
                switch selectedAuthKind {
                case .apiKey:
                    token = selectedAPIKey
                    userId = try await JellyfinClient.currentUserId(baseURL: baseURL, apiKey: token, username: selectedUsername)
                case .login:
                    let result = try await JellyfinSessionManager.login(baseURL: baseURL, username: selectedUsername, password: selectedPassword)
                    token = result.accessToken
                    userId = result.userId
                }

                guard !Task.isCancelled, generation == saveGeneration,
                      ProfileSettings.activeProfileID == profileID else { return }

                let config = JellyfinServerConfig(
                    id: id,
                    displayName: trimmedName,
                    baseURLString: baseURL.absoluteString,
                    authKind: selectedAuthKind,
                    username: selectedUsername.trimmingCharacters(in: .whitespacesAndNewlines),
                    userId: userId,
                    selectedLibraryIDs: server?.selectedLibraryIDs ?? [],
                    lastSyncDate: server?.lastSyncDate,
                    lastSyncTitleCount: server?.lastSyncTitleCount,
                    syncAutomatically: syncAutomatically
                )
                guard JellyfinServerStore.shared.upsert(config, profileID: profileID, token: token) else {
                    errorMessage = L10n.string("jellyfin_save_error", fallback: "Could not save the Jellyfin server.")
                    return
                }
                dismiss()
            } catch {
                guard !Task.isCancelled, generation == saveGeneration else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func cancelPendingSave() {
        saveGeneration &+= 1
        saveTask?.cancel()
        saveTask = nil
        isSaving = false
    }
}

/// Presented after "Sync" on a connected server: pick which libraries to
/// pull from, then watch live progress and the resulting match report.
private struct JellyfinLibrarySelectionSheet: View {
    let server: JellyfinServerConfig
    let accentColor: Color
    let profileID: String

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @ObservedObject private var sessionManager = JellyfinSessionManager.shared
    @State private var selectedLibraryIDs: Set<String>
    @State private var syncAutomatically: Bool

    init(server: JellyfinServerConfig, accentColor: Color, profileID: String) {
        self.server = server
        self.accentColor = accentColor
        self.profileID = profileID
        _selectedLibraryIDs = State(initialValue: Set(server.selectedLibraryIDs))
        _syncAutomatically = State(initialValue: server.syncAutomatically)
    }

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor).ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(L10n.format("jellyfin_libraries_on_server", fallback: "Libraries on %@", server.displayName))
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.white)

                    SettingsGroup(
                        title: L10n.string("jellyfin_sync_options", fallback: "Sync Options"),
                        subtitle: L10n.string("jellyfin_sync_options_subtitle", fallback: "Automatic background updates for this server")
                    ) {
                        SettingsToggleRow(
                            title: L10n.string("jellyfin_sync_automatically", fallback: "Sync Automatically"),
                            subtitle: L10n.string("jellyfin_sync_automatically_subtitle", fallback: "Refresh library content on launch and when returning to the app"),
                            isOn: syncAutomaticallyBinding,
                            accentColor: accentColor
                        )
                    }

                    if let libraries = availableLibraries {
                        SettingsGroup(
                            title: L10n.string("jellyfin_libraries", fallback: "Libraries"),
                            subtitle: L10n.string("jellyfin_libraries_subtitle", fallback: "Choose which libraries to sync")
                        ) {
                            ForEach(libraries) { library in
                                SettingsToggleRow(
                                    title: library.name,
                                    subtitle: library.collectionType ?? "",
                                    isOn: libraryBinding(library.id),
                                    accentColor: accentColor
                                )
                            }
                        }
                    }

                    syncStatusView

                    HStack {
                        SMBDialogButton(title: L10n.string("action_cancel", fallback: "Close"), isPrimary: false) { dismiss() }
                        Spacer()
                        SMBDialogButton(
                            title: L10n.string("jellyfin_start_sync", fallback: "Start Sync"),
                            isPrimary: true,
                            enabled: !selectedLibraryIDs.isEmpty && !isSyncing
                        ) {
                            startSync()
                        }
                    }
                    .focusSection()
                }
                .padding(40)
            }
        }
    }

    private var availableLibraries: [JellyfinLibrary]? {
        if case .connected(let libraries) = sessionManager.connectionState(for: server.id) {
            return libraries
        }
        return nil
    }

    private var isSyncing: Bool {
        if case .syncing = sessionManager.syncState(for: server.id) { return true }
        return false
    }

    private func libraryBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { selectedLibraryIDs.contains(id) },
            set: { isOn in
                if isOn { selectedLibraryIDs.insert(id) } else { selectedLibraryIDs.remove(id) }
            }
        )
    }

    private var syncAutomaticallyBinding: Binding<Bool> {
        Binding(
            get: { syncAutomatically },
            set: { newValue in
                syncAutomatically = newValue
                if ProfileSettings.activeProfileID == profileID,
                   var current = JellyfinServerStore.shared.server(id: server.id) {
                    current.syncAutomatically = newValue
                    JellyfinServerStore.shared.upsert(current, profileID: profileID)
                }
            }
        )
    }

    private func startSync() {
        var updated = server
        updated.selectedLibraryIDs = Array(selectedLibraryIDs)
        updated.syncAutomatically = syncAutomatically
        guard JellyfinServerStore.shared.upsert(updated, profileID: profileID) else { return }
        sessionManager.sync(updated, profileID: profileID)
    }

    @ViewBuilder
    private var syncStatusView: some View {
        switch sessionManager.syncState(for: server.id) {
        case .idle:
            EmptyView()
        case .syncing(let progress):
            SettingsGroup(
                title: syncStageTitle(progress.stage),
                subtitle: progress.currentLibrary
            ) {
                let count = progress.total.map { "\(progress.found) / \($0)" } ?? "\(progress.found)"
                SettingsInfoRow(title: L10n.string("smb_found_so_far", fallback: "Found so far"), value: count)
            }
        case .done(let report):
            SettingsGroup(
                title: L10n.string("smb_scan_complete", fallback: "Scan Complete"),
                subtitle: L10n.string("jellyfin_sync_complete_subtitle", fallback: "Matched titles appear on Home as Jellyfin")
            ) {
                SettingsInfoRow(title: L10n.string("smb_matched_titles", fallback: "Matched Titles"), value: "\(report.matchedTitles)")
                SettingsInfoRow(title: L10n.string("smb_matched_episodes", fallback: "Matched Episodes"), value: "\(report.matchedEpisodes)")
                SettingsInfoRow(title: L10n.string("smb_unmatched", fallback: "Unmatched"), value: "\(report.unmatched.count)")
                if !report.unmatched.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(report.unmatched.prefix(20), id: \.self) { name in
                            Text(name)
                                .font(.system(size: 15, weight: .regular))
                                .foregroundColor(.white.opacity(0.5))
                                .lineLimit(1)
                        }
                    }
                }
            }
        case .failed(let message):
            SettingsGroup(
                title: L10n.string("smb_scan_failed", fallback: "Scan Failed"),
                subtitle: message
            ) { EmptyView() }
        }
    }

    private func syncStageTitle(_ stage: JellyfinSyncProgress.Stage) -> String {
        switch stage {
        case .items:
            return L10n.string("jellyfin_syncing_items", fallback: "Syncing library items…")
        case .episodes:
            return L10n.string("jellyfin_syncing_episodes", fallback: "Loading episodes…")
        case .resolving:
            return L10n.string("jellyfin_syncing_resolving", fallback: "Matching titles…")
        case .saving:
            return L10n.string("jellyfin_syncing_saving", fallback: "Saving library index…")
        }
    }
}
