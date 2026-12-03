import Foundation
import Security

/// One Plex Media Server added to the active profile. Servers come from the
/// signed-in account (plex.tv resources), never from a typed URL, so the base
/// URL here is just the last address that answered and is re-resolved on every
/// connect. Tokens live in `PlexCredentialStore`.
struct PlexServerConfig: Codable, Identifiable, Equatable {
    /// The server's machine identifier.
    let id: String
    var displayName: String
    /// Last reachable base URL, used when plex.tv can't be reached.
    var baseURLString: String
    var isOwned: Bool
    var selectedLibraryIDs: [String]
    var lastSyncDate: Date?
    var lastSyncTitleCount: Int?
    var syncAutomatically: Bool
    /// When watch state was last read from the server (Unix seconds).
    var watchStateReadAt: Int64?
    /// Each synced library's change marker at its last sync.
    var libraryChangeMarkers: [String: String]?
    /// When a sync last started, whether or not it finished. Automatic syncs
    /// count from here too, so a sync that fails waits the usual interval
    /// instead of running again on the next stream list.
    var lastSyncAttemptDate: Date?
    /// Libraries too large to sync (past what was left of the server's
    /// `PlexClient.syncItemLimit`) by id, with the item count the server reported, or 0 when it
    /// didn't say. A stream list asks the server about its title instead.
    var oversizedLibraries: [String: Int]?

    init(
        id: String,
        displayName: String,
        baseURLString: String = "",
        isOwned: Bool = true,
        selectedLibraryIDs: [String] = [],
        lastSyncDate: Date? = nil,
        lastSyncTitleCount: Int? = nil,
        syncAutomatically: Bool = true
    ) {
        self.id = id
        self.displayName = displayName
        self.baseURLString = baseURLString
        self.isOwned = isOwned
        self.selectedLibraryIDs = selectedLibraryIDs
        self.lastSyncDate = lastSyncDate
        self.lastSyncTitleCount = lastSyncTitleCount
        self.syncAutomatically = syncAutomatically
    }

    var baseURL: URL? {
        baseURLString.isEmpty ? nil : URL(string: baseURLString)
    }
}

/// The Plex account and servers in the active profile's preferences.
@MainActor
final class PlexServerStore: ObservableObject {
    /// A profile/account identity captured before network work begins.
    struct Operation: Equatable, Sendable {
        let profileID: String
        fileprivate let profileGeneration: UInt64
        fileprivate let accountGeneration: UInt64
    }

    static let shared = PlexServerStore()
    static let changedNotification = Notification.Name("nuvio.tv.plex.servers.changed")

    @Published private(set) var servers: [PlexServerConfig] = []
    @Published private(set) var accountName: String?
    private var loadedProfileID: String?
    private var accountGeneration: UInt64 = 0
    private var discoveryGeneration: UInt64 = 0

    private init() { reload() }

    var isSignedIn: Bool {
        guard let owner = ProfileSettings.activeProfileID else { return false }
        return !PlexCredentialStore.accountToken(profileScope: owner).isEmpty
    }

    func operation(for profileID: String) -> Operation? {
        guard ProfileSettings.activeProfileID == profileID, !ProfileRetirement.isRetired(profileID) else { return nil }
        return Operation(profileID: profileID, profileGeneration: ProfileContextGeneration.generation,
                         accountGeneration: accountGeneration)
    }

    func isCurrent(_ operation: Operation) -> Bool {
        self.operation(for: operation.profileID) == operation && !Task.isCancelled
    }

    func beginAccountChange(profileID: String) -> Operation? {
        guard operation(for: profileID) != nil, !Task.isCancelled else { return nil }
        accountGeneration &+= 1
        return operation(for: profileID)
    }

    func beginDiscovery(for operation: Operation) -> UInt64? {
        guard isCurrent(operation) else { return nil }
        discoveryGeneration &+= 1
        return discoveryGeneration
    }

    func isCurrentDiscovery(_ generation: UInt64, for operation: Operation) -> Bool {
        isCurrent(operation) && discoveryGeneration == generation
    }

    func reload() {
        if let profileID = ProfileSettings.activeProfileID, operation(for: profileID) != nil {
            let suite = ProfileSettings.store(for: profileID)
            if suite !== UserDefaults.standard {
                publish(from: suite, profileID: profileID)
                return
            }
        }
        loadedProfileID = nil
        servers = []
        accountName = nil
    }

    func server(id: String) -> PlexServerConfig? {
        guard let loadedProfileID, loadedProfileID == ProfileSettings.activeProfileID else { return nil }
        return servers.first { $0.id == id }
    }

