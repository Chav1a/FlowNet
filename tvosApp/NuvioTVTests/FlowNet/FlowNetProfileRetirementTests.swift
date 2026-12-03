import XCTest
@testable import NuvioTV

/// Fork (FlowNet TV): a deleted profile's data can't come back. Work that captured the profile's id
/// before it was deleted (a sync, a queued save) is refused or undone at the persistence boundary,
/// other profiles and Main keep writing, and the launch sweep removes what an unguarded path left.
final class FlowNetProfileRetirementTests: XCTestCase {
    private var root: URL!
    private var registry: URL!
    private var touched: [String] = []

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = FileManager.default.temporaryDirectory.appendingPathComponent("flownet-retirement-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        registry = root.appendingPathComponent("retired-profiles.json")
        ProfileRetirement.useStorageForTesting(registry)
    }

    override func tearDownWithError() throws {
        for id in touched {
            BingeGroupStore.remove(seriesId: "tt0000001", profileId: id)
            LargePayloadStore.remove(key: "bingeGroups.\(id)", directory: BingeGroupStore.storageDirectoryName)
            LargePayloadStore.remove(key: "lastStreamQuality.\(id)", directory: LastStreamQualityStore.storageDirectoryName)
        }
        ProfileRetirement.useStorageForTesting(nil)
        try? FileManager.default.removeItem(at: root)
        try super.tearDownWithError()
    }

    private func profile() -> String {
        let id = UUID().uuidString
        touched.append(id)
        return id
    }

    private func saveBingeGroup(for id: String) {
        BingeGroupStore.save(seriesId: "tt0000001", bingeGroup: "group-\(id)", addonName: "Addon", profileId: id)
    }

    func testADelayedWriteCannotRecreateADeletedProfilesData() {
        let kids = profile()
        saveBingeGroup(for: kids)
        XCTAssertNotNil(BingeGroupStore.load(seriesId: "tt0000001", profileId: kids))

        ProfileDataEraser.erase(profileID: kids)
        XCTAssertNil(BingeGroupStore.load(seriesId: "tt0000001", profileId: kids))

        // Work that captured the id before the deletion finishes now.
        saveBingeGroup(for: kids)
        LastStreamQualityStore.save(metaId: "tt0000001", tags: StreamQualityTags(resolution: 2160), profileId: kids)
        XCTAssertFalse(LargePayloadStore.write(Data("{}".utf8), key: "bingeGroups.\(kids)",
                                               directory: BingeGroupStore.storageDirectoryName, owner: kids))

        XCTAssertNil(BingeGroupStore.load(seriesId: "tt0000001", profileId: kids))
        XCTAssertNil(LastStreamQualityStore.load(metaId: "tt0000001", profileId: kids))
        XCTAssertEqual(ProfileDataEraser.ownedPayloads(profileID: kids)?.isEmpty, true)
    }

    func testAWriteAlreadyAtItsPersistenceBoundaryCannotOutliveTheDeletion() {
        let directory = BingeGroupStore.storageDirectoryName
        // The deletion lands after the write has passed the first check, before it is written.
        let early = profile()
        let earlyKept = ProfileRetirement.commit(owner: early, write: {
            ProfileDataEraser.erase(profileID: early)
            return LargePayloadStore.write(Data("{}".utf8), key: "bingeGroups.\(early)", directory: directory)
        }, undo: {
            LargePayloadStore.remove(key: "bingeGroups.\(early)", directory: directory)
        })
        // The deletion lands after the data reached the disk, before the write returns.
        let late = profile()
        let lateKept = ProfileRetirement.commit(owner: late, write: {
            let written = LargePayloadStore.write(Data("{}".utf8), key: "bingeGroups.\(late)", directory: directory)
            ProfileDataEraser.erase(profileID: late)
            LargePayloadStore.write(Data("{}".utf8), key: "bingeGroups.\(late)", directory: directory)
            return written
        }, undo: {
            LargePayloadStore.remove(key: "bingeGroups.\(late)", directory: directory)
        })

        XCTAssertFalse(earlyKept)
        XCTAssertFalse(lateKept)
        XCTAssertNil(LargePayloadStore.read(key: "bingeGroups.\(early)", directory: directory))
        XCTAssertNil(LargePayloadStore.read(key: "bingeGroups.\(late)", directory: directory))
    }

