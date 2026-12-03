import Foundation
import XCTest
@testable import NuvioTV

final class ProviderCredentialStoreTests: XCTestCase {
    private var store: UserDefaults!
    private var suiteName: String!
    private var profileScope: String!
    private var keychain: MemoryProviderCredentialKeychain!
    private var registryDirectory: URL?

    override func setUp() {
        super.setUp()
        suiteName = "ProviderCredentialStoreTests.\(UUID().uuidString)"
        store = UserDefaults(suiteName: suiteName)
        profileScope = "provider-\(UUID().uuidString)"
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
        if let registryDirectory {
            ProfileRetirement.useStorageForTesting(nil)
            try? FileManager.default.removeItem(at: registryDirectory)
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

    private func isolateRetirementRegistry() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        registryDirectory = directory
        let registry = directory.appendingPathComponent("retired-profiles.json")
        ProfileRetirement.useStorageForTesting(registry)
        return registry
    }

    func testReadMigrationDrainsAndFailedProviderCleanupCanBeRetried() async throws {
        _ = try isolateRetirementRegistry()
        let savedIPTVStorage = IPTVSourceStore.defaultStorage
        IPTVSourceStore.defaultStorage = EmptyIPTVSourceStorage()
        defer { IPTVSourceStore.defaultStorage = savedIPTVStorage }
        let scope = profileScope!
        let sibling = scope + "-sibling"
        let keychain = self.keychain!
        let settings = ProfileSettings.store(for: scope)
        let key = SettingsKey.tmdbApiKey
        let writing = expectation(description: "legacy migration reached Keychain write")
        let drained = expectation(description: "credential writer released admission")
        let release = DispatchSemaphore(value: 0)
        defer { release.signal() }
        keychain.put("sibling-key", for: key, profileScope: sibling)
        keychain.put("unrelated", for: "unknown-key", profileScope: scope)
        settings.set("legacy-key", forKey: key)
        keychain.beforeWrite = {
            writing.fulfill()
            return release.wait(timeout: .now() + 10) == .success
        }
        let migration = Task.detached {
            ProviderCredentialStore.string(forKey: key, in: settings, profileScope: scope, keychain: keychain)
        }
        await fulfillment(of: [writing], timeout: 5)

        XCTAssertTrue(ProfileRetirement.retire(scope))
        let enteredSweep = ProfileRetirement.beginSweep(scope, whenDrained: { drained.fulfill() })
        XCTAssertFalse(enteredSweep)
        if enteredSweep { ProfileRetirement.endSweep(scope) }
        XCTAssertFalse(ProviderCredentialStore.set("too-late", forKey: key, in: settings,
                                                   profileScope: scope, keychain: keychain))
        release.signal()
        let result = await migration.value
        XCTAssertNil(result)
        await fulfillment(of: [drained], timeout: 5)
        XCTAssertEqual(keychain.value(for: key, profileScope: scope), "legacy-key")

        let inventory = ProfileDataEraser.Keychain(
            accounts: { service in keychain.accounts(service: service) },
            delete: { service, account in keychain.delete(service: service, account: account) }
        )
        keychain.failDeletes = true
        await ProfileDataEraser.sweepRetiredProfiles(keychain: inventory, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [scope])
        XCTAssertEqual(keychain.value(for: key, profileScope: scope), "legacy-key")

        keychain.failDeletes = false
        keychain.failProviderInventory = true
        await ProfileDataEraser.sweepRetiredProfiles(keychain: inventory, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [scope])
        keychain.failProviderInventory = false
        await ProfileDataEraser.sweepRetiredProfiles(keychain: inventory, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertNil(keychain.value(for: key, profileScope: scope))
        XCTAssertEqual(keychain.value(for: key, profileScope: sibling), "sibling-key")
        XCTAssertEqual(keychain.value(for: "unknown-key", profileScope: scope), "unrelated")

        XCTAssertNil(ProfileSettings.knownCredentialScope(for: settings), "the old suite has been detached")
        settings.set("stale-mirror", forKey: key)
        defer { settings.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(scope)") }
        XCTAssertNil(ProviderCredentialStore.string(forKey: key, in: settings, profileScope: nil, keychain: keychain))
        XCTAssertFalse(ProviderCredentialStore.set("stale", forKey: key, in: settings, profileScope: nil, keychain: keychain))
        XCTAssertNil(keychain.value(for: key, profileScope: "default"))
    }

    func testUnavailableRetirementAuthorityRejectsDirectWritesAndLegacyMigration() throws {
        let registry = try isolateRetirementRegistry()
        try Data("invalid".utf8).write(to: registry)
        let key = SettingsKey.seekrApiKey
        store.set("legacy-credential", forKey: key)

        XCTAssertFalse(ProviderCredentialStore.set("new", forKey: key, in: store,
                                                   profileScope: profileScope, keychain: keychain))
        XCTAssertNil(credential(key))
        XCTAssertEqual(keychain.readCount, 0)
        XCTAssertEqual(store.string(forKey: key), "legacy-credential")
        XCTAssertNil(keychain.value(for: key, profileScope: profileScope))
    }

}

private final class MemoryProviderCredentialKeychain: ProviderCredentialKeychain, @unchecked Sendable {
    private var entries: [String: String] = [:]
    var readCount = 0
    var failReads = false
    var failWrites = false
    var failDeletes = false
    var failProviderInventory = false
    var beforeWrite: (() -> Bool)?

    func accounts(service: String) -> [String]? {
        guard service == ProviderCredentialStore.service else { return [] }
        guard !failProviderInventory else { return nil }
        let prefix = service + "|"
        return entries.keys.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }

    func read(service: String, account: String) -> ProviderCredentialKeychainRead {
        readCount += 1
        guard !failReads else { return .failed }
        guard let value = entries[entry(service: service, account: account)] else { return .missing }
        return .value(value)
    }

    func write(_ value: String, service: String, account: String) -> Bool {
        guard !failWrites, beforeWrite?() != false else { return false }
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
