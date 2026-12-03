import Foundation
import Security

enum ProviderCredentialKeychainRead {
    case value(String)
    case missing
    case failed
}

protocol ProviderCredentialKeychain: AnyObject {
    func read(service: String, account: String) -> ProviderCredentialKeychainRead
    func write(_ value: String, service: String, account: String) -> Bool
    func delete(service: String, account: String) -> Bool
}

final class SystemProviderCredentialKeychain: ProviderCredentialKeychain {
    static let shared = SystemProviderCredentialKeychain()
    private init() {}

    func read(service: String, account: String) -> ProviderCredentialKeychainRead {
        var query = Self.query(service: service, account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return .missing }
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return .failed
        }
        return .value(value)
    }

    func write(_ value: String, service: String, account: String) -> Bool {
        let data = Data(value.utf8)
        let query = Self.query(service: service, account: account)
        let updateStatus = SecItemUpdate(
            query as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            if addStatus == errSecSuccess { return true }
            if addStatus != errSecDuplicateItem { return false }
            let retryStatus = SecItemUpdate(
                query as CFDictionary,
                [kSecValueData as String: data] as CFDictionary
            )
            return retryStatus == errSecSuccess
        }
        return updateStatus == errSecSuccess
    }

    func delete(service: String, account: String) -> Bool {
        let status = SecItemDelete(Self.query(service: service, account: account) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    private static func query(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
    }
}

/// Profile-scoped storage for provider API keys and device tokens. UserDefaults
/// is read only as a migration source; new credentials are written only after
/// Keychain confirms that the value is durable.
enum ProviderCredentialStore {
    static let service = "tv.nuvio.provider-credentials.v1"
    static let changedNotification = Notification.Name("nuvio.tv.providerCredentials.changed")
    private static let lock = NSRecursiveLock()
    private static let standardDefaults = UserDefaults.standard
    private static let cacheLimit = 128
    private static var cachedValues: [String: String] = [:]
    private static var missingAccounts: Set<String> = []
    private static var inProgressAccounts: Set<String> = []

    /// Fork (FlowNet TV): forgets what was read from the Keychain, after Local Account items moved.
    static func forgetCachedValues() {
        lock.lock(); cachedValues.removeAll(); missingAccounts.removeAll(); lock.unlock()
    }
    static let keys: Set<String> = [
        SettingsKey.tmdbApiKey,
        SettingsKey.mdbListApiKey,
        SettingsKey.debridApiKey,
        SettingsKey.torboxAccessToken,
        SettingsKey.premiumizeAccessToken,
        SettingsKey.realDebridAccessToken,
        SettingsKey.seekrApiKey
    ]

    static func string(
        forKey key: String,
        in store: UserDefaults = ProfileSettings.current,
        profileScope: String? = nil
    ) -> String? {
        string(forKey: key, in: store, profileScope: profileScope, keychain: SystemProviderCredentialKeychain.shared)
    }

    static func string(
        forKey key: String,
        in store: UserDefaults,
        profileScope: String?,
        keychain: ProviderCredentialKeychain
    ) -> String? {
        guard keys.contains(key) else { return store.string(forKey: key) }
        guard let scope = profileScope ?? ProfileSettings.knownCredentialScope(for: store) else { return nil }
        // A legacy read can migrate a mirror, retry deletion or update the credential cache.
        var value: String?
        let kept = ProfileRetirement.commit(owner: scope) {
            value = readCredential(forKey: key, in: store, profileScope: scope, keychain: keychain)
            return true
        } undo: {}
        return kept ? value : nil
    }

    private static func readCredential(
        forKey key: String, in store: UserDefaults, profileScope: String, keychain: ProviderCredentialKeychain
    ) -> String? {
        lock.lock()
        defer { lock.unlock() }
        let account = account(forKey: key, profileScope: profileScope)
        let missingKey = missingCacheKey(account: account, keychain: keychain)
        if inProgressAccounts.contains(account) { return cachedValues[account] }
        inProgressAccounts.insert(account)
        defer { inProgressAccounts.remove(account) }
        let isPrimaryProfile = ProfileSettings.isPrimaryCredentialScope(profileScope)
        let deletionMarker = pendingDeletionMarker(for: account)
        let clearMarker = explicitClearMarker(for: account)
        if standardDefaults.bool(forKey: clearMarker) {
            cachedValues.removeValue(forKey: account)
            if standardDefaults.bool(forKey: deletionMarker) {
                if keychain.delete(service: service, account: account) {
                    removeDefaultsValue(forKey: deletionMarker, from: standardDefaults)
                    removeLegacyMirrors(forKey: key, in: store, isPrimaryProfile: isPrimaryProfile)
                }
            } else {
                removeLegacyMirrors(forKey: key, in: store, isPrimaryProfile: isPrimaryProfile)
            }
            return nil
        }
        if standardDefaults.bool(forKey: deletionMarker) {
            cachedValues.removeValue(forKey: account)
            if keychain.delete(service: service, account: account) {
                removeDefaultsValue(forKey: deletionMarker, from: standardDefaults)
                removeLegacyMirrors(forKey: key, in: store, isPrimaryProfile: isPrimaryProfile)
            }
            return nil
        }
        if let cachedValue = cachedValues[account] {
            removeLegacyMirrors(forKey: key, in: store, isPrimaryProfile: isPrimaryProfile)
            return cachedValue
        }
        let legacyValue = store.string(forKey: key)
            ?? ((isPrimaryProfile && store !== standardDefaults)
                ? standardDefaults.string(forKey: key)
                : nil)
        if legacyValue == nil && missingAccounts.contains(missingKey) {
            return nil
        }
        switch keychain.read(service: service, account: account) {
        case .value(let value):
            cacheValue(value, for: account)
            missingAccounts.remove(missingKey)
            removeLegacyMirrors(forKey: key, in: store, isPrimaryProfile: isPrimaryProfile)
            return value
        case .missing:
            guard let legacyValue, !legacyValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                cacheMissing(missingKey)
                return nil
            }
            if keychain.write(legacyValue, service: service, account: account),
               case .value(let persistedValue) = keychain.read(service: service, account: account),
               persistedValue == legacyValue {
                cacheValue(persistedValue, for: account)
                missingAccounts.remove(missingKey)
                removeLegacyMirrors(forKey: key, in: store, isPrimaryProfile: isPrimaryProfile)
            }
            return legacyValue
        case .failed:
            cachedValues.removeValue(forKey: account)
            missingAccounts.remove(missingKey)
            // Keep the legacy value readable if Keychain is temporarily
            // unavailable. It is never rewritten to defaults.
            return legacyValue
        }
    }

    static func keychainReadIsAvailable(
        forKey key: String,
        in store: UserDefaults,
        profileScope: String? = nil,
        keychain: ProviderCredentialKeychain = SystemProviderCredentialKeychain.shared
    ) -> Bool {
        guard keys.contains(key) else { return true }
        guard let scope = profileScope ?? ProfileSettings.knownCredentialScope(for: store),
              !ProfileRetirement.isRetired(scope) else { return false }
        lock.lock()
        defer { lock.unlock() }
        let account = account(forKey: key, profileScope: scope)
        if standardDefaults.bool(forKey: explicitClearMarker(for: account))
            || standardDefaults.bool(forKey: pendingDeletionMarker(for: account)) {
            return true
        }
        if case .failed = keychain.read(service: service, account: account) { return false }
        return true
    }

    @discardableResult
    static func set(
        _ value: String?,
        forKey key: String,
        in store: UserDefaults = ProfileSettings.current,
        profileScope: String? = nil
    ) -> Bool {
        set(
            value,
            forKey: key,
            in: store,
            profileScope: profileScope,
            keychain: SystemProviderCredentialKeychain.shared,
            notifyChange: true
        )
    }

    @discardableResult
    static func set(
        _ value: String?,
        forKey key: String,
        in store: UserDefaults,
        profileScope: String?,
        keychain: ProviderCredentialKeychain,
        notifyChange: Bool = true
    ) -> Bool {
        guard keys.contains(key),
              let scope = profileScope ?? ProfileSettings.knownCredentialScope(for: store) else { return false }
        return ProfileRetirement.commit(owner: scope) {
            setCredential(value, forKey: key, in: store, profileScope: scope, keychain: keychain, notifyChange: notifyChange)
        } undo: {}
    }

    private static func setCredential(
        _ value: String?, forKey key: String, in store: UserDefaults, profileScope: String,
        keychain: ProviderCredentialKeychain, notifyChange: Bool
    ) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let account = account(forKey: key, profileScope: profileScope)
        let missingKey = missingCacheKey(account: account, keychain: keychain)
        guard !inProgressAccounts.contains(account) else { return false }
        inProgressAccounts.insert(account)
        defer { inProgressAccounts.remove(account) }
        let isPrimaryProfile = ProfileSettings.isPrimaryCredentialScope(profileScope)
        let deletionMarker = pendingDeletionMarker(for: account)
        let clearMarker = explicitClearMarker(for: account)
        let previousValue: String? = {
            if case .value(let value) = keychain.read(service: service, account: account) { return value }
            return nil
        }()
        let hadLegacyValue = store.object(forKey: key) != nil
            || (isPrimaryProfile && store !== standardDefaults && standardDefaults.object(forKey: key) != nil)
        if let value, !value.isEmpty {
            guard keychain.write(value, service: service, account: account),
                  case .value(let persistedValue) = keychain.read(service: service, account: account),
                  persistedValue == value else { return false }
            cacheValue(value, for: account)
            missingAccounts.remove(missingKey)
            removeDefaultsValue(forKey: deletionMarker, from: standardDefaults)
            removeDefaultsValue(forKey: clearMarker, from: standardDefaults)
        } else {
            cachedValues.removeValue(forKey: account)
            missingAccounts.remove(missingKey)
            setFlagIfNeeded(clearMarker)
            setFlagIfNeeded(deletionMarker)
            guard keychain.delete(service: service, account: account) else {
                // A non-secret tombstone blocks reads if a profile ID is reused
                // before Keychain becomes available to finish the deletion.
                return false
            }
            cacheMissing(missingKey)
            removeDefaultsValue(forKey: deletionMarker, from: standardDefaults)
        }
        removeLegacyMirrors(forKey: key, in: store, isPrimaryProfile: isPrimaryProfile)
        if notifyChange && (previousValue != (value?.isEmpty == true ? nil : value) || hadLegacyValue) {
            notifyChanged()
        }
        return true
    }

    /// Moves all legacy mirrors in this profile's defaults domain into its
    /// Keychain namespace. A failed item remains available for the next launch.
    static func migrateLegacyCredentials(in store: UserDefaults, profileScope: String) {
        for key in keys {
            _ = string(forKey: key, in: store, profileScope: profileScope)
        }
    }

    /// Adopts a credential from an older provider feature only when this
    /// profile has no local or Keychain value yet.
    @discardableResult
    static func adoptLegacyValueIfMissing(
        _ value: String,
        forKey key: String,
        in store: UserDefaults,
        profileScope: String,
        keychain: ProviderCredentialKeychain = SystemProviderCredentialKeychain.shared
    ) -> Bool {
        guard keys.contains(key), !ProfileRetirement.isRetired(profileScope),
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        lock.lock()
        defer { lock.unlock() }
        let account = account(forKey: key, profileScope: profileScope)
        guard !standardDefaults.bool(forKey: explicitClearMarker(for: account)) else { return false }
        switch keychain.read(service: service, account: account) {
        case .value, .failed:
            return false
        case .missing:
            let hasLegacyValue = store.string(forKey: key) != nil
                || (ProfileSettings.isPrimaryCredentialScope(profileScope)
                    && store !== standardDefaults
                    && standardDefaults.string(forKey: key) != nil)
            guard !hasLegacyValue else { return false }
            return set(
                value,
                forKey: key,
                in: store,
                profileScope: profileScope,
                keychain: keychain
            )
        }
    }

    /// Clears a live profile and retains the existing markers for failed Keychain deletes.
    @discardableResult
    static func removeAll(in store: UserDefaults, profileScope: String) -> Bool {
        ProfileRetirement.commit(owner: profileScope) {
            clearCredentials(in: store, profileScope: profileScope)
        } undo: {}
    }

    private static func clearCredentials(in store: UserDefaults, profileScope: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        var succeeded = true
        var changed = false
        for key in keys {
            let account = account(forKey: key, profileScope: profileScope)
            let hadKeychainValue: Bool = {
                if case .value = SystemProviderCredentialKeychain.shared.read(service: service, account: account) {
                    return true
                }
                return false
            }()
            let hadLegacyValue = store.object(forKey: key) != nil
                || (ProfileSettings.isPrimaryCredentialScope(profileScope)
                    && store !== standardDefaults
                    && standardDefaults.object(forKey: key) != nil)
            if setCredential(
                nil,
                forKey: key,
                in: store,
                profileScope: profileScope,
                keychain: SystemProviderCredentialKeychain.shared,
                notifyChange: false
            ) == false {
                // Settings reset still clears the local mirror. The existing marker blocks
                // reads of a Keychain item whose deletion needs to be retried.
                removeDefaultsValue(forKey: key, from: store)
                succeeded = false
            } else if hadKeychainValue || hadLegacyValue {
                changed = true
            }
        }
        if changed { notifyChanged() }
        return succeeded
    }

    /// ProfileDataEraser separately inventories and deletes the device-local Keychain items.
    /// Once admission is closed and drained, only this profile's local bookkeeping is discarded.
    static func forgetRetiredCredentials(profileScope: String) {
        lock.lock()
        defer { lock.unlock() }
        for key in keys {
            let account = account(forKey: key, profileScope: profileScope)
            cachedValues.removeValue(forKey: account)
            missingAccounts = missingAccounts.filter { !$0.hasSuffix("|" + account) }
            removeDefaultsValue(forKey: pendingDeletionMarker(for: account), from: standardDefaults)
            removeDefaultsValue(forKey: explicitClearMarker(for: account), from: standardDefaults)
        }
    }

    static func account(forKey key: String, profileScope: String) -> String {
        "\(profileScope):\(key)"
    }

    private static func pendingDeletionMarker(for account: String) -> String {
        "nuvio.tv.security.providerCredentialDeletionPending.\(account)"
    }

    private static func explicitClearMarker(for account: String) -> String {
        "nuvio.tv.security.providerCredentialExplicitlyCleared.\(account)"
    }

    private static func setFlagIfNeeded(_ key: String) {
        guard !standardDefaults.bool(forKey: key) else { return }
        standardDefaults.set(true, forKey: key)
    }

    private static func removeLegacyMirrors(
        forKey key: String,
        in store: UserDefaults,
        isPrimaryProfile: Bool
    ) {
        removeDefaultsValue(forKey: key, from: store)
        if isPrimaryProfile, store !== standardDefaults {
            removeDefaultsValue(forKey: key, from: standardDefaults)
        }
    }

    private static func removeDefaultsValue(forKey key: String, from store: UserDefaults) {
        guard store.object(forKey: key) != nil else { return }
        store.removeObject(forKey: key)
    }

    private static func missingCacheKey(account: String, keychain: ProviderCredentialKeychain) -> String {
        "\(ObjectIdentifier(keychain))|\(account)"
    }

    private static func cacheMissing(_ key: String) {
        if !missingAccounts.contains(key), missingAccounts.count >= cacheLimit,
           let evicted = missingAccounts.first {
            missingAccounts.remove(evicted)
        }
        missingAccounts.insert(key)
    }

    private static func cacheValue(_ value: String, for account: String) {
        if cachedValues[account] == nil, cachedValues.count >= cacheLimit,
           let evictedAccount = cachedValues.keys.first {
            cachedValues.removeValue(forKey: evictedAccount)
        }
        cachedValues[account] = value
    }

    static func notifyChanged() {
        let post = {
            NotificationCenter.default.post(name: changedNotification, object: nil)
            ProfileSettings.notifySettingsChanged()
        }
        if Thread.isMainThread { post() } else { DispatchQueue.main.async(execute: post) }
    }
}