    func testOtherProfilesAndMainKeepWritingAndMainCanNeverBeRetired() {
        let kids = profile()
        let guest = profile()
        saveBingeGroup(for: guest)
        ProfileDataEraser.erase(profileID: kids)

        // Another existing profile's background work, before and after the deletion.
        XCTAssertNotNil(BingeGroupStore.load(seriesId: "tt0000001", profileId: guest))
        LastStreamQualityStore.save(metaId: "tt0000001", tags: StreamQualityTags(resolution: 1080), profileId: guest)
        XCTAssertEqual(LastStreamQualityStore.load(metaId: "tt0000001", profileId: guest)?.resolution, 1080)
        XCTAssertFalse(ProfileRetirement.isRetired(guest))

        // Main is never retired or erased, and its writes are kept.
        XCTAssertFalse(ProfileRetirement.retire(Profile.mainID))
        XCTAssertFalse(ProfileRetirement.isRetired(Profile.mainID))
        XCTAssertTrue(ProfileRetirement.commit(owner: Profile.mainID, write: { true }, undo: { XCTFail("Main undone") }))
        XCTAssertEqual(ProfileDataEraser.removePayloads(profileID: Profile.mainID), 0)
    }

    func testTheLaunchSweepRemovesWhatAnUnguardedWriteLeftAndRetriesWhatRemains() async {
        let kids = profile()
        ProfileDataEraser.erase(profileID: kids)
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [kids])
        // A path without an owner wrote after the deletion.
        XCTAssertTrue(LargePayloadStore.write(Data("{}".utf8), key: "bingeGroups.\(kids)",
                                              directory: BingeGroupStore.storageDirectoryName))
        // One of its Keychain items couldn't be deleted.
        let service = ProfileDataEraser.profileKeychainServices[0]
        var items = ["\(service)|server-1.\(kids)"]
        let stuck = ProfileDataEraser.Keychain(
            accounts: { s in items.filter { $0.hasPrefix(s + "|") }.map { String($0.dropFirst(s.count + 1)) } },
            delete: { _, _ in false }
        )

