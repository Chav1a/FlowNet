import Foundation
import XCTest
@testable import NuvioTV

// Fork (FlowNet TV): profile ids are reused ("1", "2", …), so a deleted profile's Newznab
// indexers and API keys must not pass to the next profile created with its id. Other profiles
// keep theirs. Modelled on upstream's IPTVProfileCleanupTests.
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
                       "a reused id must not inherit the indexers", file: file, line: line)
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: kept).indexers.map(\.apiKey), ["kept-key"],
                       file: file, line: line)
    }

    func testDeletingAProfileTakesItsIndexersAlong() throws {
        // Read once, so the cache holds it too.
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: removed).indexers.count, 1)
        try ProfileManager(baseDir: directory.path).deleteProfile(id: removed)
        assertRemovedProfileIsEmptyAndKeptOneIntact()
    }

    func testAProfileRemovedBySyncTakesItsIndexersAlong() throws {
        // Deleted on another device: the next sync replaces the list without it.
        try ProfileManager(baseDir: directory.path).replaceProfiles([Profile(id: kept, name: "B")])
        assertRemovedProfileIsEmptyAndKeptOneIntact()
    }
}
