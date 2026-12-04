import Foundation
import Security

/// Fork (FlowNet TV): removes everything this Apple TV keeps for one profile, when the profile is
/// deleted. Each store erases only that profile's data; other profiles are untouched.
///
/// Retirement closes write admission before cleanup. If a write is still in
/// flight, its owner stays pending and cleanup is scheduled when it drains.
enum ProfileDataEraser {
    /// Keychain services whose items belong to one profile. Their accounts are
    /// "<item>.<profile id>" (a server id, a provider, "account", "owner", "server.<id>"), written
    /// without `kSecAttrSynchronizable`, so they never leave this Apple TV.
    static let profileKeychainServices = [
        JellyfinKeychainCredentialStorage.service,
        SMBCredentialStore.service,
        PlexCredentialStore.service,
        UsenetCredentialStore.service,
        SurpriseMeAIKeyStore.service,
        AISubtitleKeyStore.service,
    ]

    /// `LargePayloadStore` folders with profile-owned files. Continue Watching
    /// verifies its snapshots separately using its own paths.
    static let profilePayloadDirectories = [
        PlexLibraryIndex.storageDirectoryName,
        JellyfinLibraryIndex.storageDirectoryName,
        SMBLibraryIndex.storageDirectoryName,
        BingeGroupStore.storageDirectoryName,
        LastStreamQualityStore.storageDirectoryName,
        WatchProgressLedger.storageDirectoryName,
        LibraryStore.storageDirectoryName,
        CollectionsStore.storageDirectoryName,
        HomeCatalogPayloadStore.directoryName,
        TVHomeCatalogOrder.snapshotDirectoryName,
        LocalCollectionsExportFile.storageDirectoryName,
        WatchedStore.storageDirectoryName,
        LastPlaybackStreamStore.storageDirectoryName,
    ]

    /// The key formats of those folders' files: "<prefix>.<profile id>", and the Plex index's
    /// per-library files under "plexLibraryIndex.v2|<profile id>|".
    static let profilePayloadKeyPrefixes: Set<String> = [
        "plexLibraryIndex", "plexWatchStates", "plexRememberedItems", "jellyfinLibraryIndex",
        WatchProgressLedger.baseKey,
        LibraryStore.baseKey,
        CollectionsStore.baseKey,
        WatchedStore.baseKey,
        "smbLibraryIndex", "bingeGroups", "lastStreamQuality", "lastPlaybackStream",
    ]

    static func erase(profileID id: String, keychain: Keychain = .system,
                      continueWatchingFileManager: FileManager = .default,
                      scheduleAfterDrain: @escaping @Sendable (String) -> Void = { scheduleSweep($0) }) {
        guard ProfileRetirement.retire(id),
              ProfileRetirement.beginSweep(id, whenDrained: { scheduleAfterDrain(id) }) else { return }
        defer { ProfileRetirement.endSweep(id) }
        _ = eraseStores(profileID: id, keychain: keychain, continueWatchingFileManager: continueWatchingFileManager)
        // The synchronous deletion path can start eviction, but only the verified sweep clears pending.
        Task { await AISubtitleTranslationCache.shared.removeAll(profileScope: id) }
    }

    /// Returns whether IPTV credentials and Jellyfin checkpoints were verified absent.
    private static func eraseStores(profileID id: String, keychain: Keychain, continueWatchingFileManager: FileManager) -> Bool {
        // Watch state: Continue Watching (with its progress ledger, removals and collection
        // origins), watched marks, library, collections.
        ContinueWatchingStore.eraseProfile(id, fileManager: continueWatchingFileManager)
        WatchedStore.eraseProfile(id)
        LibraryStore.eraseProfile(id)
        CollectionsStore.eraseProfile(id)
        TVHomeCatalogOrder.eraseProfileSnapshot(id)
        LargePayloadStore.remove(key: id, directory: LocalCollectionsExportFile.storageDirectoryName)
        CalendarManualFollowStore.clear(profileID: id)
        // Sources and their credentials, including the profile PIN.
        let iptvErased = IPTVSourceStore.removeProfile(id)
        BuiltInUsenetStore.removeProfile(id)
        ProfileAccountLogins.remove(for: id)
        removeKeychainItems(profileID: id, keychain: keychain)
        PlexCredentialStore.forgetCachedValues()
        AISubtitleKeyStore.forgetCachedValues(profileScope: id)
        ProviderCredentialStore.forgetRetiredCredentials(profileScope: id)
        MdbListKeychainTokenStorage.forgetCachedValues(profileScope: id)
        // Media servers' synced libraries and indexes, stream memory.
        RemoteLibraryStore.clearAll(for: id)
        removePayloads(profileID: id)
        // Keep the saved server IDs until their Jellyfin checkpoints are verified absent.
        guard removeJellyfinSyncCheckpoints(profileID: id) else { return false }
        ProfileSettings.eraseProfile(id)
        return iptvErased
    }

