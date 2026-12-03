import SwiftUI

/// Usenet providers for on-device NZB streaming. Server details live in the
/// profile's settings, passwords in Keychain (`UsenetCredentialStore`).
@MainActor
private final class UsenetSettingsModel: ObservableObject {
    enum TestState: Equatable {
        case idle
        case testing
        case ok
        case failed(String)
    }

    let profileID: String?
    let store: UserDefaults
    var profileScope: String { profileID ?? "default" }
    @Published var servers: [UsenetSavedServer]
    @Published var tests: [String: TestState] = [:]

    init(profileID: String? = ProfileSettings.activeProfileID) {
        let store = ProfileSettings.store(for: profileID)
        self.profileID = profileID
        self.store = store
        servers = UsenetSettings.servers(store: store)
    }

    func reload() { servers = UsenetSettings.servers(store: store) }

    func remove(_ server: UsenetSavedServer) {
        guard UsenetSettings.remove(server.id, profileID: profileID) else { return }
        tests[server.id] = nil
        reload()
    }

    func test(_ server: UsenetSavedServer) {
        tests[server.id] = .testing
        let config = server.config(password: UsenetCredentialStore.password(forServerID: server.id, profileScope: profileScope))
        Task {
            let connection = UsenetNNTPConnection(config: config)
            do {
                try await connection.open()
                await connection.close()
                tests[server.id] = .ok
            } catch let error as UsenetNNTPError {
                await connection.close()
                tests[server.id] = .failed(UsenetConnectionPool.describe(error))
            } catch {
                await connection.close()
                tests[server.id] = .failed(error.localizedDescription)
            }
        }
    }
}

/// Settings → Usenet → Read Ahead on Disk: on or off, its size (a choice, or typed in GB) and
/// what tvOS reports free.
private struct UsenetDiskReadAheadRows: View {
    let accentColor: Color
    let profileID: String?
    let store: UserDefaults

    private static let customOption = "custom"
    @State private var isOn: Bool
    @State private var size: String
    @State private var customGB: String
    @State private var freeSpace: Int64 = -1

    init(accentColor: Color, profileID: String?) {
        self.accentColor = accentColor
        let store = ProfileSettings.store(for: profileID)
        self.profileID = profileID
        self.store = store
        let megabytes = UsenetSettings.diskReadAheadSizeMB(store: store)
        _isOn = State(initialValue: UsenetSettings.diskReadAhead(store: store))
        _size = State(initialValue: Self.option(for: megabytes))
        _customGB = State(initialValue: UsenetSettings.diskReadAheadGBText(megabytes))
    }

    private static func option(for megabytes: Int) -> String {
        UsenetSettings.diskReadAheadSizeOptions.contains(megabytes) ? String(megabytes) : customOption
    }

    private var sizeLabels: [String: String] {
        var labels = Dictionary(uniqueKeysWithValues: UsenetSettings.diskReadAheadSizeOptions.map {
            (String($0), ByteCountFormatter.string(fromByteCount: Int64($0) << 20, countStyle: .memory))
        })
        labels[Self.customOption] = L10n.string("usenet_disk_read_ahead_custom", fallback: "Custom")
        return labels
    }

    private var freeSpaceText: String {
        freeSpace >= 0 ? ByteCountFormatter.string(fromByteCount: freeSpace, countStyle: .file) : "—"
    }

    var body: some View {
        SettingsToggleRow(
            title: L10n.string("usenet_disk_read_ahead_title", fallback: "Read Ahead on Disk"),
            subtitle: L10n.string(
                "usenet_disk_read_ahead_subtitle",
                fallback: "Download ahead of playback into the Apple TV's cache, so skipping forward into it doesn't wait and a slower connection can build up a buffer. What was downloaded stays until playback ends. When off, only memory is used."
            ),
            isOn: $isOn,
            accentColor: accentColor
        )
        .onChange(of: isOn) { _, value in
            UsenetSettings.setDiskReadAhead(value, profileID: profileID)
        }

        if isOn {
            SettingsChoiceRow(
                title: L10n.string("usenet_disk_read_ahead_size_title", fallback: "Disk Read-Ahead Size"),
                subtitle: L10n.string(
                    "usenet_disk_read_ahead_size_subtitle",
                    fallback: "Most of it reads ahead, the rest keeps what was played for skipping back. 2 GB is about 6 minutes of a 1080p Blu-ray remux. It only grows while more than 1 GB of the Apple TV is free."
                ),
                selection: $size,
                options: UsenetSettings.diskReadAheadSizeOptions.map(String.init) + [Self.customOption],
                optionLabels: sizeLabels,
                accentColor: accentColor
            )
            .onChange(of: size) { _, value in
                if let megabytes = Int(value) {
                    UsenetSettings.setDiskReadAheadSizeMB(megabytes, profileID: profileID)
                    customGB = UsenetSettings.diskReadAheadGBText(megabytes)
                } else {
                    commitCustomSize()
                }
            }

            if size == Self.customOption {
                SettingsTextFieldRow(
                    title: L10n.string("usenet_disk_read_ahead_custom_title", fallback: "Custom Size (GB)"),
                    subtitle: L10n.string(
                        "usenet_disk_read_ahead_custom_subtitle",
                        fallback: "From 0.25 to 64 GB, for example 3 or 2.5."
                    ),
                    placeholder: "3",
                    text: $customGB,
                    fieldWidth: 200,
                    onCommit: commitCustomSize
                )
            }

            SettingsInfoRow(
                title: L10n.string("usenet_disk_free_title", fallback: "Free on This Apple TV (as tvOS reports it)"),
                value: freeSpaceText
            )
            .task {
                let reportedFreeSpace = await Task.detached(priority: .utility) {
                    UsenetDiskStore.reportedFreeSpace()
                }.value
                guard !Task.isCancelled else { return }
                freeSpace = reportedFreeSpace
            }
        }
    }

