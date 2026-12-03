import Foundation
import Security

struct IPTVSource: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable { case m3u, xtream, stalker }
    let id: UUID
    var name: String
    var playlistURL: String
    var kind: Kind
    var username: String?
    var password: String?
    var mac: String?
    var xtreamOutput: IPTVXtreamOutput

    init(id: UUID, name: String, playlistURL: String, kind: Kind = .m3u, username: String? = nil, password: String? = nil, mac: String? = nil, xtreamOutput: IPTVXtreamOutput = .mpegTS) {
        self.id = id; self.name = name; self.playlistURL = playlistURL
        self.kind = kind; self.username = username; self.password = password; self.mac = mac; self.xtreamOutput = xtreamOutput
    }

    private enum CodingKeys: String, CodingKey { case id, name, playlistURL, kind, username, password, mac, xtreamOutput }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        playlistURL = try c.decode(String.self, forKey: .playlistURL)
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .m3u
        username = try c.decodeIfPresent(String.self, forKey: .username)
        password = try c.decodeIfPresent(String.self, forKey: .password)
        mac = try c.decodeIfPresent(String.self, forKey: .mac)
        xtreamOutput = try c.decodeIfPresent(IPTVXtreamOutput.self, forKey: .xtreamOutput) ?? .mpegTS
    }
}

protocol IPTVSourceStorage {
    func read(profileID: String) throws -> Data?
    func write(_ data: Data, profileID: String) throws
    func remove(profileID: String) throws
}

enum IPTVSourceStoreError: Error, Equatable {
    case invalidProfile
    case invalidSource
    case duplicateID
    case writeUnavailable
    case keychain(OSStatus)
}

/// Per-profile source definitions. Playlist URLs can contain credentials, so
/// the entire payload is kept in Keychain rather than preferences or logs.
struct IPTVSourceStore {
    let storage: any IPTVSourceStorage

    /// Where sources are kept unless a store is given another storage (tests swap it).
    static var defaultStorage: any IPTVSourceStorage = IPTVKeychainStorage()

    /// Moved on whenever a profile's sources are removed with the profile, so an
    /// earlier pending save for that profile can't bring them back.
    static let profileGenerations = AccountLoginGenerations()

    init(storage: any IPTVSourceStorage = IPTVSourceStore.defaultStorage) {
        self.storage = storage
    }

    /// Profiles whose sources are still waiting to be deleted (see `removeProfile`).
    /// Kept in preferences for subsequent launches; tests swap it. Preferences
    /// are written asynchronously and do not guarantee crash durability.
    static var pendingRemovals = IPTVPendingSourceRemovals(defaults: .standard)

    func load(profileID: String) throws -> [IPTVSource] {
        guard !profileID.isEmpty else { throw IPTVSourceStoreError.invalidProfile }
        var sources: [IPTVSource] = []
        var failure: Error?
        let kept = ProfileRetirement.commit(owner: profileID) {
            Self.profileGenerations.exclusive {
                if Self.pendingRemovals.contains(profileID) {
                    return Self.removeMarked(profileID, storage: storage)
                }
                do {
                    if let data = try storage.read(profileID: profileID) {
                        sources = try JSONDecoder().decode([IPTVSource].self, from: data)
                    }
                    return true
                } catch {
                    failure = error
                    return false
                }
            }
        } undo: {}
        if let failure { throw failure }
        return kept ? sources : []
    }

    /// The generation to capture before work that saves later (see `save(_:profileID:ifGeneration:)`).
    static func generation(for profileID: String) -> UInt64 {
        profileGenerations.current(for: profileID)
    }

    /// Returns false if the captured generation or the owner's retirement admission is no longer valid.
    @discardableResult
    func save(_ sources: [IPTVSource], profileID: String, ifGeneration generation: UInt64) throws -> Bool {
        let payload = try validated(sources, profileID: profileID)
        return try save(payload, profileID: profileID, generation: generation)
    }

    func save(_ sources: [IPTVSource], profileID: String) throws {
        let payload = try validated(sources, profileID: profileID)
        guard try save(payload, profileID: profileID, generation: nil) else {
            throw IPTVSourceStoreError.writeUnavailable
        }
    }

    private func save(_ payload: Data?, profileID: String, generation: UInt64?) throws -> Bool {
        var failure: Error?
        let saved = ProfileRetirement.commit(owner: profileID) {
            let persist = {
                do { try self.store(payload, profileID: profileID) }
                catch { failure = error }
            }
            if let generation {
                return Self.profileGenerations.commit(generation, for: profileID, persist) && failure == nil
            }
            Self.profileGenerations.exclusive(persist)
            return failure == nil
        } undo: {}
        if let failure { throw failure }
        return saved
    }

    /// Retirement calls this after write admission has closed and drained.
    /// Returns true only when the profile's source item has been verified absent.
    @discardableResult
    static func removeProfile(_ profileID: String) -> Bool {
        guard !profileID.isEmpty else { return false }
        let storage = defaultStorage
        var erased = false
        profileGenerations.invalidate(profileID) {
            pendingRemovals.insert(profileID)
            erased = removeMarked(profileID, storage: storage)
        }
        let settings = ProfileSettings.store(for: profileID)
        guard settings !== UserDefaults.standard else { return false }
        IPTVFavoritesStore.removeAll(from: settings)
        IPTVSelectedSourceStore.remove(from: settings)
        IPTVRecentChannelStore.remove(from: settings)
        IPTVCategoryPreferencesStore.removeAll(defaults: settings)
        return erased
    }

