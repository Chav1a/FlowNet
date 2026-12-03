import SwiftUI
import AetherEngineSMB

struct SMBSettingsSection: View {
    let accentColor: Color
    let profileID: String

    @ObservedObject private var serverStore = SMBServerStore.shared
    @ObservedObject private var sessionManager = SMBSessionManager.shared
    @State private var editingServer: SMBServerConfig?
    @State private var isAddingServer = false
    @State private var scanningServer: SMBServerConfig?
    @State private var deletionFailed = false

    private var connectedServers: [SMBServerConfig] {
        serverStore.servers.filter { sessionManager.connectionState(for: $0.id).isConnected }
    }

    private var statusTitle: String {
        IntegrationServerStatus.title(connectedNames: connectedServers.map(\.displayName))
    }

    private var statusSubtitle: String {
        if !connectedServers.isEmpty {
            return L10n.string("smb_status_connected_subtitle", fallback: "This profile can play files from these shares.")
        }
        return serverStore.servers.isEmpty
            ? L10n.string("smb_status_no_servers_subtitle", fallback: "Add a server below to play files from its shares.")
            : L10n.string("smb_status_disconnected_subtitle", fallback: "Connect a server below to play files from its shares.")
    }

    var body: some View {
        SettingsGroup(
            title: L10n.string("smb_group_title", fallback: "SMB"),
            subtitle: L10n.string("smb_group_subtitle", fallback: "Play files from a NAS or PC on your local network")
        ) {
            IntegrationStatusRow(logo: .smb, title: statusTitle, subtitle: statusSubtitle)

            SettingsActionRow(
                title: L10n.string("smb_add_server", fallback: "Add Server"),
                subtitle: L10n.string("smb_add_server_subtitle", fallback: "Connect a share by host or IP address"),
                value: "",
                accentColor: accentColor
            ) {
                isAddingServer = true
            }

            ForEach(serverStore.servers) { server in
                SMBServerRow(
                    server: server,
                    accentColor: accentColor,
                    connectionState: sessionManager.connectionState(for: server.id),
                    testState: sessionManager.testState(for: server.id),
                    scanState: sessionManager.scanState(for: server.id),
                    onEdit: { editingServer = server },
                    onConnect: {
                        let generation = ProfileContextGeneration.generation
                        Task { await sessionManager.connect(server, profileID: profileID, contextGeneration: generation) }
                    },
                    onDisconnect: {
                        let generation = ProfileContextGeneration.generation
                        Task { await sessionManager.disconnect(server, profileID: profileID, contextGeneration: generation) }
                    },
                    onTest: {
                        let generation = ProfileContextGeneration.generation
                        Task { await sessionManager.test(server, profileID: profileID, contextGeneration: generation) }
                    },
                    onScan: { scanningServer = server },
                    onDelete: {
                        let generation = ProfileContextGeneration.generation
                        Task {
                            await sessionManager.disconnect(server, profileID: profileID, contextGeneration: generation)
                            guard !Task.isCancelled, ProfileContextGeneration.generation == generation,
                                  ProfileSettings.activeProfileID == profileID else { return }
                            deletionFailed = !serverStore.remove(server, profileID: profileID)
                        }
                    }
                )
            }
        }
        .alert(L10n.string("smb_delete_error", fallback: "Could not remove the SMB server."), isPresented: $deletionFailed) {
            Button(L10n.string("action_ok", fallback: "OK"), role: .cancel) {}
        }
        .sheet(isPresented: $isAddingServer) {
            SMBServerEditSheet(server: nil, accentColor: accentColor, profileID: profileID)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(item: $editingServer) { server in
            SMBServerEditSheet(server: server, accentColor: accentColor, profileID: profileID)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(item: $scanningServer) { server in
            SMBShareSelectionSheet(server: server, accentColor: accentColor, profileID: profileID)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }
}

/// One configured server: connection status plus Connect/Disconnect, Scan,
/// and Test — Scan and Test stay disabled until the connection succeeds, so a
/// server row never lets you scan a share list you don't have yet.
struct SMBServerRow: View {
    let server: SMBServerConfig
    let accentColor: Color
    let connectionState: SMBConnectionState
    let testState: SMBTestState
    let scanState: SMBScanState
    let onEdit: () -> Void
    let onConnect: () -> Void
    let onDisconnect: () -> Void
    let onTest: () -> Void
    let onScan: () -> Void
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
                    title: scanTitle,
                    accentColor: accentColor,
                    enabled: connectionState.isConnected,
                    isLoading: isScanning,
                    action: onScan
                )
                SMBRowButton(
                    title: L10n.string("smb_test", fallback: "Test"),
                    accentColor: accentColor,
                    enabled: connectionState.isConnected,
                    isLoading: testState == .testing,
                    action: onTest
                )
                Spacer()
                SMBDeleteButton(action: onDelete)
            }
        }
        .padding(.bottom, 4)
    }

    private var subtitleText: String {
        var parts = ["\(server.authSummary) · \(server.hostAndPort)/\(server.selectedShares.joined(separator: ","))"]
        if let count = server.lastScanTitleCount {
            parts.append(L10n.format("smb_title_count", fallback: "%d titles", count))
        }
        if case .failed(let message) = connectionState {
            parts.append(message)
        } else if case .failed(let message) = testState {
            parts.append(message)
        } else if case .reachable(let latencyMs) = testState {
            parts.append(L10n.format("smb_reachable_latency", fallback: "Reachable · %d ms", latencyMs))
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

    private var isScanning: Bool {
        if case .scanning = scanState { return true }
        return false
    }

    private var scanTitle: String {
        if case .scanning(let found, _) = scanState {
            return L10n.format("smb_scanning_count", fallback: "Scanning (%d)…", found)
        }
        return L10n.string("smb_scan", fallback: "Scan")
    }
}

/// Add or edit a server's connection settings. The password (when Sign In is
/// chosen) is written to Keychain on save, never to the persisted config.
private struct SMBServerEditSheet: View {
    let server: SMBServerConfig?
    let accentColor: Color
    let profileID: String

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue

    @State private var displayName: String
    @State private var host: String
    @State private var portText: String
    @State private var authKind: SMBAuthKind
    @State private var username: String
    @State private var password: String
    @State private var domain: String
    @State private var maxDepth: Int
    @State private var saveFailed = false

    init(server: SMBServerConfig?, accentColor: Color, profileID: String) {
        self.server = server
        self.accentColor = accentColor
        self.profileID = profileID
        _displayName = State(initialValue: server?.displayName ?? "")
        _host = State(initialValue: server?.host ?? "")
        _portText = State(initialValue: server?.port.map(String.init) ?? "")
        _authKind = State(initialValue: server?.authKind ?? .anonymous)
        _username = State(initialValue: server?.username ?? "")
        _password = State(initialValue: server.map { SMBCredentialStore.password(forServerID: $0.id, profileScope: profileID) } ?? "")
        _domain = State(initialValue: server?.domain ?? "")
        _maxDepth = State(initialValue: server?.maxDepth ?? 6)
    }

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor).ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(server == nil ? L10n.string("smb_add_server", fallback: "Add Server") : L10n.string("smb_edit_server", fallback: "Edit Server"))
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.white)

                    SettingsGroup(
                        title: L10n.string("smb_connection", fallback: "Connection"),
                        subtitle: L10n.string("smb_connection_subtitle", fallback: "Host or IP address of the server")
                    ) {
                        SettingsNativeTextFieldRow(
                            title: L10n.string("smb_display_name", fallback: "Name"),
                            subtitle: L10n.string("smb_display_name_subtitle", fallback: "Shown in Settings and on Home"),
                            placeholder: "Living Room NAS",
                            text: $displayName
                        )
                        SettingsNativeTextFieldRow(
                            title: L10n.string("smb_host", fallback: "Host"),
                            subtitle: L10n.string("smb_host_subtitle", fallback: "e.g. 192.168.1.10 or nas.local"),
                            placeholder: "192.168.1.10",
                            text: $host
                        )
                        SettingsNativeTextFieldRow(
                            title: L10n.string("smb_port", fallback: "Port"),
                            subtitle: L10n.string("smb_port_subtitle", fallback: "Leave blank for the default (445)"),
                            placeholder: "445",
                            text: $portText
                        )
                    }

                    SettingsGroup(
                        title: L10n.string("smb_authentication", fallback: "Authentication"),
                        subtitle: L10n.string("smb_authentication_subtitle", fallback: "How to sign in to this server")
                    ) {
                        SettingsChoiceRow(
                            title: L10n.string("smb_auth_mode", fallback: "Sign-in Method"),
                            subtitle: "",
                            selection: authKindSelection,
                            options: SMBAuthKind.allCases.map(\.title),
                            accentColor: accentColor
                        )
                        if authKind == .credentials {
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
                            SettingsNativeTextFieldRow(
                                title: L10n.string("smb_domain", fallback: "Domain (optional)"),
                                subtitle: "",
                                placeholder: "WORKGROUP",
                                text: $domain
                            )
                        }
                    }

                    SettingsGroup(
                        title: L10n.string("smb_scan_settings", fallback: "Scan"),
                        subtitle: L10n.string("smb_scan_settings_subtitle", fallback: "How deep to recurse into folders")
                    ) {
                        SettingsStepperRow(
                            title: L10n.string("smb_max_depth", fallback: "Max Folder Depth"),
                            subtitle: "",
                            value: $maxDepth,
                            range: 1...12,
                            step: 1,
                            suffix: "",
                            accentColor: accentColor
                        )
                    }

                    // Spread edge-to-edge (not packed under `.leading`) so a
                    // downward press from a right-aligned control higher up
                    // the sheet (the depth stepper's + button, the auth
                    // picker) always has a horizontally reachable target —
                    // tvOS's directional focus engine won't bridge a large
                    // gap between a right-edge control and a left-packed
                    // button pair. `.focusSection()` gives this row its own
                    // navigable region.
                    HStack {
                        SMBDialogButton(title: L10n.string("action_cancel", fallback: "Cancel"), isPrimary: false) { dismiss() }
                        Spacer()
                        SMBDialogButton(title: L10n.string("action_save", fallback: "Save"), isPrimary: true, enabled: canSave) {
                            if save() { dismiss() } else { saveFailed = true }
                        }
                    }
                    .focusSection()
                }
                .padding(40)
            }
        }
        .alert(L10n.string("smb_save_error", fallback: "Could not save the SMB server."), isPresented: $saveFailed) {
            Button(L10n.string("action_ok", fallback: "OK"), role: .cancel) {}
        }
    }

    private var canSave: Bool {
        !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var authKindSelection: Binding<String> {
        Binding(
            get: { authKind.title },
            set: { title in
                authKind = SMBAuthKind.allCases.first { $0.title == title } ?? .anonymous
            }
        )
    }

    private func save() -> Bool {
        let id = server?.id ?? UUID().uuidString
        let config = SMBServerConfig(
            id: id,
            displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            host: host.trimmingCharacters(in: .whitespacesAndNewlines),
            port: Int(portText.trimmingCharacters(in: .whitespacesAndNewlines)),
            authKind: authKind,
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            domain: domain.trimmingCharacters(in: .whitespacesAndNewlines),
            selectedShares: server?.selectedShares ?? [],
            maxDepth: maxDepth,
            lastScanDate: server?.lastScanDate,
            lastScanTitleCount: server?.lastScanTitleCount
        )
        let previousPassword = server.map { SMBCredentialStore.password(forServerID: $0.id, profileScope: profileID) }
        let newPassword = server == nil && password.isEmpty && config.authKind != .credentials ? nil : password
        guard SMBServerStore.shared.upsert(config, profileID: profileID, replacing: server, password: newPassword) else { return false }
        if let server, server.hostAndPort != config.hostAndPort || server.authKind != config.authKind
            || server.username != config.username || server.domain != config.domain || previousPassword != password {
            SMBSessionManager.shared.serverConnectionChanged(server.id, profileID: profileID)
        }
        return true
    }
}

