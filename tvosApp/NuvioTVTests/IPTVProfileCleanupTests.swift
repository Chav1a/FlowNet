import XCTest
import Security
@testable import NuvioTV

/// Keychain stand-in for tests that sweep profiles without IPTV data.
struct EmptyIPTVSourceStorage: IPTVSourceStorage {
    func read(profileID: String) throws -> Data? { nil }
    func write(_ data: Data, profileID: String) throws { throw IPTVSourceStoreError.invalidProfile }
    func remove(profileID: String) throws {}
}

/// IPTV cleanup covers credentials, profile isolation and pending saves.
final class IPTVProfileCleanupTests: XCTestCase {
    private final class MemoryStorage: IPTVSourceStorage, @unchecked Sendable {
        var data: [String: Data] = [:]
        var beforeWrite: (@Sendable () throws -> Void)?
        func read(profileID: String) throws -> Data? { data[profileID] }
        func write(_ value: Data, profileID: String) throws {
            try beforeWrite?()
            data[profileID] = value
        }
        func remove(profileID: String) throws { data.removeValue(forKey: profileID) }
    }

    /// Keychain refusing deletions until `failsRemoval` is cleared.
    private final class FailingRemovalStorage: IPTVSourceStorage {
        var data: [String: Data] = [:]
        var failsRemoval = true
        var failsRead = false
        var leavesItemInPlace = false
        var removalAttempts = 0
        func read(profileID: String) throws -> Data? {
            if failsRead { throw IPTVSourceStoreError.keychain(errSecInteractionNotAllowed) }
            return data[profileID]
        }
        func write(_ value: Data, profileID: String) throws { data[profileID] = value }
        func remove(profileID: String) throws {
            removalAttempts += 1
            if failsRemoval { throw IPTVSourceStoreError.keychain(errSecInteractionNotAllowed) }
            if !leavesItemInPlace { data.removeValue(forKey: profileID) }
        }
    }

    private var savedStorage: (any IPTVSourceStorage)!
    private var backend = MemoryStorage()
    private var removed = ""
    private var kept = ""
    private var directory: URL!
    private var registry: URL!
    private var previousActive: String?
    private var savedPendingRemovals: IPTVPendingSourceRemovals!
    private var pendingDefaultsName = ""
    private var pendingDefaults: UserDefaults!

    override func setUpWithError() throws {
        try super.setUpWithError()
        savedStorage = IPTVSourceStore.defaultStorage
        backend = MemoryStorage()
        IPTVSourceStore.defaultStorage = backend
        savedPendingRemovals = IPTVSourceStore.pendingRemovals
        pendingDefaultsName = "iptv-pending-\(UUID().uuidString)"
        pendingDefaults = UserDefaults(suiteName: pendingDefaultsName)
        IPTVSourceStore.pendingRemovals = IPTVPendingSourceRemovals(defaults: pendingDefaults)
        removed = "iptv-removed-\(UUID().uuidString)"
        kept = "iptv-kept-\(UUID().uuidString)"
        previousActive = UserDefaults.standard.string(forKey: "nuvio.active_profile_id")
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("iptv-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        registry = directory.appendingPathComponent("retired-profiles.json")
        ProfileRetirement.useStorageForTesting(registry)
        // Written before the manager starts, so no stored profiles are migrated or touched.
        let profiles = [Profile(id: removed, name: "A"), Profile(id: kept, name: "B")]
        try JSONEncoder().encode(profiles.map(StoredProfile.init(from:)))
            .write(to: directory.appendingPathComponent("nuvio-profiles.json"))
    }

    override func tearDown() {
        IPTVSourceStore.defaultStorage = savedStorage
        IPTVSourceStore.pendingRemovals = savedPendingRemovals
        pendingDefaults.removePersistentDomain(forName: pendingDefaultsName)
        ProfileRetirement.useStorageForTesting(nil)
        try? FileManager.default.removeItem(at: directory)
        UserDefaults.standard.set(previousActive, forKey: "nuvio.active_profile_id")
        for id in [removed, kept] {
            UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)")
        }
        super.tearDown()
    }

    private func source(_ name: String) -> IPTVSource {
        IPTVSource(id: UUID(), name: name, playlistURL: "https://example.test/\(name)?token=secret")
    }

