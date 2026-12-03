import Foundation
import XCTest
@testable import NuvioTV

// Deleting a profile retires its Usenet settings and credentials without affecting siblings.
final class BuiltInUsenetProfileCleanupTests: XCTestCase {
    final class Box: @unchecked Sendable {
        let lock = NSLock()
        var items: [String: Data] = [:]
    }

    private final class IPTVMemory: IPTVSourceStorage {
        func read(profileID: String) throws -> Data? { nil }
        func write(_ value: Data, profileID: String) throws {}
        func remove(profileID: String) throws {}
    }

    private var box: Box!
    private var savedStorage: BuiltInUsenetStore.Storage!
    private var savedIPTVStorage: (any IPTVSourceStorage)!
    private var savedPendingRemovals: IPTVPendingSourceRemovals!
    private var pendingDefaultsName = ""
    private var removed = ""
    private var kept = ""
    private var directory: URL!
    private var previousActive: String?

    override func setUpWithError() throws {
        try super.setUpWithError()
        box = Box()
        let box = box!
        savedStorage = BuiltInUsenetStore.storage
        // The test runner's simulator can't write to Keychain; memory stands in for it.
        BuiltInUsenetStore.storage = BuiltInUsenetStore.Storage(
            read: { scope in box.lock.lock(); defer { box.lock.unlock() }; return box.items[scope] },
            write: { data, scope in box.lock.lock(); box.items[scope] = data; box.lock.unlock(); return true },
            delete: { scope in box.lock.lock(); box.items[scope] = nil; box.lock.unlock() })
        // Deleting a profile also clears its IPTV sources: keep that away from the real stores.
        savedIPTVStorage = IPTVSourceStore.defaultStorage
        IPTVSourceStore.defaultStorage = IPTVMemory()
        savedPendingRemovals = IPTVSourceStore.pendingRemovals
        pendingDefaultsName = "usenet-pending-\(UUID().uuidString)"
        IPTVSourceStore.pendingRemovals = IPTVPendingSourceRemovals(defaults: UserDefaults(suiteName: pendingDefaultsName)!)
        removed = "usenet-removed-\(UUID().uuidString)"
        kept = "usenet-kept-\(UUID().uuidString)"
        previousActive = UserDefaults.standard.string(forKey: "nuvio.active_profile_id")
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("usenet-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        ProfileRetirement.useStorageForTesting(directory.appendingPathComponent("retired-profiles.json"))
        // Written before the manager starts, so no stored profiles are migrated or touched.
        let profiles = [Profile(id: removed, name: "A"), Profile(id: kept, name: "B")]
        try JSONEncoder().encode(profiles.map(StoredProfile.init(from:)))
            .write(to: directory.appendingPathComponent("nuvio-profiles.json"))
        try BuiltInUsenetStore.save(configuration("removed-key"), profileScope: removed)
        try BuiltInUsenetStore.save(configuration("kept-key"), profileScope: kept)
    }

    override func tearDown() {
        BuiltInUsenetStore.storage = savedStorage
        IPTVSourceStore.defaultStorage = savedIPTVStorage
        IPTVSourceStore.pendingRemovals = savedPendingRemovals
        UserDefaults.standard.removePersistentDomain(forName: pendingDefaultsName)
        ProfileRetirement.useStorageForTesting(nil)
        try? FileManager.default.removeItem(at: directory)
        UserDefaults.standard.set(previousActive, forKey: "nuvio.active_profile_id")
        for id in [removed, kept] {
            UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)")
        }
        super.tearDown()
    }

    private func configuration(_ key: String) -> BuiltInUsenetConfiguration {
        var config = BuiltInUsenetConfiguration()
        config.indexers = [UsenetIndexer(id: "i", name: "Indexer", apiUrl: "https://indexer.test", apiKey: key, apiPath: "/api")]
        return config
    }