    /// Retries pending owners independently. Busy owners are scheduled on drain,
    /// and an unsuccessful inventory leaves the retirement pending.
    static func sweepRetiredProfiles(keychain: Keychain = .system,
                                     payloadKeys: (String) -> Set<String>? = LargePayloadStore.keysIfReadable,
                                     settingsDomain: (String) -> [String: Any]? = ProfileDataEraser.settingsDomain,
                                     continueWatchingFileManager: FileManager = .default,
                                     subtitleCache: AISubtitleTranslationCache = .shared) async {
        for id in ProfileRetirement.pendingSweep() {
            guard !Task.isCancelled else { return }
            await sweep(id, keychain: keychain, payloadKeys: payloadKeys, settingsDomain: settingsDomain,
                        continueWatchingFileManager: continueWatchingFileManager, subtitleCache: subtitleCache)
        }
    }

    private static func scheduleSweep(_ id: String) {
        Task.detached(priority: .utility) { await sweep(id) }
    }

    private static func sweep(_ id: String, keychain: Keychain = .system,
                              payloadKeys: (String) -> Set<String>? = LargePayloadStore.keysIfReadable,
                              settingsDomain: (String) -> [String: Any]? = ProfileDataEraser.settingsDomain,
                              continueWatchingFileManager: FileManager = .default,
                              subtitleCache: AISubtitleTranslationCache = .shared) async {
        guard !Task.isCancelled, ProfileRetirement.beginSweep(id, whenDrained: { scheduleSweep(id) }) else { return }
        defer { ProfileRetirement.endSweep(id) }

        let sourcesErased = eraseStores(profileID: id, keychain: keychain, continueWatchingFileManager: continueWatchingFileManager)
        guard ownedKeychainItems(profileID: id, keychain: keychain)?.isEmpty == true,
              await subtitleCache.removeAll(profileScope: id),
              !Task.isCancelled, sourcesErased,
              ContinueWatchingStore.isProfileErased(id, fileManager: continueWatchingFileManager),
              ownedPayloads(profileID: id, keys: payloadKeys)?.isEmpty == true,
              !CollectionsStore.hasLegacyPreferences(for: id),
              settingsDomain(id)?.isEmpty == true else { return }
        ProfileRetirement.markSwept(id)
    }

    /// The profile's settings suite as stored (`ProfileSettings` keeps it under the suite prefix).
    static func settingsDomain(_ id: String) -> [String: Any]? {
        let preferences = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Preferences")
        return settingsDomain(id, preferencesDirectory: preferences)
    }

