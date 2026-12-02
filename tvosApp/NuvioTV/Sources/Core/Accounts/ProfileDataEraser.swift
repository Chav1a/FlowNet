import Foundation
import Security

/// Fork (FlowNet TV): removes everything this Apple TV keeps for one profile, when the profile is
/// deleted. Each store erases only that profile's data; other profiles are untouched.
///
/// The id is retired first (`ProfileRetirement`), so work that captured it can't store data for it
/// again, and erased second. Retired profiles are erased once more at the next launch
/// (`sweepRetiredProfiles`), which also retries anything a failed deletion left.
///
/// Not main-actor isolated: `ProfileManager.deleteProfile` calls it, and every store it reaches
/// guards its own state with a lock (or is a Keychain or file operation), none of them on the main
/// actor. Stores' locks are taken one after another, never nested here.
enum ProfileDataEraser {
    /// Keychain services whose items belong to one profile. Their accounts are
    /// "<item>.<profile id>" (a server id, a provider, "account", "owner", "server.<id>"), written
    /// without `kSecAttrSynchronizable`, so they never leave this Apple TV. Only these services are
    /// listed, and only generic passwords that aren't synchronizable are matched.
    static let profileKeychainServices = [
        JellyfinKeychainCredentialStorage.service,
        SMBCredentialStore.service,
        PlexCredentialStore.service,
        UsenetCredentialStore.service,
        SurpriseMeAIKeyStore.service,
        AISubtitleKeyStore.service,
    ]

    /// `LargePayloadStore` folders whose files belong to one profile: the media servers' library
    /// indexes and watch states, binge groups and the last stream of each title.
    static let profilePayloadDirectories = [
        PlexLibraryIndex.storageDirectoryName,
        JellyfinLibraryIndex.storageDirectoryName,
        SMBLibraryIndex.storageDirectoryName,
        BingeGroupStore.storageDirectoryName,
        LastStreamQualityStore.storageDirectoryName,
        LastPlaybackStreamStore.storageDirectoryName,
    ]

    /// The key formats of those folders' files: "<prefix>.<profile id>", and the Plex index's
    /// per-library files under "plexLibraryIndex.v2|<profile id>|".
    static let profilePayloadKeyPrefixes: Set<String> = [
        "plexLibraryIndex", "plexWatchStates", "plexRememberedItems", "jellyfinLibraryIndex",
        "smbLibraryIndex", "bingeGroups", "lastStreamQuality", "lastPlaybackStream",
    ]

    static func erase(profileID id: String) {
        guard !id.isEmpty, id != Profile.mainID else { return }
        // Before anything is removed: from now on no store keeps data written for this id.
        ProfileRetirement.retire(id)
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

    /// At launch, before a profile is opened: erases again each profile deleted since the last
    /// sweep. A write that wasn't guarded, or a deletion that failed, is caught here. A profile
    /// stays pending until nothing it owned is found any more.
    static func sweepRetiredProfiles(keychain: Keychain = .system) {
        for id in ProfileRetirement.pendingSweep() where id != Profile.mainID {
            erase(profileID: id)
            if ownedKeychainItems(profileID: id, keychain: keychain).isEmpty, ownedPayloads(profileID: id).isEmpty {
                ProfileRetirement.markSwept(id)
            }
        }
    }

    /// Whether `key` is one of the profile's payload files, by its exact format (never by a
    /// substring: another key could contain the id).
    static func payloadKey(_ key: String, belongsTo id: String) -> Bool {
        guard !id.isEmpty else { return false }
        if key.hasPrefix("plexLibraryIndex.v2|\(id)|") { return true }
        guard let dot = key.lastIndex(of: ".") else { return false }
        return key[key.index(after: dot)...] == id && profilePayloadKeyPrefixes.contains(String(key[..<dot]))
    }

    /// Whether a Keychain account of `profileKeychainServices` belongs to the profile: its last
    /// dot-separated component is the id.
    static func keychainAccount(_ account: String, belongsTo id: String) -> Bool {
        guard !id.isEmpty, let dot = account.lastIndex(of: ".") else { return false }
        return account[account.index(after: dot)...] == id
    }

    static func ownedPayloads(profileID id: String) -> [(directory: String, key: String)] {
        profilePayloadDirectories.flatMap { directory in
            LargePayloadStore.keys(directory: directory)
                .filter { payloadKey($0, belongsTo: id) }
                .map { (directory, $0) }
        }
    }

    static func ownedKeychainItems(profileID id: String, keychain: Keychain = .system) -> [(service: String, account: String)] {
        profileKeychainServices.flatMap { service in
            keychain.accounts(service).filter { keychainAccount($0, belongsTo: id) }.map { (service, $0) }
        }
    }

    /// Deletes the profile's files in `profilePayloadDirectories`. Returns how many were deleted.
    @discardableResult
    static func removePayloads(profileID id: String) -> Int {
        guard !id.isEmpty, id != Profile.mainID else { return 0 }
        let owned = ownedPayloads(profileID: id)
        for item in owned {
            LargePayloadStore.remove(key: item.key, directory: item.directory)
        }
        return owned.count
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

    /// The Keychain operations the eraser needs, so tests can run it against an in-memory keychain.
    struct Keychain {
        /// The accounts of every generic password item of a service.
        var accounts: (_ service: String) -> [String]
        /// Deletes one item; returns whether it was deleted.
        var delete: (_ service: String, _ account: String) -> Bool

        static let system = Keychain(
            accounts: { service in
                let query: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: service,
                    kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
                    kSecReturnAttributes as String: kCFBooleanTrue as Any,
                    kSecMatchLimit as String: kSecMatchLimitAll,
                ]
                var result: CFTypeRef?
                guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
                      let items = result as? [[String: Any]] else { return [] }
                return items.compactMap { $0[kSecAttrAccount as String] as? String }
            },
            delete: { service, account in
                let item: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: service,
                    kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
                    kSecAttrAccount as String: account,
                ]
                return SecItemDelete(item as CFDictionary) == errSecSuccess
            }
        )
    }

    /// Deletes every item of `profileKeychainServices` that belongs to the profile. The items are
    /// listed rather than looked up through the profile's server lists, so a token whose server
    /// entry is already gone goes too. Returns how many were deleted; one that couldn't be is
    /// found again by the launch sweep.
    @discardableResult
    static func removeKeychainItems(profileID id: String, keychain: Keychain = .system) -> Int {
        guard !id.isEmpty, id != Profile.mainID else { return 0 }
        return ownedKeychainItems(profileID: id, keychain: keychain)
            .filter { keychain.delete($0.service, $0.account) }
            .count
    }
}
