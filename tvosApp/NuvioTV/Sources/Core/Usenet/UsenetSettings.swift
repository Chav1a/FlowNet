import Foundation
import Security

/// A Usenet provider saved in Settings. The password lives in Keychain
/// (`UsenetCredentialStore`), never in UserDefaults or exports.
struct UsenetSavedServer: Codable, Identifiable, Equatable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    var host: String
    var port: Int
    var useSSL: Bool
    var username: String
    var connections: Int
    var isEnabled: Bool = true

    var displayName: String { name.isEmpty ? host : name }

    func config(password: String) -> UsenetServerConfig {
        UsenetServerConfig(
            host: host,
            port: port,
            useSSL: useSSL,
            username: username.isEmpty ? nil : username,
            password: password.isEmpty ? nil : password,
            maxConnections: connections
        )
    }
}

enum UsenetSettings {
    static let serversKey = "nuvio.tv.settings.integrations.usenetServers"
    static let profileKey = "nuvio.tv.settings.integrations.usenetProfile"
    static let preferOwnServersKey = "nuvio.tv.settings.integrations.usenetPreferOwnServers"
    static let speedLimitKey = "nuvio.tv.settings.integrations.usenetSpeedLimit"
    /// Speed cap choices in Mbit/s; 0 means no cap.
    static let speedLimitOptions = [0, 200, 100, 50, 25]

    static func speedLimitMbps(store: UserDefaults = ProfileSettings.current) -> Int {
        let value = store.integer(forKey: speedLimitKey)
        return speedLimitOptions.contains(value) ? value : 0
    }

    static func setSpeedLimitMbps(_ value: Int, profileID: String?) {
        set(speedLimitOptions.contains(value) ? value : 0, forKey: speedLimitKey, profileID: profileID)
    }

    static func servers(store: UserDefaults = ProfileSettings.current) -> [UsenetSavedServer] {
        guard let data = store.data(forKey: serversKey),
              let servers = try? JSONDecoder().decode([UsenetSavedServer].self, from: data) else { return [] }
        return servers
    }

    @discardableResult
    static func upsert(_ server: UsenetSavedServer, password: String?, profileID: String?) -> Bool {
        let owner = profileID ?? "default"
        let saved = ProfileRetirement.commit(owner: owner) {
            let store = ProfileSettings.store(for: profileID)
            var all = servers(store: store)
            if let index = all.firstIndex(where: { $0.id == server.id }) {
                all[index] = server
            } else {
                all.append(server)
            }
            guard let data = try? JSONEncoder().encode(all) else { return false }
            if let password, !UsenetCredentialStore.write(password, forServerID: server.id, profileScope: owner) {
                return false
            }
            store.set(data, forKey: serversKey)
            return true
        } undo: {
            if password != nil { _ = UsenetCredentialStore.delete(forServerID: server.id, profileScope: owner) }
        }
        if saved { NotificationCenter.default.post(name: .usenetServersChanged, object: nil) }
        return saved
    }

    @discardableResult
    static func remove(_ id: String, profileID: String?) -> Bool {
        let owner = profileID ?? "default"
        let saved = ProfileRetirement.commit(owner: owner) {
            let store = ProfileSettings.store(for: profileID)
            let remaining = servers(store: store).filter { $0.id != id }
            guard let data = try? JSONEncoder().encode(remaining),
                  UsenetCredentialStore.delete(forServerID: id, profileScope: owner) else { return false }
            store.set(data, forKey: serversKey)
            return true
        } undo: {}
        if saved { NotificationCenter.default.post(name: .usenetServersChanged, object: nil) }
        return saved
    }

    /// The enabled servers from Settings, in their saved order.
    static func configuredServers(store: UserDefaults = ProfileSettings.current) -> [UsenetServerConfig] {
        // Fork (Chav1a/NuvioTVOS): provider priorities, 1 first; saved order within a priority. See FORK.md.
        let owner = ProfileSettings.credentialScope(for: store)
        return BuiltInUsenetStore.ordered(servers(store: store), store: store).filter(\.isEnabled).map {
            $0.config(password: UsenetCredentialStore.password(forServerID: $0.id, profileScope: owner))
        }
    }

    static func profile(store: UserDefaults = ProfileSettings.current) -> UsenetMemoryProfile {
        store.string(forKey: profileKey).flatMap(UsenetMemoryProfile.init(rawValue:)) ?? .balanced
    }

    static func setProfile(_ profile: UsenetMemoryProfile, profileID: String?) {
        set(profile.rawValue, forKey: profileKey, profileID: profileID)
    }

    /// Read Ahead on Disk: on by default; off keeps the read-ahead in memory only (the
    /// performance profile's size).
    static let diskReadAheadKey = "nuvio.tv.settings.integrations.usenetDiskReadAhead"
    static let diskReadAheadSizeKey = "nuvio.tv.settings.integrations.usenetDiskReadAheadSize"
    /// How much of the disk a stream may use, in MB: most of it for reading ahead, the rest
    /// for what was played. The choices, or any size in the range typed in.
    static let diskReadAheadSizeOptions = [512, 1024, 2048, 4096, 8192]
    static let diskReadAheadSizeRangeMB = 256...65_536
    static let defaultDiskReadAheadSizeMB = 1024