    private func assertRemovedProfileIsEmptyAndKeptOneIntact(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertNil(box.items[removed], "the Keychain item goes", file: file, line: line)
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: removed).indexers, [],
                       "the retired profile must not retain its indexers", file: file, line: line)
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: kept).indexers.map(\.apiKey), ["kept-key"],
                       file: file, line: line)
    }

    func testDeletingAProfileTakesItsIndexersAlong() throws {
        // Read once, so the cache holds it too.
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: removed).indexers.count, 1)
        try ProfileManager(baseDir: directory.path).deleteProfile(id: removed)
        assertRemovedProfileIsEmptyAndKeptOneIntact()
    }

    func testStalePhonePageAndUsenetEditorCannotRecreateRetiredConfiguration() async throws {
        let page = BuiltInUsenetPhoneBackend.live(profileScope: removed)
        var settings = PhoneSearchSettings(of: page.load())
        settings.maxSizeGb = 15
        let server = UsenetSavedServer(name: "Sibling", host: "news.example", port: 563, useSSL: true,
                                      username: "", connections: 2)
        XCTAssertTrue(UsenetSettings.upsert(server, password: nil, profileID: kept))
        BuiltInUsenetStore.setPriority(3, forServerID: server.id, profileID: kept)

        try ProfileManager(baseDir: directory.path).deleteProfile(id: removed)

        let reply = await BuiltInUsenetPhoneAPI.handle(method: "POST", path: "/api/settings",
                                                       body: try JSONEncoder().encode(settings), backend: page)
        XCTAssertEqual(reply.status, 400)
        XCTAssertFalse(UsenetSettings.upsert(server, password: nil, profileID: removed))
        XCTAssertFalse(UsenetSettings.remove(server.id, profileID: removed))
        XCTAssertFalse(UsenetCredentialStore.save("late", forServerID: server.id, profileScope: removed))
        BuiltInUsenetStore.setPriority(5, forServerID: server.id, profileID: removed)
        UsenetSettings.setProfile(.balanced, profileID: removed)
        UsenetSettings.setPrefersOwnServers(true, profileID: removed)
        UsenetSettings.setSpeedLimitMbps(100, profileID: removed)
        UsenetSettings.setDiskReadAhead(false, profileID: removed)
        UsenetSettings.setDiskReadAheadSizeMB(4096, profileID: removed)

        let retiredStore = ProfileSettings.store(for: removed)
        for key in [UsenetSettings.serversKey, BuiltInUsenetStore.prioritiesKey, UsenetSettings.profileKey,
                    UsenetSettings.preferOwnServersKey, UsenetSettings.speedLimitKey,
                    UsenetSettings.diskReadAheadKey, UsenetSettings.diskReadAheadSizeKey] {
            XCTAssertNil(retiredStore.object(forKey: key), key)
        }
        XCTAssertEqual(UsenetSettings.servers(store: ProfileSettings.store(for: kept)), [server])
        XCTAssertEqual(BuiltInUsenetStore.priority(forServerID: server.id, store: ProfileSettings.store(for: kept)), 3)
        assertRemovedProfileIsEmptyAndKeptOneIntact()
    }

    func testNewznabSaveDrainsBeforeSweepAndFailedDeletionStaysPending() async {
        let entered = expectation(description: "Newznab Keychain write began")
        let release = DispatchSemaphore(value: 0)
        defer { release.signal() }
        let owner = removed
        let sibling = kept
        let box = box!
        let storage = BuiltInUsenetStore.storage
        BuiltInUsenetStore.storage = .init(
            read: storage.read,
            write: { data, scope in
                entered.fulfill()
                guard release.wait(timeout: .now() + 10) == .success else { return false }
                return storage.write(data, scope)
            },
            delete: { _ in } // Simulate a failed delete in the store and its compensation.
        )
        let config = configuration("late-key")
        let save = Task.detached { (try? BuiltInUsenetStore.save(config, profileScope: owner)) != nil }
        await fulfillment(of: [entered], timeout: 5)

        var allowDelete = false
        let keychain = ProfileDataEraser.Keychain(
            accounts: { service in
                guard service == BuiltInUsenetStore.service else { return [] }
                return box.lock.withLock { box.items.keys.map { BuiltInUsenetStore.account(for: $0) } }
            },
            delete: { service, account in
                guard service == BuiltInUsenetStore.service,
                      account == BuiltInUsenetStore.account(for: owner), allowDelete else { return false }
                return box.lock.withLock { box.items.removeValue(forKey: owner) != nil }
            }
        )
        ProfileDataEraser.erase(profileID: owner, keychain: keychain, scheduleAfterDrain: { _ in })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        XCTAssertNotNil(box.lock.withLock { box.items[owner] })
        XCTAssertFalse(ProfileRetirement.markSwept(owner))

        save.cancel()
        release.signal()
        let saved = await save.value
        XCTAssertFalse(saved)
        let lateBytes = box.lock.withLock { box.items[owner] }
        let lateConfig = lateBytes.flatMap { try? JSONDecoder().decode(BuiltInUsenetConfiguration.self, from: $0) }
        XCTAssertEqual(lateConfig?.indexers.map(\.apiKey), ["late-key"])

        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        allowDelete = true
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertNotNil(box.lock.withLock { box.items[sibling] })
        assertRemovedProfileIsEmptyAndKeptOneIntact()
    }

}
