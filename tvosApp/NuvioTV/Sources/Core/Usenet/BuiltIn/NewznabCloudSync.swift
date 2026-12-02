import CryptoKit
import Foundation
import Security

/// Fork (FlowNet TV): built-in Usenet's Newznab configuration (indexers with their API keys, the
/// Built-in Usenet switch, search and sorting preferences) restored on another Apple TV or after a
/// reinstall, through iCloud Settings Sync.
///
/// - **Opt-in, Nuvio Account only:** it runs only while iCloud Settings Sync is on and a signed-in
///   Nuvio Account's profile is active (`ICloudSettingsSyncManager.isActive`, `identityProvider`).
///   A Local Account never reads or writes it.
/// - **Secure:** the configuration, API keys included, is one iCloud Keychain item (synchronizable
///   Keychain: end-to-end encrypted by Apple), never the iCloud key-value settings payload.
/// - **Bound to its owner:** the item's account is a hash of the Nuvio account's id and the
///   account's profile number (1–6), so profiles of other accounts, or with the same number under
///   another account, never share it.
/// - **Never erased by an empty start:** a profile that hasn't been edited on this Apple TV never
///   sends its configuration; the first sync of a profile with no indexers takes the cloud's.
///   Otherwise the newer edit wins, deletions included.
@MainActor
enum NewznabCloudSync {
    struct Identity: Equatable, Sendable {
        let accountID: String
        /// The profile's number in the Nuvio account (1–6), the same on every device.
        let profileIndex: Int
        /// The profile's local id, which built-in Usenet's storage uses on this Apple TV.
        let profileScope: String

        var cloudAccount: String {
            let digest = SHA256.hash(data: Data(accountID.utf8)).map { String(format: "%02x", $0) }.joined()
            return "\(digest.prefix(32)).\(profileIndex)"
        }
    }

    struct Envelope: Codable, Equatable {
        var version = 1
        var updatedAt: Double
        var configuration: BuiltInUsenetConfiguration
    }

    enum Outcome: Equatable {
        case unchanged
        case pulled
        case pushed
    }

    /// Who is active; nil, so nothing syncs, while no profile is bound to iCloud (Nuvio Account,
    /// which set it, was removed on 2026-12-02).
    static var identityProvider: () -> Identity? = { nil }
    /// Whether iCloud Settings Sync runs now.
    static var isAllowed: () -> Bool = { ICloudSettingsSyncManager.shared.isActive }
    static var cloud: NewznabCloudStorage = SystemNewznabCloudStorage()

    /// When this profile's configuration was last edited on this Apple TV, and when it last matched
    /// the cloud. Kept in the profile's settings, so they go with its account.
    nonisolated static let localModifiedKey = "flownet.newznab.sync.localModifiedAt"
    nonisolated static let lastSyncedKey = "flownet.newznab.sync.lastSyncedAt"

    private static var observer: NSObjectProtocol?

    /// Records local edits, from Settings and the phone page, and sends them. Restores from iCloud
    /// are not edits.
    static func startObserving() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .builtInUsenetChanged, object: nil, queue: nil) { note in
            guard note.userInfo?[BuiltInUsenetStore.changedFromCloudKey] as? Bool != true,
                  let scope = note.userInfo?[BuiltInUsenetStore.changedProfileScopeKey] as? String else { return }
            ProfileSettings.store(for: scope).set(Date().timeIntervalSince1970, forKey: localModifiedKey)
            Task { @MainActor in syncActiveProfile() }
        }
    }

    /// Syncs the active profile, when allowed.
    @discardableResult
    static func syncActiveProfile() -> Outcome {
        guard isAllowed(), let identity = identityProvider() else { return .unchanged }
        return sync(identity: identity, defaults: ProfileSettings.store(for: identity.profileScope), cloud: cloud)
    }

    @discardableResult
    static func sync(identity: Identity, defaults: UserDefaults, cloud: NewznabCloudStorage) -> Outcome {
        let local = BuiltInUsenetStore.configuration(profileScope: identity.profileScope)
        let localModified = defaults.double(forKey: localModifiedKey)
        let lastSynced = defaults.double(forKey: lastSyncedKey)
        let remote = cloud.read(account: identity.cloudAccount)
            .flatMap { try? JSONDecoder().decode(Envelope.self, from: $0) }

        let localChanged = localModified > lastSynced
        if let remote, remote.updatedAt > lastSynced {
            // The first sync of a profile without indexers never replaces the cloud's.
            let emptyFirstSync = lastSynced == 0 && local.indexers.isEmpty && !remote.configuration.indexers.isEmpty
            if !localChanged || remote.updatedAt >= localModified || emptyFirstSync {
                do {
                    try BuiltInUsenetStore.save(remote.configuration, profileScope: identity.profileScope, fromCloud: true)
                } catch {
                    return .unchanged
                }
                defaults.set(remote.updatedAt, forKey: lastSyncedKey)
                return .pulled
            }
        }
        guard localChanged else { return .unchanged }
        let envelope = Envelope(updatedAt: localModified, configuration: local)
        guard let data = try? JSONEncoder().encode(envelope),
              cloud.write(data, account: identity.cloudAccount) else { return .unchanged }
        defaults.set(localModified, forKey: lastSyncedKey)
        return .pushed
    }
}

/// Where the synced configuration is kept.
protocol NewznabCloudStorage {
    func read(account: String) -> Data?
    func write(_ data: Data, account: String) -> Bool
}

/// iCloud Keychain: one synchronizable generic password per account and profile, readable after
/// the device's first unlock (synchronizable items can't be "this device only").
struct SystemNewznabCloudStorage: NewznabCloudStorage {
    static let service = "flownet.newznab.icloud"

    private func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanTrue as Any
        ]
    }

    func read(account: String) -> Data? {
        var request = query(account)
        request[kSecReturnData as String] = kCFBooleanTrue
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    func write(_ data: Data, account: String) -> Bool {
        let status = SecItemUpdate(query(account) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var add = query(account)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}