    /// Store an authenticated account. Plex Home changes also discard the old user's per-server tokens.
    func setAccount(name: String, token: String, ownerToken: Bool, operation: Operation) -> Operation? {
        guard isCurrent(operation), !token.isEmpty else { return nil }
        // Invalidate work that started while authentication was in flight.
        guard let committed = beginAccountChange(profileID: operation.profileID) else { return nil }
        let profileID = committed.profileID
        guard write(for: committed, { suite in
            guard var servers = Self.loadServers(from: suite) else { return false }
            if !ownerToken {
                for index in servers.indices {
                    let id = servers[index].id
                    guard PlexCredentialStore.remove(forServerID: id, profileScope: profileID) else { return false }
                    servers[index].watchStateReadAt = nil
                    servers[index].libraryChangeMarkers = nil
                    servers[index].lastSyncDate = nil
                    servers[index].lastSyncAttemptDate = nil
                    servers[index].oversizedLibraries = nil
                }
            }
            guard let data = try? JSONEncoder().encode(servers),
                  PlexCredentialStore.saveAccountToken(token, profileScope: profileID) else { return false }
            if ownerToken, !PlexCredentialStore.saveOwnerToken(token, profileScope: profileID) { return false }
            suite.set(name, forKey: SettingsKey.plexAccountName)
            suite.set(data, forKey: SettingsKey.plexServers)
            return true
        }) else { return nil }
        return committed
    }

    /// Discovery refreshes names and tokens without replacing current server settings.
    func merge(_ resources: [PlexResource], operation: Operation, discovery: UInt64) -> Bool {
        guard isCurrentDiscovery(discovery, for: operation) else { return false }
        return update(for: operation, beforeSave: {
            for resource in resources {
                if let token = resource.accessToken, !token.isEmpty,
                   !PlexCredentialStore.save(token, forServerID: resource.clientIdentifier, profileScope: operation.profileID) {
                    return false
                }
            }
            return true
        }) { servers in
            for resource in resources {
                if let index = servers.firstIndex(where: { $0.id == resource.clientIdentifier }) {
                    servers[index].displayName = resource.name
                    servers[index].isOwned = resource.isOwned
                } else {
                    servers.append(PlexServerConfig(id: resource.clientIdentifier, displayName: resource.name, isOwned: resource.isOwned))
                }
            }
            return true
        }
    }

    func updateServer(
        _ id: String, operation: Operation, _ change: (inout PlexServerConfig) -> Bool
    ) -> Bool {
        update(for: operation) { servers in
            guard let index = servers.firstIndex(where: { $0.id == id }) else { return false }
            return change(&servers[index])
        }
    }

    func remove(_ server: PlexServerConfig, operation: Operation) -> Bool {
        guard isCurrent(operation) else { return false }
        discoveryGeneration &+= 1
        return update(for: operation, beforeSave: {
            PlexCredentialStore.remove(forServerID: server.id, profileScope: operation.profileID)
        }) { servers in
            guard let index = servers.firstIndex(of: server) else { return false }
            servers.remove(at: index)
            return true
        }
    }

    func signOut(operation: Operation) -> Bool {
        guard isCurrent(operation),
              let operation = beginAccountChange(profileID: operation.profileID) else { return false }
        return write(for: operation) { suite in
            guard let servers = Self.loadServers(from: suite) else { return false }
            // Keep server identifiers if a credential deletion needs retrying.
            for server in servers {
                guard PlexCredentialStore.remove(forServerID: server.id, profileScope: operation.profileID) else { return false }
            }
            guard PlexCredentialStore.removeOwnerToken(profileScope: operation.profileID),
                  PlexCredentialStore.removeAccountToken(profileScope: operation.profileID) else { return false }
            suite.removeObject(forKey: SettingsKey.plexAccountName)
            suite.removeObject(forKey: SettingsKey.plexServers)
            return true
        }
    }

    private func update(
        for operation: Operation, beforeSave: () -> Bool = { true },
        _ change: (inout [PlexServerConfig]) -> Bool
    ) -> Bool {
        write(for: operation) { suite in
            guard var servers = Self.loadServers(from: suite), change(&servers),
                  let data = try? JSONEncoder().encode(servers), beforeSave() else { return false }
            suite.set(data, forKey: SettingsKey.plexServers)
            return true
        }
    }

    private func write(for operation: Operation, _ mutation: (UserDefaults) -> Bool) -> Bool {
        guard isCurrent(operation) else { return false }
        var saved = false
        let admitted = ProfileSettings.commitPreferences(for: operation.profileID) { suite in
            saved = mutation(suite)
        }
        guard admitted, saved, isCurrent(operation) else { return false }
        reload()
        NotificationCenter.default.post(name: Self.changedNotification, object: nil)
        return true
    }

    private func publish(from suite: UserDefaults, profileID: String) {
        loadedProfileID = profileID
        servers = Self.loadServers(from: suite) ?? []
        accountName = suite.string(forKey: SettingsKey.plexAccountName)
    }

    private static func loadServers(from suite: UserDefaults) -> [PlexServerConfig]? {
        guard let stored = suite.object(forKey: SettingsKey.plexServers) else { return [] }
        guard let data = stored as? Data else { return nil }
        return try? JSONDecoder().decode([PlexServerConfig].self, from: data)
    }
}