    /// Both profiles with a source, a favourite and a last channel.
    private func seed() throws -> (removedSource: IPTVSource, keptSource: IPTVSource) {
        let store = IPTVSourceStore()
        let removedSource = source("removed"), keptSource = source("kept")
        try store.save([removedSource], profileID: removed)
        try store.save([keptSource], profileID: kept)
        for (id, src) in [(removed, removedSource), (kept, keptSource)] {
            let key = IPTVFavoritesStore.key(sourceID: src.id, channelID: "channel")
            IPTVFavoritesStore(profileID: id).save([key])
            IPTVRecentChannelStore(profileID: id).save(key)
        }
        return (removedSource, keptSource)
    }

    private func assertRemovedProfileIsEmptyAndKeptOneIntact(_ keptSource: IPTVSource,
                                                             file: StaticString = #filePath, line: UInt = #line) throws {
        let store = IPTVSourceStore()
        XCTAssertEqual(try store.load(profileID: removed), [], "a retired profile must not read its sources", file: file, line: line)
        XCTAssertTrue(IPTVFavoritesStore(profileID: removed).load().isEmpty, file: file, line: line)
        XCTAssertNil(IPTVRecentChannelStore(profileID: removed).load(), file: file, line: line)

        XCTAssertEqual(try store.load(profileID: kept), [keptSource], file: file, line: line)
        XCTAssertEqual(IPTVFavoritesStore(profileID: kept).load().count, 1, file: file, line: line)
        XCTAssertNotNil(IPTVRecentChannelStore(profileID: kept).load(), file: file, line: line)
    }

    func testDeletingAProfileTakesItsIPTVSourcesAlong() throws {
        let (_, keptSource) = try seed()
        let manager = try ProfileManager(baseDir: directory.path)

        try manager.deleteProfile(id: removed)

        XCTAssertNil(backend.data[removed])
        let store = IPTVSourceStore()
        let late = source("late")
        XCTAssertFalse(try store.save([late], profileID: removed, ifGeneration: IPTVSourceStore.generation(for: removed)))
        XCTAssertThrowsError(try store.save([late], profileID: removed)) { error in
            XCTAssertEqual(error as? IPTVSourceStoreError, .writeUnavailable)
        }
        XCTAssertNil(backend.data[removed])
        try assertRemovedProfileIsEmptyAndKeptOneIntact(keptSource)
    }

