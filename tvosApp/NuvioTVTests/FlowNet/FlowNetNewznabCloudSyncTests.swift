import XCTest
@testable import NuvioTV

/// Fork (FlowNet TV): built-in Usenet's Newznab configuration through iCloud Settings Sync
/// (`NewznabCloudSync`), bound to a Nuvio account and its profile number.
///
/// Simulated storage only: built-in Usenet's Keychain item in memory and iCloud Keychain as a
/// dictionary. That the real synchronizable Keychain item reaches another Apple TV needs a device.
@MainActor
final class FlowNetNewznabCloudSyncTests: XCTestCase {
    private final class Box: @unchecked Sendable {
        let lock = NSLock()
        var items: [String: Data] = [:]
    }

    private final class FakeCloud: NewznabCloudStorage {
        var items: [String: Data] = [:]
        func read(account: String) -> Data? { items[account] }
        func write(_ data: Data, account: String) -> Bool { items[account] = data; return true }
    }

    private var suiteNames: [String] = []
    private var savedStorage: BuiltInUsenetStore.Storage!
    private var savedMode: String?
    private var cloud: FakeCloud!

    override func setUp() {
        super.setUp()
        let box = Box()
        savedStorage = BuiltInUsenetStore.storage
        BuiltInUsenetStore.storage = BuiltInUsenetStore.Storage(
            read: { scope in box.lock.lock(); defer { box.lock.unlock() }; return box.items[scope] },
            write: { data, scope in box.lock.lock(); box.items[scope] = data; box.lock.unlock(); return true },
            delete: { scope in box.lock.lock(); box.items[scope] = nil; box.lock.unlock() })
        cloud = FakeCloud()
        savedMode = UserDefaults.standard.string(forKey: FlowNetAccountMode.key)
    }

    override func tearDown() {
        BuiltInUsenetStore.storage = savedStorage
        suiteNames.forEach(UserDefaults.standard.removePersistentDomain)
        if let savedMode {
            UserDefaults.standard.set(savedMode, forKey: FlowNetAccountMode.key)
        } else {
            UserDefaults.standard.removeObject(forKey: FlowNetAccountMode.key)
        }
        super.tearDown()
    }

    // MARK: - Restoring

    func testAReinstalledOrNewAppleTVGetsTheProfilesIndexersBack() throws {
        let identity = makeIdentity(account: "account-a", profile: 1)
        let firstTV = scratch()
        try save(configured(key: "secret-key"), identity, editedAt: 100, in: firstTV)
        XCTAssertEqual(NewznabCloudSync.sync(identity: identity, defaults: firstTV, cloud: cloud), .pushed)

        // Another Apple TV (or a reinstall): the same account and profile number, nothing set up.
        let other = Identity(accountID: "account-a", profileIndex: 1, profileScope: "other-\(UUID().uuidString)")
        XCTAssertEqual(NewznabCloudSync.sync(identity: other, defaults: scratch(), cloud: cloud), .pulled)
        let restored = BuiltInUsenetStore.configuration(profileScope: other.profileScope)
        XCTAssertEqual(restored.indexers.map(\.name), ["NZBGeek"])
        XCTAssertEqual(restored.indexers.first?.apiKey, "secret-key", "the API key comes back too")
        XCTAssertTrue(restored.enabled)
    }

