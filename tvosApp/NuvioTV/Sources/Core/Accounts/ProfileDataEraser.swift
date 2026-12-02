import Foundation
import Security

/// Fork (FlowNet TV): removes everything this Apple TV keeps for one profile, when the profile is
/// deleted. Each store erases only that profile's data; other profiles are untouched. Profile ids
/// are never reused, so this is also what keeps abandoned credentials from lingering.
enum ProfileDataEraser {
    /// Keychain services whose items belong to one profile, with an account ending in
    /// ".<profile id>": media-server tokens, Usenet and SMB passwords, AI keys.
    static let profileKeychainServices = [
        JellyfinKeychainCredentialStorage.service,
        SMBCredentialStore.service,
        PlexCredentialStore.service,
        UsenetCredentialStore.service,
        SurpriseMeAIKeyStore.service,
        AISubtitleKeyStore.service,
    ]

    /// `LargePayloadStore` folders whose files belong to one profile, with the profile id in their
    /// key: the media servers' library indexes and watch states, binge groups and the last stream
    /// of each title.
    static let profilePayloadDirectories = [
        PlexLibraryIndex.storageDirectoryName,
        JellyfinLibraryIndex.storageDirectoryName,
        SMBLibraryIndex.storageDirectoryName,
        BingeGroupStore.storageDirectoryName,
        LastStreamQualityStore.storageDirectoryName,
        LastPlaybackStreamStore.storageDirectoryName,
    ]

    static func erase(profileID id: String) {
        guard !id.isEmpty, id != Profile.mainID else { return }
        // Watch state: Continue Watching (with its progress ledger, removals and collection
        // origins), watched marks, library, collections.
        ContinueWatchingStore.eraseProfile(id)
        WatchedStore.eraseProfile(id)
        LibraryStore.eraseProfile(id)
        CollectionsStore.eraseProfile(id)
        CalendarManualFollowStore.clear(profileID: id)
        // Sources and their credentials.
        IPTVSourceStore.removeProfile(id)
        BuiltInUsenetStore.removeProfile(id)
        ProfileAccountLogins.remove(for: id)
        removeKeychainItems(profileID: id)
        PlexCredentialStore.forgetCachedValues()
        // Media servers' synced libraries and indexes, interrupted Jellyfin syncs, stream memory.
        RemoteLibraryStore.clearAll(for: id)
        removeJellyfinSyncCheckpoints(profileID: id)
        removePayloads(profileID: id)
        // Settings last: the stores above may read the profile's settings while erasing.
        ProfileSettings.eraseProfile(id)
    }

    /// Deletes the files of `profilePayloadDirectories` whose key contains the profile id. Profile
    /// ids are UUIDs, so no other profile's key contains it. Returns how many files were deleted.
    @discardableResult
    static func removePayloads(profileID id: String) -> Int {
        guard !id.isEmpty, id != Profile.mainID else { return 0 }
        var removed = 0
        for directory in profilePayloadDirectories {
            for key in LargePayloadStore.keys(directory: directory) where key.contains(id) {
                LargePayloadStore.remove(key: key, directory: directory)
                removed += 1
            }
        }
        return removed
    }

    /// An interrupted Jellyfin sync keeps its checkpoint and listing pages under a hash of the
    /// profile and server, so they are found through the profile's saved servers.
    private static func removeJellyfinSyncCheckpoints(profileID id: String) {
        guard let data = ProfileSettings.store(for: id).data(forKey: SettingsKey.jellyfinServers),
              let servers = try? JSONDecoder().decode([JellyfinServerConfig].self, from: data) else { return }
        for server in servers {
            JellyfinSyncCheckpoints.remove(profileID: id, serverID: server.id)
        }
    }

    /// Deletes every item of `profileKeychainServices` whose account belongs to the profile. The
    /// items are listed rather than looked up through the profile's server lists, so a token whose
    /// server entry is already gone goes too. Returns how many items were deleted.
    @discardableResult
    static func removeKeychainItems(profileID id: String) -> Int {
        guard !id.isEmpty else { return 0 }
        let suffix = "." + id
        var removed = 0
        for service in profileKeychainServices {
            let list: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecReturnAttributes as String: kCFBooleanTrue as Any,
                kSecMatchLimit as String: kSecMatchLimitAll,
            ]
            var result: CFTypeRef?
            guard SecItemCopyMatching(list as CFDictionary, &result) == errSecSuccess,
                  let items = result as? [[String: Any]] else { continue }
            for account in items.compactMap({ $0[kSecAttrAccount as String] as? String })
            where account.hasSuffix(suffix) {
                let item: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: service,
                    kSecAttrAccount as String: account,
                ]
                if SecItemDelete(item as CFDictionary) == errSecSuccess { removed += 1 }
            }
        }
        return removed
    }
}
