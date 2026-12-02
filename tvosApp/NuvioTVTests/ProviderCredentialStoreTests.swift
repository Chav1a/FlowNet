import XCTest
@testable import NuvioTV

final class ProviderCredentialStoreTests: XCTestCase {
    private var store: UserDefaults!
    private var suiteName: String!
    private var profileScope: String!
    private var keychain: MemoryProviderCredentialKeychain!

    override func setUp() {
        super.setUp()
        suiteName = "ProviderCredentialStoreTests.\(UUID().uuidString)"
        store = UserDefaults(suiteName: suiteName)
        profileScope = "ProviderCredentialStoreTests.\(UUID().uuidString)"
        keychain = MemoryProviderCredentialKeychain()
    }

    override func tearDown() {
        store.removePersistentDomain(forName: suiteName)
        for profileID in [profileScope!] {
            UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(profileID)")
            for key in ProviderCredentialStore.keys {
                let account = "\(profileID):\(key)"
                _ = SystemProviderCredentialKeychain.shared.delete(
                    service: ProviderCredentialStore.service,
                    account: account
                )
                UserDefaults.standard.removeObject(forKey: "nuvio.tv.security.providerCredentialDeletionPending.\(account)")
                UserDefaults.standard.removeObject(forKey: "nuvio.tv.security.providerCredentialExplicitlyCleared.\(account)")
            }
        }
        store = nil
        profileScope = nil
        keychain = nil
        super.tearDown()
    }

    private func credential(_ key: String) -> String? {
        ProviderCredentialStore.string(
            forKey: key,
            in: store,
            profileScope: profileScope,
            keychain: keychain
        )
    }

    func testLegacyCredentialMigratesAndRemovesMirrorAfterKeychainWrite() {
        store.set("legacy-tmdb", forKey: SettingsKey.tmdbApiKey)

        XCTAssertEqual(credential(SettingsKey.tmdbApiKey), "legacy-tmdb")
        XCTAssertEqual(keychain.value(for: SettingsKey.tmdbApiKey, profileScope: profileScope), "legacy-tmdb")
        XCTAssertNil(store.object(forKey: SettingsKey.tmdbApiKey))
    }

    func testExistingKeychainCredentialWinsOverLegacyMirror() {
        keychain.put("secure-tmdb", for: SettingsKey.tmdbApiKey, profileScope: profileScope)
        store.set("stale-mirror", forKey: SettingsKey.tmdbApiKey)

        XCTAssertEqual(credential(SettingsKey.tmdbApiKey), "secure-tmdb")
        XCTAssertNil(store.object(forKey: SettingsKey.tmdbApiKey))
    }

    func testFailedMigrationKeepsLegacyCredentialReadable() {
        store.set("legacy-mdb", forKey: SettingsKey.mdbListApiKey)
        keychain.failWrites = true

        XCTAssertEqual(credential(SettingsKey.mdbListApiKey), "legacy-mdb")
        XCTAssertEqual(store.string(forKey: SettingsKey.mdbListApiKey), "legacy-mdb")
        XCTAssertNil(keychain.value(for: SettingsKey.mdbListApiKey, profileScope: profileScope))
    }

    func testFailedUpdateKeepsPreviousDurableCredential() {
        keychain.put("previous", for: SettingsKey.tmdbApiKey, profileScope: profileScope)
        keychain.failWrites = true

        XCTAssertFalse(ProviderCredentialStore.set(
            "replacement",
            forKey: SettingsKey.tmdbApiKey,
            in: store,
            profileScope: profileScope,
            keychain: keychain
        ))
        XCTAssertEqual(credential(SettingsKey.tmdbApiKey), "previous")
        XCTAssertNil(store.object(forKey: SettingsKey.tmdbApiKey))
    }

    func testNewCredentialWritesOnlyToKeychain() {
        XCTAssertTrue(ProviderCredentialStore.set(
            "new-seekr-key",
            forKey: SettingsKey.seekrApiKey,
            in: store,
            profileScope: profileScope,
            keychain: keychain
        ))

        XCTAssertNil(store.object(forKey: SettingsKey.seekrApiKey))
        XCTAssertEqual(credential(SettingsKey.seekrApiKey), "new-seekr-key")
    }

    func testCredentialValuesAreSeparatedByProfileScope() {
        XCTAssertTrue(ProviderCredentialStore.set(
            "profile-one",
            forKey: SettingsKey.tmdbApiKey,
            in: store,
            profileScope: "profile-one",
            keychain: keychain
        ))
        XCTAssertTrue(ProviderCredentialStore.set(
            "profile-two",
            forKey: SettingsKey.tmdbApiKey,
            in: store,
            profileScope: "profile-two",
            keychain: keychain
        ))

        XCTAssertEqual(ProviderCredentialStore.string(forKey: SettingsKey.tmdbApiKey, in: store, profileScope: "profile-one", keychain: keychain), "profile-one")
        XCTAssertEqual(ProviderCredentialStore.string(forKey: SettingsKey.tmdbApiKey, in: store, profileScope: "profile-two", keychain: keychain), "profile-two")
    }

    func testMissingCredentialIsNegativeCachedWithoutCachingTransientFailures() {
        XCTAssertNil(credential(SettingsKey.mdbListApiKey))
        XCTAssertEqual(keychain.readCount, 1)

        // Repeated reads on an unconfigured key avoid extra Keychain IPC.
        XCTAssertNil(credential(SettingsKey.mdbListApiKey))
        XCTAssertEqual(keychain.readCount, 1)

        // Writing a credential clears the negative cache.
        XCTAssertTrue(ProviderCredentialStore.set(
            "mdb-live-key",
            forKey: SettingsKey.mdbListApiKey,
            in: store,
            profileScope: profileScope,
            keychain: keychain
        ))
        XCTAssertEqual(credential(SettingsKey.mdbListApiKey), "mdb-live-key")

        // A transient Keychain read failure must never be negative-cached.
        keychain.failReads = true
        XCTAssertNil(credential(SettingsKey.tmdbApiKey))
        let readsAfterFailure = keychain.readCount
        keychain.failReads = false
        keychain.put("recovered-tmdb", for: SettingsKey.tmdbApiKey, profileScope: profileScope)
        XCTAssertEqual(credential(SettingsKey.tmdbApiKey), "recovered-tmdb")
        XCTAssertEqual(keychain.readCount, readsAfterFailure + 1)
    }
}

private final class MemoryProviderCredentialKeychain: ProviderCredentialKeychain {
    private var entries: [String: String] = [:]
    var readCount = 0
    var failReads = false
    var failWrites = false
    var failDeletes = false

    func read(service: String, account: String) -> ProviderCredentialKeychainRead {
        readCount += 1
        guard !failReads else { return .failed }
        guard let value = entries[entry(service: service, account: account)] else { return .missing }
        return .value(value)
    }

    func write(_ value: String, service: String, account: String) -> Bool {
        guard !failWrites else { return false }
        entries[entry(service: service, account: account)] = value
        return true
    }

    func delete(service: String, account: String) -> Bool {
        guard !failDeletes else { return false }
        entries.removeValue(forKey: entry(service: service, account: account))
        return true
    }

    func put(_ value: String, for key: String, profileScope: String) {
        entries[entry(service: ProviderCredentialStore.service, account: "\(profileScope):\(key)")] = value
    }

    func value(for key: String, profileScope: String) -> String? {
        entries[entry(service: ProviderCredentialStore.service, account: "\(profileScope):\(key)")]
    }

    private func entry(service: String, account: String) -> String {
        "\(service)|\(account)"
    }
}