/// Device-local Plex tokens per profile, kept in Keychain like Jellyfin's and
/// never included in profile copies, sync payloads, or bug reports.
enum PlexCredentialStore {
    /// Fork (FlowNet TV): read by `ProfileDataEraser` to remove a deleted profile's items.
    static let service = "com.nuvio.tv.plex"
    private static let accountKey = "account"
    private static let lock = NSLock()
    private static var cachedValues: [String: String] = [:]
    private static var missingAccounts: Set<String> = []

    /// Fork (FlowNet TV): forgets what was read from the Keychain, after Local Account items moved.
    static func forgetCachedValues() {
        lock.lock(); cachedValues.removeAll(); missingAccounts.removeAll(); lock.unlock()
    }

    static func accountToken(profileScope: String = ProfileSettings.activeProfileScope) -> String {
        guard !ProfileRetirement.isRetired(profileScope) else { return "" }
        return read(account: "\(accountKey).\(profileScope)") ?? ""
    }

    @discardableResult
    static func saveAccountToken(_ token: String, profileScope: String = ProfileSettings.activeProfileScope) -> Bool {
        write(token, owner: profileScope, account: "\(accountKey).\(profileScope)")
    }

    @discardableResult
    static func removeAccountToken(profileScope: String = ProfileSettings.activeProfileScope) -> Bool {
        delete(account: "\(accountKey).\(profileScope)")
    }

    /// The token from sign-in itself, needed to switch between Plex Home
    /// users. Falls back to the account token for sign-ins made before Plex
    /// Home support.
    static func ownerToken(profileScope: String = ProfileSettings.activeProfileScope) -> String {
        guard !ProfileRetirement.isRetired(profileScope) else { return "" }
        if let token = read(account: "owner.\(profileScope)"), !token.isEmpty { return token }
        return accountToken(profileScope: profileScope)
    }

    @discardableResult
    static func saveOwnerToken(_ token: String, profileScope: String = ProfileSettings.activeProfileScope) -> Bool {
        write(token, owner: profileScope, account: "owner.\(profileScope)")
    }

    @discardableResult
    static func removeOwnerToken(profileScope: String = ProfileSettings.activeProfileScope) -> Bool {
        delete(account: "owner.\(profileScope)")
    }

    /// The server's own token, falling back to the account token (the same
    /// value for servers the account owns).
    static func token(forServerID serverID: String, profileScope: String = ProfileSettings.activeProfileScope) -> String {
        guard !ProfileRetirement.isRetired(profileScope) else { return "" }
        if let token = read(account: "server.\(serverID).\(profileScope)"), !token.isEmpty {
            return token
        }
        return accountToken(profileScope: profileScope)
    }

    @discardableResult
    static func save(_ token: String, forServerID serverID: String, profileScope: String = ProfileSettings.activeProfileScope) -> Bool {
        write(token, owner: profileScope, account: "server.\(serverID).\(profileScope)")
    }

    @discardableResult
    static func remove(forServerID serverID: String, profileScope: String = ProfileSettings.activeProfileScope) -> Bool {
        delete(account: "server.\(serverID).\(profileScope)")
    }

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    private static func read(account: String) -> String? {
        if let cached = lock.withLock({ () -> String?? in
            if let value = cachedValues[account] { return .some(value) }
            if missingAccounts.contains(account) { return .some(nil) }
            return nil
        }) {
            return cached
        }
        var request = query(account)
        request[kSecReturnData as String] = kCFBooleanTrue
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound {
            lock.withLock {
                cachedValues.removeValue(forKey: account)
                missingAccounts.insert(account)
            }
            return nil
        }
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else { return nil }
        lock.withLock {
            cachedValues[account] = value
            missingAccounts.remove(account)
        }
        return value
    }

    private static func write(_ value: String, owner: String, account: String) -> Bool {
        ProfileRetirement.commit(owner: owner) {
            persist(value, account: account)
        } undo: {
            _ = delete(account: account)
        }
    }

    private static func persist(_ value: String, account: String) -> Bool {
        guard !value.isEmpty else {
            return delete(account: account)
        }
        let data = Data(value.utf8)
        var add = query(account)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecValueData as String] = data
        let status = SecItemAdd(add as CFDictionary, nil)
        let succeeded: Bool
        if status == errSecDuplicateItem {
            succeeded = SecItemUpdate(query(account) as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecSuccess
        } else {
            succeeded = status == errSecSuccess
        }
        if succeeded {
            lock.withLock {
                cachedValues[account] = value
                missingAccounts.remove(account)
            }
        }
        return succeeded
    }

    private static func delete(account: String) -> Bool {
        let status = SecItemDelete(query(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { return false }
        lock.withLock {
            cachedValues.removeValue(forKey: account)
            missingAccounts.insert(account)
        }
        return true
    }
}