    private func commitCustomSize() {
        if let megabytes = UsenetSettings.diskReadAheadSizeMB(typedGB: customGB) {
            UsenetSettings.setDiskReadAheadSizeMB(megabytes, profileID: profileID)
            customGB = UsenetSettings.diskReadAheadGBText(megabytes)
        } else {
            customGB = UsenetSettings.diskReadAheadGBText(UsenetSettings.diskReadAheadSizeMB(store: store))
        }
    }
}

struct UsenetSettingsSection: View {
    let accentColor: Color

    @StateObject private var model = UsenetSettingsModel()
    @State private var editingServer: UsenetSavedServer?
    @State private var isAddingServer = false
    @State private var profile = UsenetSettings.profile().rawValue
    @State private var prefersOwnServers = UsenetSettings.prefersOwnServers()
    @State private var speedLimit = String(UsenetSettings.speedLimitMbps())
    @State private var showsBuiltInUsenet = false // Fork (Chav1a/NuvioTVOS), see FORK.md

    var body: some View {
        SettingsGroup(
            title: L10n.string("usenet_group_title", fallback: "Usenet"),
            subtitle: L10n.string("usenet_group_subtitle", fallback: "Stream NZB sources on this Apple TV with your own Usenet provider")
        ) {
            SettingsActionRow(
                title: L10n.string("usenet_add_server", fallback: "Add Server"),
                subtitle: L10n.string("usenet_add_server_subtitle", fallback: "Host, port and login of your provider (e.g. Eweka, Newshosting)"),
                value: "",
                accentColor: accentColor
            ) {
                isAddingServer = true
            }

            ForEach(model.servers) { server in
                UsenetServerRow(
                    server: server,
                    accentColor: accentColor,
                    testState: model.tests[server.id] ?? .idle,
                    onEdit: { editingServer = server },
                    onTest: { model.test(server) },
                    onDelete: { model.remove(server) }
                )
            }

            // Fork (Chav1a/NuvioTVOS): built-in Newznab search and sorting profiles. See FORK.md.
            SettingsActionRow(
                // Fork (FlowNet TV): the entry's visible name; the feature's types and keys are unchanged.
                title: L10n.string("flownet_newznab_indexers", fallback: "Newznab Indexers"),
                subtitle: L10n.string("fork_usenet_entry_subtitle", fallback: "Search your Newznab indexers directly, with provider priorities and sorting profiles"),
                value: BuiltInUsenetStore.configuration(profileScope: model.profileScope).enabled ? L10n.string("tvos_on", fallback: "On") : "",
                accentColor: accentColor
            ) {
                showsBuiltInUsenet = true
            }

            SettingsChoiceRow(
                title: L10n.string("usenet_profile_title", fallback: "Performance Profile"),
                subtitle: L10n.string("usenet_profile_subtitle", fallback: "Memory for buffered articles and how far ahead to read (32 / 64 / 128 MB)"),
                selection: $profile,
                options: UsenetMemoryProfile.allCases.map(\.rawValue),
                optionLabels: Dictionary(uniqueKeysWithValues: UsenetMemoryProfile.allCases.map { ($0.rawValue, $0.title) }),
                accentColor: accentColor
            )

            SettingsChoiceRow(
                title: L10n.string("usenet_speed_limit_title", fallback: "Speed Limit"),
                subtitle: L10n.string("usenet_speed_limit_subtitle", fallback: "Cap downloads while playing so buffering doesn't saturate your connection. 1080p needs about 5–10 Mbit/s, 4K remux up to 80."),
                selection: $speedLimit,
                options: UsenetSettings.speedLimitOptions.map(String.init),
                optionLabels: Dictionary(uniqueKeysWithValues: UsenetSettings.speedLimitOptions.map {
                    (String($0), $0 == 0 ? L10n.string("usenet_speed_unlimited", fallback: "Unlimited") : "\($0) Mbit/s")
                }),
                accentColor: accentColor
            )

            UsenetDiskReadAheadRows(accentColor: accentColor, profileID: model.profileID)

            SettingsToggleRow(
                title: L10n.string("usenet_prefer_own_title", fallback: "Always Use My Servers"),
                subtitle: L10n.string("usenet_prefer_own_subtitle", fallback: "Ignore servers an add-on sends with its streams. When off, yours are the fallback."),
                isOn: $prefersOwnServers,
                accentColor: accentColor
            )
        }
        .onChange(of: profile) { _, value in
            UsenetSettings.setProfile(UsenetMemoryProfile(rawValue: value) ?? .balanced, profileID: model.profileID)
        }
        .onChange(of: prefersOwnServers) { _, value in
            UsenetSettings.setPrefersOwnServers(value, profileID: model.profileID)
        }
        .onChange(of: speedLimit) { _, value in
            UsenetSettings.setSpeedLimitMbps(Int(value) ?? 0, profileID: model.profileID)
        }
        .onReceive(NotificationCenter.default.publisher(for: .usenetServersChanged)) { _ in
            model.reload()
            profile = UsenetSettings.profile(store: model.store).rawValue
            prefersOwnServers = UsenetSettings.prefersOwnServers(store: model.store)
            speedLimit = String(UsenetSettings.speedLimitMbps(store: model.store))
        }
        .sheet(isPresented: $isAddingServer) {
            UsenetServerEditSheet(server: nil, accentColor: accentColor, profileID: model.profileID)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(item: $editingServer) { server in
            UsenetServerEditSheet(server: server, accentColor: accentColor, profileID: model.profileID)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .fullScreenCover(isPresented: $showsBuiltInUsenet) {
            BuiltInUsenetSettingsSheet(accentColor: accentColor, profileID: model.profileID)
        }
    }
}

private struct UsenetServerRow: View {
    let server: UsenetSavedServer
    let accentColor: Color
    let testState: UsenetSettingsModel.TestState
    let onEdit: () -> Void
    let onTest: () -> Void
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
                            .fill(testState == .ok ? Color.green : Color.white.opacity(0.3))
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

            HStack(spacing: 12) {
                SMBRowButton(
                    title: L10n.string("smb_test", fallback: "Test"),
                    accentColor: accentColor,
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
        var parts = ["\(server.host):\(server.port)" + (server.useSSL ? " · SSL" : ""),
                     L10n.format("usenet_connections_count", fallback: "%d connections", server.connections)]
        if !server.isEnabled { parts.append(L10n.string("tvos_settings_disabled", fallback: "Disabled")) }
        if case .failed(let message) = testState { parts.append(message) }
        return parts.joined(separator: " · ")
    }

    private var statusText: String {
        switch testState {
        case .idle: return ""
        case .testing: return L10n.string("smb_connecting", fallback: "Connecting…")
        case .ok: return L10n.string("usenet_test_ok", fallback: "Login OK")
        case .failed: return L10n.string("smb_failed", fallback: "Failed")
        }
    }
}

/// How many connections to set and what more of them does, under the
/// Connections stepper. Measured on a 4K remux: on a line that tops out at
/// ~25 MB/s, 20 connections gave the same speed as 50 and jumps about a
/// second faster, because each article shares the line with fewer others.
private struct UsenetConnectionsGuide: View {
    private var lines: [String] {
        [
            L10n.string(
                "usenet_connections_guide_plan",
                fallback: "Never more than your plan allows: the server turns the rest away and FlowNet keeps to the ones it accepted."
            ),
            L10n.string(
                "usenet_connections_guide_line",
                fallback: "More connections help only until your internet line is full. A good start is one per 10 Mbit/s of your line: 20 for 200 Mbit/s, 50 for 500 Mbit/s."
            ),
            L10n.string(
                "usenet_connections_guide_more",
                fallback: "Beyond that, the speed stays the same but each article arrives later, so jumps in large 4K files take longer."
            ),
            L10n.string(
                "usenet_connections_guide_check",
                fallback: "To check, turn on the Playback Debug Overlay: if the Usenet speed doesn't rise with more connections, go back down."
            ),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("•")
                    Text(line)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.system(size: 17, weight: .medium))
        .foregroundColor(.white.opacity(0.56))
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct UsenetServerEditSheet: View {
    let server: UsenetSavedServer?
    let accentColor: Color
    let profileID: String?

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue

    @State private var name: String
    @State private var host: String
    @State private var portText: String
    @State private var useSSL: Bool
    @State private var username: String
    @State private var password: String
    @State private var connections: Int
    @State private var isEnabled: Bool
    @State private var saveFailed = false

    init(server: UsenetSavedServer?, accentColor: Color, profileID: String?) {
        self.server = server
        self.accentColor = accentColor
        self.profileID = profileID
        let owner = profileID ?? "default"
        _name = State(initialValue: server?.name ?? "")
        _host = State(initialValue: server?.host ?? "")
        _portText = State(initialValue: server.map { String($0.port) } ?? "")
        _useSSL = State(initialValue: server?.useSSL ?? true)
        _username = State(initialValue: server?.username ?? "")
        _password = State(initialValue: server.map { UsenetCredentialStore.password(forServerID: $0.id, profileScope: owner) } ?? "")
        _connections = State(initialValue: server?.connections ?? UsenetServerConfig.defaultConnections)
        _isEnabled = State(initialValue: server?.isEnabled ?? true)
    }

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor).ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(server == nil
                         ? L10n.string("usenet_add_server", fallback: "Add Server")
                         : L10n.string("usenet_edit_server", fallback: "Edit Server"))
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.white)

                    SettingsGroup(
                        title: L10n.string("smb_connection", fallback: "Connection"),
                        subtitle: L10n.string("usenet_connection_subtitle", fallback: "Your provider's news server")
                    ) {
                        SettingsNativeTextFieldRow(
                            title: L10n.string("smb_display_name", fallback: "Name"),
                            subtitle: "",
                            placeholder: "Eweka",
                            text: $name
                        )
                        SettingsNativeTextFieldRow(
                            title: L10n.string("smb_host", fallback: "Host"),
                            subtitle: L10n.string("usenet_host_subtitle", fallback: "e.g. news.eweka.nl"),
                            placeholder: "news.example.com",
                            text: $host
                        )
                        SettingsToggleRow(
                            title: L10n.string("usenet_ssl", fallback: "SSL / TLS"),
                            subtitle: L10n.string("usenet_ssl_subtitle", fallback: "Encrypted connection (port 563 by default)"),
                            isOn: $useSSL,
                            accentColor: accentColor
                        )
                        SettingsNativeTextFieldRow(
                            title: L10n.string("smb_port", fallback: "Port"),
                            subtitle: L10n.string("usenet_port_subtitle", fallback: "Leave blank for the default (563 with SSL, 119 without)"),
                            placeholder: useSSL ? "563" : "119",
                            text: $portText
                        )
                        SettingsStepperRow(
                            title: L10n.string("usenet_connections", fallback: "Connections"),
                            subtitle: L10n.string(
                                "usenet_connections_subtitle",
                                fallback: "At most what your plan allows (up to 100)."
                            ),
                            value: $connections,
                            range: 1...UsenetServerConfig.maxConnectionsLimit,
                            step: 1,
                            suffix: "",
                            accentColor: accentColor
                        )
                        UsenetConnectionsGuide()
                        SettingsToggleRow(
                            title: L10n.string("usenet_enabled", fallback: "Use This Server"),
                            subtitle: "",
                            isOn: $isEnabled,
                            accentColor: accentColor
                        )
                    }

                    SettingsGroup(
                        title: L10n.string("smb_authentication", fallback: "Authentication"),
                        subtitle: ""
                    ) {
                        SettingsNativeTextFieldRow(
                            title: L10n.string("smb_username", fallback: "Username"),
                            subtitle: "",
                            placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                            text: $username
                        )
                        SettingsNativeTextFieldRow(
                            title: L10n.string("smb_password", fallback: "Password"),
                            subtitle: L10n.string("tvos_settings_stored_locally_on_this_apple_tv", fallback: "Stored locally on this Apple TV"),
                            placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                            text: $password,
                            isSecure: true
                        )
                    }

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
        .alert(L10n.string("usenet_save_failed", fallback: "Could not save the Usenet server"), isPresented: $saveFailed) {
            Button(L10n.string("action_ok", fallback: "OK"), role: .cancel) {}
        }
    }

    private var trimmedHost: String { host.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canSave: Bool { !trimmedHost.isEmpty }

    private func save() -> Bool {
        let port = Int(portText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? (useSSL ? 563 : 119)
        let saved = UsenetSavedServer(
            id: server?.id ?? UUID().uuidString,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            host: trimmedHost,
            port: port,
            useSSL: useSSL,
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            connections: connections,
            isEnabled: isEnabled
        )
        return UsenetSettings.upsert(saved, password: password, profileID: profileID)
    }
}