    static func settingsDomain(_ id: String, preferencesDirectory: URL) -> [String: Any]? {
        let name = "nuvio.tv.profile.settings.\(id)"
        if let domain = UserDefaults.standard.persistentDomain(forName: name) { return domain }
        let url = preferencesDirectory.appendingPathComponent("\(name).plist")
        do {
            _ = try FileManager.default.attributesOfItem(atPath: url.path)
            // A backing file that UserDefaults couldn't provide is not an empty domain.
            return nil
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return [:]
        } catch {
            return nil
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

    /// The profile's files in `profilePayloadDirectories`; nil when a folder couldn't be listed.
    static func ownedPayloads(
        profileID id: String,
        keys: (String) -> Set<String>? = LargePayloadStore.keysIfReadable
    ) -> [(directory: String, key: String)]? {
        var owned: [(directory: String, key: String)] = []
        for directory in profilePayloadDirectories {
            guard let stored = keys(directory) else { return nil }
            let matching: Set<String>
            switch directory {
            case HomeCatalogPayloadStore.directoryName:
                matching = stored.intersection([HomeCatalogPayloadStore.ownedKey(for: id)])
            case TVHomeCatalogOrder.snapshotDirectoryName:
                matching = stored.intersection([TVHomeCatalogOrder.snapshotStorageKey(for: id)])
            case LocalCollectionsExportFile.storageDirectoryName:
                matching = stored.intersection([id])
            default:
                matching = stored.filter { payloadKey($0, belongsTo: id) }
            }
            owned += matching.map { (directory: directory, key: $0) }
        }
        return owned
    }

    /// Device-local credentials, Newznab configuration and the profile PIN.
    /// Returns nil when a service couldn't be listed.
    static func ownedKeychainItems(profileID id: String, keychain: Keychain = .system) -> [(service: String, account: String)]? {
        var owned: [(service: String, account: String)] = []
        for service in profileKeychainServices {
            guard let accounts = keychain.accounts(service) else { return nil }
            owned += accounts.filter { keychainAccount($0, belongsTo: id) }.map { (service: service, account: $0) }
        }
        guard let newznab = keychain.accounts(BuiltInUsenetStore.service),
              let providers = keychain.accounts(ProviderCredentialStore.service),
              let mdbList = keychain.accounts(MdbListKeychainTokenStorage.service),
              let pins = keychain.accounts(ProfilePinStore.service) else { return nil }
        let ownedProviderAccounts = Set(ProviderCredentialStore.keys.map {
            ProviderCredentialStore.account(forKey: $0, profileScope: id)
        })
        owned += providers.filter(ownedProviderAccounts.contains).map { (ProviderCredentialStore.service, $0) }
        let tokens = MdbListKeychainTokenStorage.account(for: id)
        if mdbList.contains(tokens) { owned.append((MdbListKeychainTokenStorage.service, tokens)) }
        let configuration = BuiltInUsenetStore.account(for: id)
        if newznab.contains(configuration) { owned.append((BuiltInUsenetStore.service, configuration)) }
        owned += pins.filter { $0 == id }.map { (ProfilePinStore.service, $0) }
        return owned
    }

    /// Deletes the profile's files in `profilePayloadDirectories`. Returns how many were deleted;
    /// what a failed listing hides is found by the launch sweep, which stays pending meanwhile.
    @discardableResult
    static func removePayloads(profileID id: String) -> Int {
        guard !id.isEmpty, id != Profile.mainID else { return 0 }
        let owned = ownedPayloads(profileID: id) ?? []
        for item in owned {
            LargePayloadStore.remove(key: item.key, directory: item.directory)
        }
        return owned.count
    }

    /// An interrupted Jellyfin sync keeps its checkpoint and listing pages under a hash of the
    /// profile and server, so they are found through the profile's saved servers.
    private static func removeJellyfinSyncCheckpoints(profileID id: String) -> Bool {
        guard let settings = settingsDomain(id) else { return false }
        guard let stored = settings[SettingsKey.jellyfinServers] else { return true }
        guard let data = stored as? Data,
              let servers = try? JSONDecoder().decode([JellyfinServerConfig].self, from: data) else { return false }
        for server in servers {
            guard JellyfinSyncCheckpoints.remove(profileID: id, serverID: server.id, includeLegacyPages: false) else { return false }
        }
        return true
    }

    /// The Keychain operations the eraser needs, so tests can run it against an in-memory keychain.
    struct Keychain {
        /// The accounts of every device-only generic password of a service: empty when it has
        /// none, nil when the listing failed.
        var accounts: (_ service: String) -> [String]?
        /// Deletes one item; returns whether it is gone (deleted, or already absent).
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
                let status = SecItemCopyMatching(query as CFDictionary, &result)
                if status == errSecItemNotFound { return [] }
                guard status == errSecSuccess, let items = result as? [[String: Any]] else { return nil }
                return items.compactMap { $0[kSecAttrAccount as String] as? String }
            },
            delete: { service, account in
                let item: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: service,
                    kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
                    kSecAttrAccount as String: account,
                ]
                let status = SecItemDelete(item as CFDictionary)
                return status == errSecSuccess || status == errSecItemNotFound
            }
        )
    }

    /// Deletes inventoried device-local items belonging to the profile, even if the
    /// corresponding server or provider setting is gone. Failed deletes remain for the sweep.
    @discardableResult
    static func removeKeychainItems(profileID id: String, keychain: Keychain = .system) -> Int {
        guard !id.isEmpty, id != Profile.mainID else { return 0 }
        return (ownedKeychainItems(profileID: id, keychain: keychain) ?? [])
            .filter { keychain.delete($0.service, $0.account) }
            .count
    }
}
