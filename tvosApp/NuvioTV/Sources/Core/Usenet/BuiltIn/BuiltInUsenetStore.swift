import Foundation
import Security

// Fork addition (Chav1a/NuvioTVOS): where built-in Usenet keeps its settings. Like official
// NuvioTV's UsenetSourceSettings (encrypted, per profile), the configuration lives in this Apple
// TV's Keychain under its profile, since it holds the indexer API keys. This item never leaves the
// device (`ThisDeviceOnly`); in a Nuvio Account with iCloud Settings Sync on, `NewznabCloudSync`
// keeps a separate iCloud Keychain copy. Provider priorities are kept beside the servers of
// Settings → Usenet, by server id, in the profile's settings.

extension Notification.Name {
    static let builtInUsenetChanged = Notification.Name("nuvio.fork.builtinUsenet.changed")
}

enum BuiltInUsenetStore {
    /// Where the configuration is kept, per profile scope: Keychain in the app. Unit tests swap in
    /// memory, because the test runner's simulator can't write to Keychain.
    struct Storage {
        var read: (String) -> Data?
        var write: (Data, String) -> Bool
        var delete: (String) -> Void

        static let keychain = Storage(read: BuiltInUsenetStore.read, write: BuiltInUsenetStore.write,
                                      delete: { SecItemDelete(BuiltInUsenetStore.query($0) as CFDictionary) })
    }

    /// Fork (FlowNet TV): `builtInUsenetChanged` says which profile changed, and whether iCloud did it.
    static let changedProfileScopeKey = "profileScope"
    static let changedFromCloudKey = "fromCloud"

    static let service = "com.nuvio.tv.fork.builtinUsenet"
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: BuiltInUsenetConfiguration] = [:]
    /// Fork (FlowNet TV): forgets what was read from the Keychain, after Local Account items moved.
    static func forgetCachedValues() {
        lock.lock(); cache.removeAll(); lock.unlock()
    }
    nonisolated(unsafe) static var storage = Storage.keychain {
        didSet { forgetCachedValues() }
    }

    static func configuration(profileScope: String = ProfileSettings.activeProfileScope) -> BuiltInUsenetConfiguration {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[profileScope] { return cached }
        let value = storage.read(profileScope).flatMap { try? JSONDecoder().decode(BuiltInUsenetConfiguration.self, from: $0) }
            ?? BuiltInUsenetConfiguration()
        cache[profileScope] = value
        return value
    }

    /// Validates, normalizes (priority order) and saves; throws the first validation message.
    /// [fromCloud]: restored by `NewznabCloudSync`, so not a local change to send back.
    static func save(_ value: BuiltInUsenetConfiguration, profileScope: String = ProfileSettings.activeProfileScope,
                     fromCloud: Bool = false) throws {
        try value.validate()
        let normalized = value.normalized()
        let data = try JSONEncoder().encode(normalized)
        let saved = ProfileRetirement.commit(owner: profileScope) {
            let written = lock.withLock {
                guard storage.write(data, profileScope) else { return false }
                cache[profileScope] = normalized
                return true
            }
            if written {
                NotificationCenter.default.post(name: .builtInUsenetChanged, object: nil, userInfo: [
                    changedProfileScopeKey: profileScope, changedFromCloudKey: fromCloud
                ])
            }
            return written
        } undo: {
            removeProfile(profileScope)
        }
        guard saved else { throw BuiltInUsenetError.invalid("Could not save the Usenet sources") }
    }

    static func removeProfile(_ profileScope: String) {
        lock.lock()
        cache.removeValue(forKey: profileScope)
        storage.delete(profileScope)
        lock.unlock()
    }

    // MARK: Provider priorities

    static let prioritiesKey = "nuvio.tv.fork.builtinUsenet.serverPriorities"

    /// A server's priority, 1 (highest) to 5; 1 when never set.
    static func priority(forServerID id: String, store: UserDefaults = ProfileSettings.current) -> Int {
        let value = (store.dictionary(forKey: prioritiesKey) as? [String: Int])?[id] ?? 1
        return builtInUsenetPriorities.contains(value) ? value : 1
    }

    static func setPriority(_ priority: Int, forServerID id: String, profileID: String?) {
        let saved = ProfileRetirement.commit(owner: profileID ?? "default") {
            let store = ProfileSettings.store(for: profileID)
            var all = (store.dictionary(forKey: prioritiesKey) as? [String: Int]) ?? [:]
            all[id] = min(max(priority, builtInUsenetPriorities.lowerBound), builtInUsenetPriorities.upperBound)
            store.set(all, forKey: prioritiesKey)
            return true
        } undo: {}
        if saved { NotificationCenter.default.post(name: .usenetServersChanged, object: nil) }
    }

    /// [servers] by priority, keeping the saved order within a priority. The engine fails over in
    /// this order; equal priorities are not load balanced (see FORK.md).
    static func ordered(_ servers: [UsenetSavedServer], store: UserDefaults = ProfileSettings.current) -> [UsenetSavedServer] {
        BuiltInSort.stable(servers) { priority(forServerID: $0.id, store: store) < priority(forServerID: $1.id, store: store) }
    }

    // MARK: Keychain

    static func account(for scope: String) -> String { "configuration.\(scope)" }

    private static func query(_ scope: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account(for: scope)]
    }

    private static func read(_ scope: String) -> Data? {
        var query = query(scope)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    private static func write(_ data: Data, _ scope: String) -> Bool {
        var add = query(scope)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecValueData as String] = data
        let status = SecItemAdd(add as CFDictionary, nil)
        if status == errSecDuplicateItem {
            return SecItemUpdate(query(scope) as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecSuccess
        }
        return status == errSecSuccess
    }
}