    /// Retries legacy IPTV markers. Permanent retirement uses the verified profile sweep.
    static func retryPendingRemovals(storage: (any IPTVSourceStorage)? = nil) {
        let storage = storage ?? defaultStorage
        for profileID in pendingRemovals.all {
            guard (try? ProfileRetirement.verifyAvailable()) != nil else { return }
            if ProfileRetirement.isRetired(profileID) {
                // Earlier sweeps could clear their record while the IPTV marker was still pending.
                if !ProfileRetirement.pendingSweep().contains(profileID), pendingRemovals.contains(profileID) {
                    ProfileDataEraser.erase(profileID: profileID)
                }
                continue
            }
            ProfileRetirement.commit(owner: profileID) {
                profileGenerations.exclusive {
                    guard pendingRemovals.contains(profileID) else { return true }
                    return removeMarked(profileID, storage: storage)
                }
            } undo: {}
        }
    }

    /// Called with the generations lock held. The production read returns nil only for an absent item.
    private static func removeMarked(_ profileID: String, storage: any IPTVSourceStorage) -> Bool {
        do {
            try storage.remove(profileID: profileID)
            guard try storage.read(profileID: profileID) == nil else { return false }
            pendingRemovals.remove(profileID)
            return true
        } catch {
            print("IPTV sources of a deleted profile couldn't be removed or verified yet; retrying later")
            return false
        }
    }

    /// Writes (or, for no sources, deletes) the profile's sources. Run with the
    /// generations lock held, so a retried deletion can't run in between. A
    /// success replaces whatever was kept for the id, so a deletion still
    /// pending for it is done too.
    private func store(_ payload: Data?, profileID: String) throws {
        if let payload {
            try storage.write(payload, profileID: profileID)
        } else {
            try storage.remove(profileID: profileID)
            guard try storage.read(profileID: profileID) == nil else { throw IPTVSourceStoreError.writeUnavailable }
        }
        Self.pendingRemovals.remove(profileID)
    }

    /// The encoded sources, or nil when there are none; throws for invalid input.
    private func validated(_ sources: [IPTVSource], profileID: String) throws -> Data? {
        guard !profileID.isEmpty else { throw IPTVSourceStoreError.invalidProfile }
        var ids = Set<UUID>()
        for source in sources {
            guard ids.insert(source.id).inserted else { throw IPTVSourceStoreError.duplicateID }
            guard !source.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let url = URL(string: source.playlistURL),
                  let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
                  let host = url.host, !host.isEmpty else { throw IPTVSourceStoreError.invalidSource }
            if source.kind == .xtream {
                guard let username = source.username, !username.isEmpty,
                      let password = source.password, !password.isEmpty,
                      IPTVXtreamClient.apiURL(credentials: IPTVXtreamCredentials(server: url, username: username, password: password), action: nil) != nil else {
                    throw IPTVSourceStoreError.invalidSource
                }
            }
            if source.kind == .stalker {
                guard let mac = source.mac, IPTVStalkerProtocol.normalizedMAC(mac) != nil,
                      IPTVStalkerProtocol.requestURL(portal: url, type: "stb", action: "handshake") != nil else {
                    throw IPTVSourceStoreError.invalidSource
                }
            }
        }
        return sources.isEmpty ? nil : try JSONEncoder().encode(sources)
    }
}

/// The profile ids whose IPTV sources must be deleted but couldn't be yet.
final class IPTVPendingSourceRemovals: @unchecked Sendable {
    static let key = "nuvio.iptv.pending_source_removals"
    private let defaults: UserDefaults
    private let lock = NSLock()

    init(defaults: UserDefaults) { self.defaults = defaults }

    var all: [String] { lock.withLock { ids.sorted() } }
    func contains(_ profileID: String) -> Bool { lock.withLock { ids.contains(profileID) } }
    func insert(_ profileID: String) { update { $0.insert(profileID) } }
    func remove(_ profileID: String) { update { $0.remove(profileID) } }
    func removeAll() { update { $0.removeAll() } }

    private var ids: Set<String> { Set(defaults.stringArray(forKey: Self.key) ?? []) }

    private func update(_ change: (inout Set<String>) -> Void) {
        lock.withLock {
            var current = ids
            let before = current
            change(&current)
            guard current != before else { return }
            if current.isEmpty {
                defaults.removeObject(forKey: Self.key)
            } else {
                defaults.set(current.sorted(), forKey: Self.key)
            }
        }
    }
}

struct IPTVKeychainStorage: IPTVSourceStorage {
    private static let service = "com.nuvio.tv.iptv.sources"

    func read(profileID: String) throws -> Data? {
        var query = baseQuery(profileID: profileID)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw IPTVSourceStoreError.keychain(status) }
        guard let data = result as? Data else { throw IPTVSourceStoreError.keychain(errSecDecode) }
        return data
    }

    func write(_ data: Data, profileID: String) throws {
        let query = baseQuery(profileID: profileID)
        var item = query
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        item[kSecValueData as String] = data
        var status = SecItemAdd(item as CFDictionary, nil)
        if status == errSecDuplicateItem {
            status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        }
        guard status == errSecSuccess else { throw IPTVSourceStoreError.keychain(status) }
    }

    func remove(profileID: String) throws {
        let status = SecItemDelete(baseQuery(profileID: profileID) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw IPTVSourceStoreError.keychain(status) }
    }

    private func baseQuery(profileID: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Self.service,
         kSecAttrAccount as String: profileID,
         kSecAttrSynchronizable as String: false]
    }
}