    func testABrandNewProfileCanSaveItsFirstSource() throws {
        // Nothing was ever saved or removed for this profile id.
        let fresh = "iptv-fresh-\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(fresh)") }
        let generation = IPTVSourceStore.generation(for: fresh)
        XCTAssertEqual(generation, 0)

        let first = source("first")
        XCTAssertTrue(try IPTVSourceStore().save([first], profileID: fresh, ifGeneration: generation))
        XCTAssertEqual(try IPTVSourceStore().load(profileID: fresh), [first])
    }

    func testAGenerationCapturedBeforeDeletionIsRejectedForANewProfile() throws {
        let fresh = "iptv-fresh-\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(fresh)") }
        let beforeDeletion = IPTVSourceStore.generation(for: fresh)
        IPTVSourceStore.removeProfile(fresh)
        XCTAssertFalse(try IPTVSourceStore().save([source("late")], profileID: fresh, ifGeneration: beforeDeletion))
        XCTAssertEqual(try IPTVSourceStore().load(profileID: fresh), [])
        // A load started after the deletion saves normally.
        let afterDeletion = IPTVSourceStore.generation(for: fresh)
        XCTAssertTrue(try IPTVSourceStore().save([source("new")], profileID: fresh, ifGeneration: afterDeletion))
    }

    func testASavePendingWhenTheProfileIsDeletedSavesNothing() throws {
        let (_, keptSource) = try seed()
        let store = IPTVSourceStore()
        // A playlist load started on each profile, saving its source when it finishes.
        let removedGeneration = IPTVSourceStore.generation(for: removed)
        let keptGeneration = IPTVSourceStore.generation(for: kept)

        IPTVSourceStore.removeProfile(removed)

        XCTAssertFalse(try store.save([source("late")], profileID: removed, ifGeneration: removedGeneration))
        XCTAssertEqual(try store.load(profileID: removed), [])
        let added = source("added")
        XCTAssertTrue(try store.save([keptSource, added], profileID: kept, ifGeneration: keptGeneration))
        XCTAssertEqual(try store.load(profileID: kept), [keptSource, added])
    }

    func testAFailedDeletionKeepsTheSourcesUnreadableUntilARetrySucceeds() throws {
        let failing = FailingRemovalStorage()
        IPTVSourceStore.defaultStorage = failing
        let store = IPTVSourceStore()
        let old = source("old")
        try store.save([old], profileID: removed)

        IPTVSourceStore.removeProfile(removed)

        // Keychain kept them, but a profile reusing the id doesn't see them.
        XCTAssertNotNil(failing.data[removed])
        XCTAssertEqual(try store.load(profileID: removed), [])
        XCTAssertEqual(failing.removalAttempts, 2, "the load retried the deletion")

        // After a restart: the mark was kept in preferences, so it still holds.
        IPTVSourceStore.pendingRemovals = IPTVPendingSourceRemovals(defaults: pendingDefaults)
        XCTAssertTrue(IPTVSourceStore.pendingRemovals.contains(removed))
        XCTAssertEqual(try IPTVSourceStore().load(profileID: removed), [])
        XCTAssertNotNil(failing.data[removed])

        // Keychain works again: the retry at launch deletes them and clears the mark.
        failing.failsRemoval = false
        IPTVSourceStore.retryPendingRemovals()
        XCTAssertNil(failing.data[removed])
        XCTAssertFalse(IPTVSourceStore.pendingRemovals.contains(removed))
        XCTAssertNil(pendingDefaults.stringArray(forKey: IPTVPendingSourceRemovals.key))

        // A new profile with the id then saves and reads its own sources normally.
        let new = source("new")
        try store.save([new], profileID: removed)
        XCTAssertEqual(try store.load(profileID: removed), [new])
    }

    func testANewProfileSavingOverAPendingDeletionReplacesTheOldSources() throws {
        let failing = FailingRemovalStorage()
        IPTVSourceStore.defaultStorage = failing
        let store = IPTVSourceStore()
        try store.save([source("old")], profileID: removed)
        IPTVSourceStore.removeProfile(removed)
        XCTAssertTrue(IPTVSourceStore.pendingRemovals.contains(removed))

        // Deletion still failing: the write replaces the whole item, so the old
        // sources are gone and the mark can go too.
        let new = source("new")
        XCTAssertTrue(try store.save([new], profileID: removed, ifGeneration: IPTVSourceStore.generation(for: removed)))
        XCTAssertFalse(IPTVSourceStore.pendingRemovals.contains(removed))
        XCTAssertEqual(try store.load(profileID: removed), [new])

        // A failed write leaves the mark, so the old sources stay unreadable.
        try store.save([source("old")], profileID: kept)
        IPTVSourceStore.removeProfile(kept)
        final class FailingWrites: IPTVSourceStorage {
            let inner: FailingRemovalStorage
            init(_ inner: FailingRemovalStorage) { self.inner = inner }
            func read(profileID: String) throws -> Data? { try inner.read(profileID: profileID) }
            func write(_ value: Data, profileID: String) throws { throw IPTVSourceStoreError.keychain(errSecIO) }
            func remove(profileID: String) throws { try inner.remove(profileID: profileID) }
        }
        let broken = IPTVSourceStore(storage: FailingWrites(failing))
        XCTAssertThrowsError(try broken.save([source("other")], profileID: kept))
        XCTAssertTrue(IPTVSourceStore.pendingRemovals.contains(kept))
        XCTAssertEqual(try store.load(profileID: kept), [])
    }

    func testRetirementWaitsForAnAdmittedKeychainWrite() async throws {
        let (original, sibling) = try seed()
        let owner = removed
        let generation = IPTVSourceStore.generation(for: owner)
        let writing = expectation(description: "IPTV save entered storage")
        let drained = expectation(description: "IPTV save released admission")
        let release = DispatchSemaphore(value: 0)
        defer { release.signal() }
        backend.beforeWrite = {
            writing.fulfill()
            guard release.wait(timeout: .now() + 10) == .success else {
                throw IPTVSourceStoreError.keychain(errSecIO)
            }
        }
        let backend = self.backend
        let save = Task.detached {
            try IPTVSourceStore(storage: backend).save([original], profileID: owner, ifGeneration: generation)
        }
        await fulfillment(of: [writing], timeout: 5)
        XCTAssertTrue(ProfileRetirement.retire(owner))
        let acquired = ProfileRetirement.beginSweep(owner, whenDrained: { drained.fulfill() })
        XCTAssertFalse(acquired)
        if acquired { ProfileRetirement.endSweep(owner) }
        XCTAssertFalse(ProfileRetirement.markSwept(owner))

        release.signal()
        let saved = try await save.value
        XCTAssertFalse(saved)
        await fulfillment(of: [drained], timeout: 5)

        await sweep()
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertNil(backend.data[owner])
        try assertRemovedProfileIsEmptyAndKeptOneIntact(sibling)
    }

    func testSweepKeepsIPTVCleanupPendingUntilTheExactAccountCanBeVerifiedAbsent() async throws {
        let failing = FailingRemovalStorage()
        IPTVSourceStore.defaultStorage = failing
        let (_, sibling) = try seed()
        XCTAssertTrue(ProfileRetirement.retire(removed))

        await sweep()
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [removed])
        XCTAssertTrue(IPTVSourceStore.pendingRemovals.contains(removed))
        XCTAssertNotNil(failing.data[removed])
        XCTAssertEqual(try IPTVSourceStore().load(profileID: removed), [])
        XCTAssertEqual(failing.removalAttempts, 1, "retired reads leave deletion to the sweep")

        failing.failsRemoval = false
        failing.leavesItemInPlace = true
        await sweep()
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [removed])
        XCTAssertNotNil(failing.data[removed])

        failing.leavesItemInPlace = false
        failing.failsRead = true
        await sweep()
        XCTAssertNil(failing.data[removed])
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [removed])
        XCTAssertTrue(IPTVSourceStore.pendingRemovals.contains(removed))

        failing.failsRead = false
        await sweep()
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertFalse(IPTVSourceStore.pendingRemovals.contains(removed))
        try assertRemovedProfileIsEmptyAndKeptOneIntact(sibling)
    }

    func testLegacyMarkerReopensAPreviouslyAcknowledgedRetirement() async throws {
        let failure = FailingRemovalStorage()
        IPTVSourceStore.defaultStorage = failure
        _ = try seed()
        // Simulate an earlier version that acknowledged retirement without checking IPTV.
        XCTAssertTrue(ProfileRetirement.retire(removed))
        XCTAssertTrue(ProfileRetirement.beginSweep(removed, whenDrained: {}))
        XCTAssertTrue(ProfileRetirement.markSwept(removed))
        ProfileRetirement.endSweep(removed)
        IPTVSourceStore.pendingRemovals.insert(removed)

        IPTVSourceStore.retryPendingRemovals()
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [removed])
        XCTAssertNotNil(failure.data[removed])

        failure.failsRemoval = false
        await sweep()
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertNil(failure.data[removed])
        XCTAssertNotNil(failure.data[kept])
    }

    func testUnavailableAuthorityRejectsBothSavePathsAndLegacyRemovalRetry() throws {
        let (original, _) = try seed()
        let store = IPTVSourceStore()
        let generation = IPTVSourceStore.generation(for: removed)
        let originalBytes = backend.data[removed]
        IPTVSourceStore.pendingRemovals.insert(removed)
        try Data("invalid".utf8).write(to: registry)
        ProfileRetirement.reloadForTesting()

        XCTAssertFalse(try store.save([original], profileID: removed, ifGeneration: generation))
        XCTAssertThrowsError(try store.save([], profileID: removed)) { error in
            XCTAssertEqual(error as? IPTVSourceStoreError, .writeUnavailable)
        }
        XCTAssertEqual(try store.load(profileID: removed), [])
        IPTVSourceStore.retryPendingRemovals()
        XCTAssertEqual(backend.data[removed], originalBytes)
        XCTAssertTrue(IPTVSourceStore.pendingRemovals.contains(removed))
    }

    func testCapturedPreferencesCannotRecreateASweptProfile() async throws {
        let (original, sibling) = try seed()
        let owner = removed
        let favorites = IPTVFavoritesStore(profileID: owner)
        let recent = IPTVRecentChannelStore(profileID: owner)
        let lateKey = IPTVFavoritesStore.key(sourceID: original.id, channelID: "late")
        IPTVSelectedSourceStore.save(original.id, profileID: owner)
        IPTVSelectedSourceStore.save(sibling.id, profileID: kept)
        XCTAssertTrue(IPTVCategoryPreferencesStore.rename("Custom", for: "News", profileID: owner, sourceID: original.id))
        XCTAssertTrue(IPTVCategoryPreferencesStore.rename("Sibling", for: "News", profileID: kept, sourceID: sibling.id))
        XCTAssertEqual(IPTVSelectedSourceStore.load(profileID: owner), original.id)

        XCTAssertTrue(ProfileRetirement.retire(owner))
        await sweep()
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])

        favorites.save([lateKey])
        favorites.saveOrder([lateKey])
        recent.save(lateKey)
        IPTVSelectedSourceStore.save(original.id, profileID: owner)
        IPTVCategoryPreferencesStore.setHidden(true, for: "News", profileID: owner, sourceID: original.id)
        XCTAssertFalse(IPTVCategoryPreferencesStore.rename("Late", for: "News", profileID: owner, sourceID: original.id))

        XCTAssertTrue(favorites.load().isEmpty)
        XCTAssertTrue(favorites.loadOrder().isEmpty)
        XCTAssertNil(recent.load())
        XCTAssertNil(IPTVSelectedSourceStore.load(profileID: owner))
        XCTAssertTrue(UserDefaults.standard.persistentDomain(forName: "nuvio.tv.profile.settings.\(owner)")?.isEmpty ?? true)
        try assertRemovedProfileIsEmptyAndKeptOneIntact(sibling)
        XCTAssertEqual(IPTVSelectedSourceStore.load(profileID: kept), sibling.id)
        XCTAssertEqual(IPTVCategoryPreferencesStore.load(profileID: kept, sourceID: sibling.id).customNames["News"], "Sibling")
    }

    func testUnavailableAuthorityLeavesIPTVPreferencesIntact() throws {
        let (original, _) = try seed()
        let favorites = IPTVFavoritesStore(profileID: removed)
        let recent = IPTVRecentChannelStore(profileID: removed)
        let key = try XCTUnwrap(recent.load())
        favorites.saveOrder([key])
        IPTVSelectedSourceStore.save(original.id, profileID: removed)
        XCTAssertTrue(IPTVCategoryPreferencesStore.rename("Custom", for: "News", profileID: removed, sourceID: original.id))
        try Data("invalid".utf8).write(to: registry)
        ProfileRetirement.reloadForTesting()

        favorites.save([])
        favorites.saveOrder([])
        recent.removeIfOwned(by: original.id)
        IPTVSelectedSourceStore.save(nil, profileID: removed)
        IPTVCategoryPreferencesStore.remove(sourceID: original.id, profileID: removed)

        XCTAssertEqual(favorites.load(), [key])
        XCTAssertEqual(favorites.loadOrder(), [key])
        XCTAssertEqual(recent.load(), key)
        XCTAssertEqual(IPTVSelectedSourceStore.load(profileID: removed), original.id)
        XCTAssertEqual(IPTVCategoryPreferencesStore.load(profileID: removed, sourceID: original.id).customNames["News"], "Custom")
    }

    func testProfileErasureWaitsUntilAnAdmittedPreferenceMutationReturns() async throws {
        let (original, sibling) = try seed()
        let owner = removed
        let keychain = ProfileDataEraser.Keychain(accounts: { _ in [] }, delete: { _, _ in true })
        let drained = expectation(description: "cleanup is scheduled after the preference write")
        let saved = ProfileSettings.commitPreferences(for: owner) { suite in
            ProfileDataEraser.erase(profileID: owner, keychain: keychain, scheduleAfterDrain: { _ in drained.fulfill() })
            XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
            XCTAssertFalse(ProfileRetirement.markSwept(owner))
            XCTAssertNotNil(backend.data[owner], "physical erasure cannot overtake an admitted write")
            suite.set(original.id.uuidString, forKey: "iptv_selected_source_id")
        }
        XCTAssertFalse(saved, "retirement took effect while the write was admitted")
        await fulfillment(of: [drained], timeout: 5)
        XCTAssertEqual(IPTVSelectedSourceStore.load(profileID: owner), original.id)

        await sweep()
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertNil(IPTVSelectedSourceStore.load(profileID: owner))
        try assertRemovedProfileIsEmptyAndKeptOneIntact(sibling)
    }

    private func sweep() async {
        let emptyKeychain = ProfileDataEraser.Keychain(accounts: { _ in [] }, delete: { _, _ in true })
        await ProfileDataEraser.sweepRetiredProfiles(keychain: emptyKeychain, settingsDomain: { _ in [:] })
    }

}