    func testAnEmptyStartNeverReplacesTheCloudsConfiguration() throws {
        let identity = makeIdentity(account: "account-a", profile: 2)
        let firstTV = scratch()
        try save(configured(key: "kept"), identity, editedAt: 100, in: firstTV)
        XCTAssertEqual(NewznabCloudSync.sync(identity: identity, defaults: firstTV, cloud: cloud), .pushed)

        // A fresh install whose only edit was turning the switch on, before syncing for the first time.
        let fresh = Identity(accountID: "account-a", profileIndex: 2, profileScope: "fresh-\(UUID().uuidString)")
        let freshDefaults = scratch()
        var empty = BuiltInUsenetConfiguration()
        empty.enabled = true
        try save(empty, fresh, editedAt: 200, in: freshDefaults)

        XCTAssertEqual(NewznabCloudSync.sync(identity: fresh, defaults: freshDefaults, cloud: cloud), .pulled)
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: fresh.profileScope).indexers.first?.apiKey, "kept")
    }

    func testAProfileNeverEditedHereSendsNothing() {
        let identity = makeIdentity(account: "account-a", profile: 3)
        XCTAssertEqual(NewznabCloudSync.sync(identity: identity, defaults: scratch(), cloud: cloud), .unchanged)
        XCTAssertTrue(cloud.items.isEmpty)
    }

    func testTheNewerEditWinsAndDeletionsFollow() throws {
        let identity = makeIdentity(account: "account-a", profile: 4)
        let tv = scratch()
        try save(configured(key: "k"), identity, editedAt: 100, in: tv)
        NewznabCloudSync.sync(identity: identity, defaults: tv, cloud: cloud)

        // All indexers removed here, after that sync: the empty configuration is sent.
        try save(BuiltInUsenetConfiguration(), identity, editedAt: 300, in: tv)
        XCTAssertEqual(NewznabCloudSync.sync(identity: identity, defaults: tv, cloud: cloud), .pushed)
        let other = Identity(accountID: "account-a", profileIndex: 4, profileScope: "o-\(UUID().uuidString)")
        let otherDefaults = scratch()
        try save(configured(key: "older"), other, editedAt: 200, in: otherDefaults)
        otherDefaults.set(100, forKey: NewznabCloudSync.lastSyncedKey)
        XCTAssertEqual(NewznabCloudSync.sync(identity: other, defaults: otherDefaults, cloud: cloud), .pulled)
        XCTAssertTrue(BuiltInUsenetStore.configuration(profileScope: other.profileScope).indexers.isEmpty)
    }

    // MARK: - Ownership

    func testOtherAccountsAndProfilesNeverShareAConfiguration() throws {
        let a1 = makeIdentity(account: "account-a", profile: 1)
        let a1Defaults = scratch()
        try save(configured(key: "a-key"), a1, editedAt: 100, in: a1Defaults)
        XCTAssertEqual(NewznabCloudSync.sync(identity: a1, defaults: a1Defaults, cloud: cloud), .pushed)
        // The same profile number under another account, and another profile of the same account.
        let b1 = Identity(accountID: "account-b", profileIndex: 1, profileScope: "b1-\(UUID().uuidString)")
        let a2 = Identity(accountID: "account-a", profileIndex: 2, profileScope: "a2-\(UUID().uuidString)")
        XCTAssertNotEqual(a1.cloudAccount, b1.cloudAccount)
        XCTAssertNotEqual(a1.cloudAccount, a2.cloudAccount)
        XCTAssertEqual(NewznabCloudSync.sync(identity: b1, defaults: scratch(), cloud: cloud), .unchanged)
        XCTAssertEqual(NewznabCloudSync.sync(identity: a2, defaults: scratch(), cloud: cloud), .unchanged)
        XCTAssertTrue(BuiltInUsenetStore.configuration(profileScope: b1.profileScope).indexers.isEmpty)
        // The account id itself is never stored in the clear.
        XCTAssertFalse(a1.cloudAccount.contains("account-a"))
    }

    func testLocalAccountAndAnUnestablishedAccountNeverSync() {
        let saved = (NewznabCloudSync.identityProvider, NewznabCloudSync.isAllowed, NewznabCloudSync.cloud)
        defer { (NewznabCloudSync.identityProvider, NewznabCloudSync.isAllowed, NewznabCloudSync.cloud) = saved }
        let identity = makeIdentity(account: "account-a", profile: 5)
        NewznabCloudSync.identityProvider = { identity }
        NewznabCloudSync.cloud = cloud
        NewznabCloudSync.isAllowed = { ICloudSettingsSyncManager.shared.isActive }

        let enabled = UserDefaults.standard.object(forKey: SettingsKey.iCloudSyncEnabled)
        defer { UserDefaults.standard.set(enabled, forKey: SettingsKey.iCloudSyncEnabled) }
        UserDefaults.standard.set(true, forKey: SettingsKey.iCloudSyncEnabled)
        ProfileSettings.store(for: identity.profileScope).set(100, forKey: NewznabCloudSync.localModifiedKey)
        suiteNames.append("nuvio.tv.profile.settings.\(identity.profileScope)")

        FlowNetAccountMode.current = .local
        XCTAssertEqual(NewznabCloudSync.syncActiveProfile(), .unchanged)
        FlowNetAccountMode.current = nil                 // the welcome screen, or Change Account
        XCTAssertEqual(NewznabCloudSync.syncActiveProfile(), .unchanged)
        XCTAssertTrue(cloud.items.isEmpty)
    }

    // MARK: - Helpers

    private typealias Identity = NewznabCloudSync.Identity

    private func makeIdentity(account: String, profile: Int) -> Identity {
        Identity(accountID: account, profileIndex: profile, profileScope: "scope-\(UUID().uuidString)")
    }

    private func scratch() -> UserDefaults {
        let name = "flownet.tests.newznabSync.\(UUID().uuidString)"
        suiteNames.append(name)
        return UserDefaults(suiteName: name)!
    }

    private func configured(key: String) -> BuiltInUsenetConfiguration {
        var config = BuiltInUsenetConfiguration()
        config.enabled = true
        var indexer = UsenetIndexer()
        indexer.name = "NZBGeek"
        indexer.apiUrl = "https://api.nzbgeek.info"
        indexer.apiKey = key
        config.indexers = [indexer]
        return config
    }

    /// A local edit at [editedAt], as Settings or the phone page saves one.
    private func save(_ config: BuiltInUsenetConfiguration, _ identity: Identity, editedAt: Double,
                      in defaults: UserDefaults) throws {
        try BuiltInUsenetStore.save(config, profileScope: identity.profileScope, fromCloud: true)
        defaults.set(editedAt, forKey: NewznabCloudSync.localModifiedKey)
    }
}