        await ProfileDataEraser.sweepRetiredProfiles(keychain: stuck)
        XCTAssertEqual(ProfileDataEraser.ownedPayloads(profileID: kids)?.isEmpty, true)
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [kids], "kept until nothing it owned remains")

        items.removeAll()
        await ProfileDataEraser.sweepRetiredProfiles(keychain: stuck)
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertTrue(ProfileRetirement.isRetired(kids), "a swept profile stays retired")
    }

    func testOwnershipIsMatchedByExactKeyFormatNotBySubstring() {
        let id = UUID().uuidString
        for owned in ["bingeGroups.\(id)", "lastStreamQuality.\(id)", "lastPlaybackStream.\(id)",
                      "plexWatchStates.\(id)", "plexRememberedItems.\(id)", "plexLibraryIndex.\(id)",
                      "plexLibraryIndex.v2|\(id)|servers", "jellyfinLibraryIndex.\(id)", "smbLibraryIndex.\(id)"] {
            XCTAssertTrue(ProfileDataEraser.payloadKey(owned, belongsTo: id), owned)
        }
        for other in ["bingeGroups.\(id)x", "bingeGroups.x\(id)", "unknownStore.\(id)", "bingeGroups.default",
                      "plexLibraryIndex.v2|\(id)x|servers", "\(id).bingeGroups", "bingeGroups", ""] {
            XCTAssertFalse(ProfileDataEraser.payloadKey(other, belongsTo: id), other)
        }
        XCTAssertTrue(ProfileDataEraser.keychainAccount("server.abc.\(id)", belongsTo: id))
        XCTAssertFalse(ProfileDataEraser.keychainAccount("abc.\(id)x", belongsTo: id))
        XCTAssertFalse(ProfileDataEraser.keychainAccount(id, belongsTo: id), "no item part: not a profile item")
        XCTAssertFalse(ProfileDataEraser.keychainAccount("abc.\(id)", belongsTo: ""))
    }

    func testTheStoresWriteKeysTheEraserRecognizes() {
        let kids = profile()
        saveBingeGroup(for: kids)
        LastStreamQualityStore.save(metaId: "tt0000001", tags: StreamQualityTags(resolution: 720), profileId: kids)

        let owned = Set((ProfileDataEraser.ownedPayloads(profileID: kids) ?? []).map(\.directory))
        XCTAssertTrue(owned.contains(BingeGroupStore.storageDirectoryName))
        XCTAssertTrue(owned.contains(LastStreamQualityStore.storageDirectoryName))
    }

    // MARK: - Inventory failures never complete cleanup

    private func memoryKeychain(_ items: [String], listing: @escaping () -> Bool = { true }) -> ProfileDataEraser.Keychain {
        var items = items
        let service = ProfileDataEraser.profileKeychainServices[0]
        return ProfileDataEraser.Keychain(
            accounts: { s in listing() ? (s == service ? items : []) : nil },
            delete: { s, a in
                guard s == service, let index = items.firstIndex(of: a) else { return true }
                items.remove(at: index)
                return true
            }
        )
    }

    func testAFailedKeychainInventoryKeepsCleanupPendingUntilItSucceeds() async {
        let kids = profile()
        let guest = profile()
        XCTAssertTrue(ProfileRetirement.retire(kids))
        var listable = false
        let keychain = memoryKeychain(["server-1.\(kids)", "server-1.\(guest)"], listing: { listable })

        // The listing fails: nothing can show the items are gone.
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain)
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [kids])

        // It succeeds: the profile's item goes, the other profile's stays, and cleanup completes.
        listable = true
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain)
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertEqual(ProfileDataEraser.ownedKeychainItems(profileID: guest, keychain: keychain)?.count, 1)
        XCTAssertEqual(ProfileDataEraser.ownedKeychainItems(profileID: kids, keychain: keychain)?.count, 0)
    }

    func testAFailedFileInventoryOrLeftoverSettingsKeepCleanupPending() async {
        let kids = profile()
        XCTAssertTrue(ProfileRetirement.retire(kids))
        let empty = memoryKeychain([])

        await ProfileDataEraser.sweepRetiredProfiles(keychain: empty, payloadKeys: { _ in nil })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [kids], "a folder that can't be listed proves nothing")

        await ProfileDataEraser.sweepRetiredProfiles(keychain: empty, settingsDomain: { _ in ["left": true] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [kids], "settings that remain keep it pending")

        // Every inventory succeeds and finds nothing: done, and still retired.
        await ProfileDataEraser.sweepRetiredProfiles(keychain: empty, payloadKeys: { _ in [] }, settingsDomain: { _ in nil })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [kids])
        await ProfileDataEraser.sweepRetiredProfiles(keychain: empty, payloadKeys: { _ in [] }, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertTrue(ProfileRetirement.isRetired(kids))
    }

    // MARK: - Durability and restart

    /// A manager with its own, empty list: written first, so no list stored elsewhere is migrated in.
    private func emptyManager() throws -> ProfileManager {
        let directory = root.appendingPathComponent("profiles", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("[]".utf8).write(to: directory.appendingPathComponent("nuvio-profiles.json"))
        return try ProfileManager(baseDir: directory.path)
    }

    func testTheRetirementRecordIsWrittenBeforeRetireReturnsAndSurvivesARelaunch() throws {
        let kids = profile()
        XCTAssertTrue(ProfileRetirement.retire(kids))
        let saved = try JSONDecoder().decode(ProfileRetirement.State.self, from: Data(contentsOf: registry))
        XCTAssertEqual(saved, .init(retired: [kids], pendingSweep: [kids]), "one record, already on disk")

        ProfileRetirement.reloadForTesting()
        XCTAssertTrue(ProfileRetirement.isRetired(kids))
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [kids])

        XCTAssertTrue(ProfileRetirement.markSwept(kids))
        ProfileRetirement.reloadForTesting()
        XCTAssertTrue(ProfileRetirement.isRetired(kids), "swept profiles stay retired")
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
    }

    func testADeletionThatCantBeRecordedRemovesNothing() throws {
        let manager = try emptyManager()
        let kids = try manager.createProfile(input: CreateProfileInput(name: "Kids"))
        touched.append(kids.id)
        // A file where the record's folder should be: the record can't be written.
        let blocked = root.appendingPathComponent("blocked")
        FileManager.default.createFile(atPath: blocked.path, contents: Data())
        ProfileRetirement.useStorageForTesting(blocked.appendingPathComponent("retired-profiles.json"))

        XCTAssertThrowsError(try manager.deleteProfile(id: kids.id)) { error in
            XCTAssertEqual(error as? ProfileManagerError, .deletionNotRecorded)
        }
        XCTAssertThrowsError(try ProfileRetirement.verifyAvailable())
        XCTAssertThrowsError(try manager.getProfiles())
        ProfileRetirement.useStorageForTesting(registry)
        XCTAssertTrue(try manager.getProfiles().contains { $0.id == kids.id })
    }

    func testAProfileRetiredBeforeItsListWasSavedIsNeverListedAgain() throws {
        let manager = try emptyManager()
        let kids = try manager.createProfile(input: CreateProfileInput(name: "Kids"))
        let guest = try manager.createProfile(input: CreateProfileInput(name: "Guest"))
        touched += [kids.id, guest.id]

        // The app ended right after the commit point, before the list without Kids was saved.
        XCTAssertTrue(ProfileRetirement.retire(kids.id))
        ProfileRetirement.reloadForTesting()

        XCTAssertEqual(try manager.getProfiles().map(\.id), [guest.id])
        XCTAssertEqual(try manager.getProfiles().map(\.id), [guest.id])
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [kids.id], "and its data is erased at launch")
    }

    func testCorruptRegistryBlocksReadsAndPreservesOriginalRecord() throws {
        let manager = try emptyManager()
        let id = try manager.createProfile(input: CreateProfileInput(name: "Guest")).id
        touched.append(id)
        let invalid = Data("invalid".utf8)
        try invalid.write(to: registry)
        ProfileRetirement.reloadForTesting()
        XCTAssertThrowsError(try manager.getProfiles())
        XCTAssertFalse(ProfileRetirement.retire(id))
        XCTAssertEqual(try Data(contentsOf: registry), invalid)
    }

    @MainActor
    func testUnreadableListNeverAuthorizesMainCreationOrOrphanRemoval() throws {
        let manager = try emptyManager()
        let sibling = try manager.createProfile(input: CreateProfileInput(name: "Guest"))
        touched.append(sibling.id)
        let list = root.appendingPathComponent("profiles/nuvio-profiles.json")
        let invalid = Data("corrupt".utf8)
        try invalid.write(to: list)
        let viewModel = ProfileViewModel(profileManager: manager)
        XCTAssertNotNil(viewModel.profileLoadError)
        XCTAssertTrue(viewModel.profiles.isEmpty)
        XCTAssertThrowsError(try manager.ensureMainProfile())
        XCTAssertEqual(try Data(contentsOf: list), invalid)
        XCTAssertFalse(ProfileRetirement.isRetired(sibling.id))
    }
}