/// Presented after "Scan" on a connected server: pick which shares to walk,
/// then watch live progress and the resulting match report.
private struct SMBShareSelectionSheet: View {
    let server: SMBServerConfig
    let accentColor: Color
    let profileID: String

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @ObservedObject private var sessionManager = SMBSessionManager.shared
    @State private var selectedShares: Set<String>
    @State private var savedServer: SMBServerConfig

    init(server: SMBServerConfig, accentColor: Color, profileID: String) {
        self.server = server
        self.accentColor = accentColor
        self.profileID = profileID
        _selectedShares = State(initialValue: Set(server.selectedShares))
        _savedServer = State(initialValue: server)
    }

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor).ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(L10n.format("smb_shares_on_server", fallback: "Shares on %@", server.displayName))
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.white)

                    if let shares = availableShares {
                        SettingsGroup(
                            title: L10n.string("smb_shares", fallback: "Shares"),
                            subtitle: L10n.string("smb_shares_subtitle", fallback: "Choose which shares to scan for video files")
                        ) {
                            ForEach(shares, id: \.name) { share in
                                SettingsToggleRow(
                                    title: share.name + (share.isAdmin ? "  ⚠︎" : ""),
                                    subtitle: share.comment,
                                    isOn: shareBinding(share.name),
                                    accentColor: accentColor
                                )
                            }
                        }
                    }

                    scanStatusView

                    // Spread edge-to-edge for the same reason as
                    // `SMBServerEditSheet`'s Cancel/Save row: the share
                    // toggles above are right-aligned switches, and a
                    // left-packed button pair is too far away for tvOS's
                    // directional focus to reach reliably from there.
                    HStack {
                        SMBDialogButton(title: L10n.string("action_cancel", fallback: "Close"), isPrimary: false) { dismiss() }
                        Spacer()
                        SMBDialogButton(
                            title: L10n.string("smb_start_scan", fallback: "Start Scan"),
                            isPrimary: true,
                            enabled: !selectedShares.isEmpty && !isScanning
                        ) {
                            startScan()
                        }
                    }
                    .focusSection()
                }
                .padding(40)
            }
        }
    }

    private var availableShares: [SMBShareInfo]? {
        if case .connected(let shares) = sessionManager.connectionState(for: server.id) {
            return shares
        }
        return nil
    }

    private var isScanning: Bool {
        if case .scanning = sessionManager.scanState(for: server.id) { return true }
        return false
    }

    private func shareBinding(_ name: String) -> Binding<Bool> {
        Binding(
            get: { selectedShares.contains(name) },
            set: { isOn in
                if isOn { selectedShares.insert(name) } else { selectedShares.remove(name) }
            }
        )
    }

    private func startScan() {
        var updated = savedServer
        updated.selectedShares = Array(selectedShares)
        let store = SMBServerStore.shared
        guard store.upsert(updated, profileID: profileID, replacing: savedServer),
              let current = store.server(id: updated.id) else { return }
        savedServer = current
        sessionManager.scan(current, profileID: profileID)
    }

    @ViewBuilder
    private var scanStatusView: some View {
        switch sessionManager.scanState(for: server.id) {
        case .idle:
            EmptyView()
        case .scanning(let found, let path):
            SettingsGroup(
                title: L10n.string("smb_scanning", fallback: "Scanning…"),
                subtitle: path
            ) {
                SettingsInfoRow(title: L10n.string("smb_found_so_far", fallback: "Found so far"), value: "\(found)")
            }
        case .done(let report):
            SettingsGroup(
                title: L10n.string("smb_scan_complete", fallback: "Scan Complete"),
                subtitle: L10n.string("smb_scan_complete_subtitle", fallback: "Matched titles appear on Home as Local titles")
            ) {
                SettingsInfoRow(title: L10n.string("smb_matched_titles", fallback: "Matched Titles"), value: "\(report.matchedTitles)")
                SettingsInfoRow(title: L10n.string("smb_matched_episodes", fallback: "Matched Episodes"), value: "\(report.matchedEpisodes)")
                SettingsInfoRow(title: L10n.string("smb_unmatched", fallback: "Unmatched"), value: "\(report.unmatched.count)")
                SettingsInfoRow(title: L10n.string("smb_skipped", fallback: "Skipped"), value: "\(report.skipped)")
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

}
