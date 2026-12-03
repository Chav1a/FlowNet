import Foundation

/// Configured SMB servers for the active profile.
@MainActor
final class SMBServerStore: ObservableObject {
    static let shared = SMBServerStore()
    static let changedNotification = Notification.Name("nuvio.tv.smb.servers.changed")

    @Published private(set) var servers: [SMBServerConfig] = []

    private var loadedProfileID: String?

    private init() { reload() }

    func reload() {
        guard let profileID = ProfileSettings.activeProfileID, !ProfileRetirement.isRetired(profileID) else {
            loadedProfileID = nil
            servers = []
            return
        }
        let suite = ProfileSettings.store(for: profileID)
        loadedProfileID = profileID
        servers = suite === UserDefaults.standard ? [] : Self.load(from: suite) ?? []
    }

    func server(id: String) -> SMBServerConfig? {
        guard let loadedProfileID, ProfileSettings.activeProfileID == loadedProfileID else { return nil }
        return servers.first { $0.id == id }
    }

    @discardableResult
    func upsert(
        _ server: SMBServerConfig, profileID: String, replacing previous: SMBServerConfig? = nil,
        password: String? = nil
    ) -> Bool {
        update(profileID: profileID, beforeSave: { _ in
            guard let password else { return true }
            return SMBCredentialStore.save(password, forServerID: server.id, profileScope: profileID)
        }) { servers in
            if let index = servers.firstIndex(where: { $0.id == server.id }) {
                let current = servers[index]
                if let previous, !current.matchesSettings(previous) { return false }
                var edited = server
                edited.lastScanDate = current.lastScanDate
                edited.lastScanTitleCount = current.lastScanTitleCount
                servers[index] = edited
            } else {
                guard previous == nil else { return false }
                servers.append(server)
            }
            return true
        }
    }

    func recordScan(
        for server: SMBServerConfig, profileID: String, titles: [SMBIndexedTitle], completedAt: Date
    ) -> Bool {
        let saved = update(profileID: profileID, beforeSave: { suite in
            SMBLibraryIndex.shared.save(titles, forServerID: server.id, profileID: profileID, in: suite)
        }) { servers in
            guard let index = servers.firstIndex(of: server) else { return false }
            servers[index].lastScanDate = completedAt
            servers[index].lastScanTitleCount = titles.count
            return true
        }
        if saved { SMBLibraryIndex.shared.indexChanged(for: profileID) }
        return saved
    }

    func remove(_ server: SMBServerConfig, profileID: String) -> Bool {
        let saved = update(profileID: profileID, beforeSave: { suite in
            // Keep the server ID for retry if credential or index cleanup fails.
            SMBCredentialStore.remove(forServerID: server.id, profileScope: profileID)
                && SMBLibraryIndex.shared.save(nil, forServerID: server.id, profileID: profileID, in: suite)
        }) { servers in
            guard let index = servers.firstIndex(where: { $0.matchesSettings(server) }) else { return false }
            servers.remove(at: index)
            return true
        }
        if saved { SMBLibraryIndex.shared.indexChanged(for: profileID) }
        return saved
    }

    private func update(
        profileID: String, beforeSave: (UserDefaults) -> Bool, _ change: (inout [SMBServerConfig]) -> Bool
    ) -> Bool {
        guard ProfileSettings.activeProfileID == profileID else { return false }
        var updated: [SMBServerConfig]?
        let admitted = ProfileSettings.commitPreferences(for: profileID) { suite in
            guard var servers = Self.load(from: suite), change(&servers),
                  let bytes = try? JSONEncoder().encode(servers), beforeSave(suite) else { return }
            suite.set(bytes, forKey: SettingsKey.smbServers)
            updated = servers
        }
        guard admitted, let updated else { return false }
        if ProfileSettings.activeProfileID == profileID {
            loadedProfileID = profileID
            servers = updated
            NotificationCenter.default.post(name: Self.changedNotification, object: nil)
        }
        return true
    }

    private static func load(from suite: UserDefaults) -> [SMBServerConfig]? {
        guard let value = suite.object(forKey: SettingsKey.smbServers) else { return [] }
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode([SMBServerConfig].self, from: data)
    }
}
