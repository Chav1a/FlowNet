import XCTest
@testable import NuvioTV

/// Fork (FlowNet TV): a deleted profile's data can't come back. Work that captured the profile's id
/// before it was deleted (a sync, a queued save) is refused or undone at the persistence boundary,
/// other profiles and Main keep writing, and the launch sweep removes what an unguarded path left.
final class FlowNetProfileRetirementTests: XCTestCase {
    private var registryName = ""
    private var touched: [String] = []

    override func setUp() {
        super.setUp()
        registryName = "flownet-retirement-\(UUID().uuidString)"
        ProfileRetirement.useDefaultsForTesting(UserDefaults(suiteName: registryName))
    }

    override func tearDown() {
        for id in touched {
            BingeGroupStore.remove(seriesId: "tt0000001", profileId: id)
            LargePayloadStore.remove(key: "bingeGroups.\(id)", directory: BingeGroupStore.storageDirectoryName)
            LargePayloadStore.remove(key: "lastStreamQuality.\(id)", directory: LastStreamQualityStore.storageDirectoryName)
        }
        ProfileRetirement.useDefaultsForTesting(nil)
        UserDefaults.standard.removePersistentDomain(forName: registryName)
        super.tearDown()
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
        XCTAssertTrue(ProfileDataEraser.ownedPayloads(profileID: kids).isEmpty)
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

    func testTheLaunchSweepRemovesWhatAnUnguardedWriteLeftAndRetriesWhatRemains() {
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

        ProfileDataEraser.sweepRetiredProfiles(keychain: stuck)
        XCTAssertTrue(ProfileDataEraser.ownedPayloads(profileID: kids).isEmpty)
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [kids], "kept until nothing it owned remains")

        items.removeAll()
        ProfileDataEraser.sweepRetiredProfiles(keychain: stuck)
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

        let owned = Set(ProfileDataEraser.ownedPayloads(profileID: kids).map(\.directory))
        XCTAssertTrue(owned.contains(BingeGroupStore.storageDirectoryName))
        XCTAssertTrue(owned.contains(LastStreamQualityStore.storageDirectoryName))
    }
}
