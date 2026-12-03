import Foundation

/// Configured Jellyfin servers for the active profile. Mirrors
/// `SMBServerStore`'s UserDefaults-JSON-blob pattern: small, profile-scoped,
/// notification-driven so Settings and Home can react without a shared timer.
@MainActor
final class JellyfinServerStore: ObservableObject {
    static let shared = JellyfinServerStore()

    static let changedNotification = Notification.Name("nuvio.tv.jellyfin.servers.changed")

    @Published private(set) var servers: [JellyfinServerConfig] = []

    private init() {
        reload()
    }

    /// Re-reads from the active profile's store. Call after a profile switch.
    func reload() {
        guard let profileID = ProfileSettings.activeProfileID,
              !ProfileRetirement.isRetired(profileID) else {
            servers = []
            return
        }
        let suite = ProfileSettings.store(for: profileID)
        servers = suite === UserDefaults.standard ? [] : Self.load(from: suite) ?? []
    }

    func server(id: String) -> JellyfinServerConfig? {
        servers.first { $0.id == id }
    }

    @discardableResult
    func upsert(_ server: JellyfinServerConfig, profileID: String, token: String? = nil) -> Bool {
        update(profileID: profileID, beforeSave: {
            guard let token else { return true }
            return !token.isEmpty && JellyfinCredentialStore.save(token, forServerID: server.id, profileScope: profileID)
        }) { servers in
            if let index = servers.firstIndex(where: { $0.id == server.id }) {
                servers[index] = server
            } else {
                servers.append(server)
            }
        }
    }

    @discardableResult
    func remove(_ serverID: String, profileID: String) -> Bool {
        let saved = update(profileID: profileID, beforeSave: {
            // Keep the server ID available if either cleanup operation needs a retry.
            JellyfinSyncCheckpoints.remove(profileID: profileID, serverID: serverID, includeLegacyPages: false)
                && JellyfinCredentialStore.remove(forServerID: serverID, profileScope: profileID)
        }) { servers in
            servers.removeAll { $0.id == serverID }
        }
        if saved, ProfileSettings.activeProfileID == profileID {
            JellyfinLibraryIndex.shared.removeAll(forServerID: serverID)
        }
        return saved
    }

    private func update(
        profileID: String, beforeSave: () -> Bool, _ change: (inout [JellyfinServerConfig]) -> Void
    ) -> Bool {
        guard ProfileSettings.activeProfileID == profileID else { return false }
        var updated: [JellyfinServerConfig]?
        let admitted = ProfileSettings.commitPreferences(for: profileID) { suite in
            guard var servers = Self.load(from: suite) else { return }
            change(&servers)
            guard let data = try? JSONEncoder().encode(servers), beforeSave() else { return }
            suite.set(data, forKey: SettingsKey.jellyfinServers)
            updated = servers
        }
        guard admitted, let updated else { return false }
        if ProfileSettings.activeProfileID == profileID {
            servers = updated
            NotificationCenter.default.post(name: Self.changedNotification, object: nil)
        }
        return true
    }

    private static func load(from suite: UserDefaults) -> [JellyfinServerConfig]? {
        guard let value = suite.object(forKey: SettingsKey.jellyfinServers) else { return [] }
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode([JellyfinServerConfig].self, from: data)
    }
}