    static func diskReadAhead(store: UserDefaults = ProfileSettings.current) -> Bool {
        store.object(forKey: diskReadAheadKey) == nil ? true : store.bool(forKey: diskReadAheadKey)
    }

    static func setDiskReadAhead(_ value: Bool, profileID: String?) {
        set(value, forKey: diskReadAheadKey, profileID: profileID)
    }

    static func diskReadAheadSizeMB(store: UserDefaults = ProfileSettings.current) -> Int {
        let value = store.integer(forKey: diskReadAheadSizeKey)
        return diskReadAheadSizeRangeMB.contains(value) ? value : defaultDiskReadAheadSizeMB
    }

    static func setDiskReadAheadSizeMB(_ value: Int, profileID: String?) {
        let size = diskReadAheadSizeRangeMB.contains(value) ? value : defaultDiskReadAheadSizeMB
        set(size, forKey: diskReadAheadSizeKey, profileID: profileID)
    }

    /// A size typed in GB ("3", "2.5", "2,5") in MB, within the range; nil when it isn't a number.
    static func diskReadAheadSizeMB(typedGB text: String) -> Int? {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "GB", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespaces)
        guard let gigabytes = Double(cleaned), gigabytes.isFinite, gigabytes > 0 else { return nil }
        let megabytes = Int((gigabytes * 1024).rounded())
        return min(max(megabytes, diskReadAheadSizeRangeMB.lowerBound), diskReadAheadSizeRangeMB.upperBound)
    }

    /// A size in MB as GB for the field ("2.5").
    static func diskReadAheadGBText(_ megabytes: Int) -> String {
        let gigabytes = Double(megabytes) / 1024
        let rounded = (gigabytes * 100).rounded() / 100
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
    }

    /// The disk a stream may use, nil with Read Ahead on Disk off.
    static func diskReadAheadBytes(store: UserDefaults = ProfileSettings.current) -> Int64? {
        diskReadAhead(store: store) ? Int64(diskReadAheadSizeMB(store: store)) << 20 : nil
    }

    /// When on, your own servers are used even if the add-on sends its own.
    static func prefersOwnServers(store: UserDefaults = ProfileSettings.current) -> Bool {
        store.bool(forKey: preferOwnServersKey)
    }

    static func setPrefersOwnServers(_ value: Bool, profileID: String?) {
        set(value, forKey: preferOwnServersKey, profileID: profileID)
    }

    private static func set(_ value: Any, forKey key: String, profileID: String?) {
        ProfileRetirement.commit(owner: profileID ?? "default") {
            ProfileSettings.store(for: profileID).set(value, forKey: key)
            return true
        } undo: {}
    }

    /// Servers for a stream: the add-on's (unless you prefer your own), then
    /// yours as the fallback for articles the first ones are missing.
    static func servers(for spec: UsenetStreamSpec, store: UserDefaults = ProfileSettings.current) -> [UsenetServerConfig] {
        let own = configuredServers(store: store)
        if prefersOwnServers(store: store), !own.isEmpty { return own }
        var result = spec.servers
        for server in own where !result.contains(where: { $0.host == server.host && $0.username == server.username }) {
            result.append(server)
        }
        return result
    }
}

extension Notification.Name {
    static let usenetServersChanged = Notification.Name("nuvio.usenet.serversChanged")
}

/// Device-local Usenet passwords, one per server per profile (same pattern as
/// `SMBCredentialStore`).
enum UsenetCredentialStore {
    /// Fork (FlowNet TV): read by `ProfileDataEraser` to remove a deleted profile's items.
    static let service = "com.nuvio.tv.usenet"

    static func password(forServerID id: String, profileScope: String = ProfileSettings.activeProfileScope) -> String {
        var query = keychainQuery(id, profileScope)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    @discardableResult
    static func save(_ password: String, forServerID id: String, profileScope: String = ProfileSettings.activeProfileScope) -> Bool {
        ProfileRetirement.commit(owner: profileScope) {
            write(password, forServerID: id, profileScope: profileScope)
        } undo: {
            _ = delete(forServerID: id, profileScope: profileScope)
        }
    }

    // The server-list update also uses these operations inside its own admission.
    fileprivate static func write(_ password: String, forServerID id: String, profileScope: String) -> Bool {
        guard !password.isEmpty else { return delete(forServerID: id, profileScope: profileScope) }
        let data = Data(password.utf8)
        var add = keychainQuery(id, profileScope)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecValueData as String] = data
        let status = SecItemAdd(add as CFDictionary, nil)
        if status == errSecDuplicateItem {
            return SecItemUpdate(keychainQuery(id, profileScope) as CFDictionary,
                                 [kSecValueData as String: data] as CFDictionary) == errSecSuccess
        }
        return status == errSecSuccess
    }

    fileprivate static func delete(forServerID id: String, profileScope: String) -> Bool {
        let status = SecItemDelete(keychainQuery(id, profileScope) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    private static func keychainQuery(_ id: String, _ profileScope: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "\(id).\(profileScope)",
        ]
    }
}
