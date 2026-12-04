import XCTest
@testable import NuvioTV

/// Fork (FlowNet TV): a deleted profile's data can't come back. Work that captured the profile's id
/// before it was deleted (a sync, a queued save) is refused or undone at the persistence boundary,
/// other profiles and Main keep writing, and the launch sweep removes what an unguarded path left.
final class FlowNetProfileRetirementTests: XCTestCase {
    private var root: URL!
    private var registry: URL!
    private var savedIPTVStorage: (any IPTVSourceStorage)!
    private var touched: [String] = []

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = FileManager.default.temporaryDirectory.appendingPathComponent("flownet-retirement-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        registry = root.appendingPathComponent("retired-profiles.json")
        ProfileRetirement.useStorageForTesting(registry)
        savedIPTVStorage = IPTVSourceStore.defaultStorage
        IPTVSourceStore.defaultStorage = EmptyIPTVSourceStorage()
    }

    override func tearDownWithError() throws {
        for id in touched {
            BingeGroupStore.remove(seriesId: "tt0000001", profileId: id)
            LargePayloadStore.remove(key: "bingeGroups.\(id)", directory: BingeGroupStore.storageDirectoryName)
            LargePayloadStore.remove(key: "lastStreamQuality.\(id)", directory: LastStreamQualityStore.storageDirectoryName)
        }
        IPTVSourceStore.defaultStorage = savedIPTVStorage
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
            ProfileDataEraser.erase(profileID: early, scheduleAfterDrain: { _ in })
            return LargePayloadStore.write(Data("{}".utf8), key: "bingeGroups.\(early)", directory: directory)
        }, undo: {
            LargePayloadStore.remove(key: "bingeGroups.\(early)", directory: directory)
        })
        // The deletion lands after the data reached the disk, before the write returns.
        let late = profile()
        let lateKept = ProfileRetirement.commit(owner: late, write: {
            let written = LargePayloadStore.write(Data("{}".utf8), key: "bingeGroups.\(late)", directory: directory)
            ProfileDataEraser.erase(profileID: late, scheduleAfterDrain: { _ in })
            XCTAssertNotNil(LargePayloadStore.read(key: "bingeGroups.\(late)", directory: directory))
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

    func testCleanupWaitsForBothWritersAndSweepsFailedCompensationAfterDrain() async {
        let retired = profile()
        let other = profile()
        let guest = profile()
        let directory = BingeGroupStore.storageDirectoryName
        let key = "bingeGroups.\(retired)"
        saveBingeGroup(for: retired)
        saveBingeGroup(for: other)

        let firstAdmitted = expectation(description: "first writer admitted")
        let secondAdmitted = expectation(description: "second writer admitted")
        let drained = expectation(description: "cleanup scheduled when the last writer finishes")
        let secondFinished = expectation(description: "second writer finished")
        let releaseFirst = DispatchSemaphore(value: 0)
        let releaseSecond = DispatchSemaphore(value: 0)
        defer {
            releaseFirst.signal()
            releaseSecond.signal()
        }

        let first = Task.detached {
            ProfileRetirement.commit(owner: retired) {
                firstAdmitted.fulfill()
                guard releaseFirst.wait(timeout: .now() + 10) == .success else { return false }
                return !Task.isCancelled
            } undo: {}
        }
        DispatchQueue.global(qos: .utility).async {
            let kept = ProfileRetirement.commit(owner: retired) {
                secondAdmitted.fulfill()
                guard releaseSecond.wait(timeout: .now() + 10) == .success else { return false }
                return LargePayloadStore.write(Data("{}".utf8), key: key, directory: directory)
            } undo: {
                // A failed compensation leaves the payload for the verified sweep.
            }
            XCTAssertFalse(kept)
            secondFinished.fulfill()
        }
        await fulfillment(of: [firstAdmitted, secondAdmitted], timeout: 5)

        let keychain = memoryKeychain([])
        ProfileDataEraser.erase(profileID: retired, keychain: keychain, scheduleAfterDrain: { id in
            XCTAssertEqual(id, retired)
            drained.fulfill()
        })
        XCTAssertTrue(ProfileRetirement.retire(other))
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })

        XCTAssertTrue(ProfileRetirement.isRetired(retired))
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [retired])
        XCTAssertNotNil(LargePayloadStore.read(key: key, directory: directory))
        XCTAssertNil(LargePayloadStore.read(key: "bingeGroups.\(other)", directory: directory))
        XCTAssertFalse(ProfileRetirement.markSwept(retired))
        XCTAssertFalse(ProfileRetirement.commit(owner: retired, write: {
            XCTFail("retirement must close admission")
            return true
        }, undo: {}))
        saveBingeGroup(for: guest)
        XCTAssertNotNil(BingeGroupStore.load(seriesId: "tt0000001", profileId: guest))

        first.cancel()
        releaseFirst.signal()
        let firstKept = await first.value
        XCTAssertFalse(firstKept)
        XCTAssertFalse(ProfileRetirement.beginSweep(retired, whenDrained: {}))
        XCTAssertNotNil(LargePayloadStore.read(key: key, directory: directory))

        releaseSecond.signal()
        await fulfillment(of: [secondFinished, drained], timeout: 5)
        XCTAssertNotNil(LargePayloadStore.read(key: key, directory: directory))
        ProfileRetirement.reloadForTesting()
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [retired])

        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, payloadKeys: { _ in nil },
                                                     settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [retired], "erasure alone cannot acknowledge the sweep")
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertNil(LargePayloadStore.read(key: key, directory: directory))
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertTrue(ProfileRetirement.isRetired(retired))
        XCTAssertNotNil(BingeGroupStore.load(seriesId: "tt0000001", profileId: guest))
    }

    func testFailedWriteReleasesAdmissionAndAllowsSweep() {
        let id = profile()
        XCTAssertFalse(ProfileRetirement.commit(owner: id, write: { false }, undo: {
            XCTFail("a live owner must never be compensated")
        }))
        XCTAssertTrue(ProfileRetirement.retire(id))
        XCTAssertTrue(ProfileRetirement.beginSweep(id, whenDrained: {}))
        defer { ProfileRetirement.endSweep(id) }
        XCTAssertFalse(ProfileRetirement.beginSweep(id, whenDrained: {}), "one sweep owns this id at a time")
    }

    @MainActor
    func testDelayedSurpriseMePersistenceKeepsItsOwnerAndCannotRecreateErasedData() async {
        let original = profile()
        let sibling = profile()
        let previous = ProfileSettings.activeProfileID
        defer {
            if let previous { ProfileSettings.setActiveProfile(previous) } else { ProfileSettings.clearActiveProfile() }
            ProfileSettings.eraseProfile(sibling)
        }
        ProfileSettings.setActiveProfile(original, isPrimary: false)
        let capturedOwner = ProfileSettings.activeProfileID

        let candidate = NuvioMeta(id: "tt0000001", name: "Original pick", type: "movie")
        var feedback = SurpriseMeFeedback()
        feedback.record(candidate, .liked)
        let originalFeedback = feedback
        let originalRows = AIHomeCatalogCache(rows: [.init(kind: .movies, items: [candidate])],
                                              builtAt: Date(), historyCount: 1, provider: "Gemini")
        let siblingCandidate = NuvioMeta(id: "tt0000002", name: "Sibling pick", type: "movie")
        var siblingFeedback = SurpriseMeFeedback()
        siblingFeedback.record(siblingCandidate, .skipped)
        let siblingRows = AIHomeCatalogCache(rows: [.init(kind: .movies, items: [siblingCandidate])],
                                             builtAt: Date(), historyCount: 1, provider: "Gemini")
        XCTAssertTrue(siblingFeedback.save(profileID: sibling))
        XCTAssertTrue(AIHomeCatalogs.saveCache(siblingRows, profileID: sibling))
        XCTAssertTrue(SurpriseMe.saveOption(SurpriseMeContent.movies.rawValue,
                                           forKey: SettingsKey.surpriseMeContent, profileID: sibling))

        // Release each suspended completion only after the profile context has changed.
        let (releaseFirst, startFirst) = AsyncStream<Void>.makeStream()
        let (releaseSecond, startSecond) = AsyncStream<Void>.makeStream()
        let first = Task {
            for await _ in releaseFirst {
                return (originalFeedback.save(profileID: capturedOwner),
                        AIHomeCatalogs.saveCache(originalRows, profileID: capturedOwner))
            }
            return (false, false)
        }
        let second = Task {
            for await _ in releaseSecond {
                return (originalFeedback.save(profileID: capturedOwner),
                        AIHomeCatalogs.saveCache(originalRows, profileID: capturedOwner))
            }
            return (true, true)
        }
        ProfileSettings.setActiveProfile(sibling, isPrimary: false)
        startFirst.yield(())
        startFirst.finish()
        let (savedFeedback, savedRows) = await first.value
        XCTAssertTrue(savedFeedback)
        XCTAssertTrue(savedRows)
        XCTAssertEqual(SurpriseMeFeedback.load(profileID: original), originalFeedback)
        XCTAssertEqual(AIHomeCatalogs.loadCache(profileID: original), originalRows)

        let keychain = memoryKeychain([])
        ProfileDataEraser.erase(profileID: original, keychain: keychain)
        startSecond.yield(())
        startSecond.finish()
        let (lateFeedback, lateRows) = await second.value
        XCTAssertFalse(lateFeedback)
        XCTAssertFalse(lateRows)
        XCTAssertFalse(SurpriseMeAIKeyStore.save("late-key", for: .gemini, profileScope: original))
        XCTAssertFalse(SurpriseMe.saveOption(SurpriseMeContent.series.rawValue,
                                            forKey: SettingsKey.surpriseMeContent, profileID: original))
        XCTAssertNil(ProfileSettings.store(for: original).object(forKey: SettingsKey.surpriseMeContent))
        XCTAssertEqual(SurpriseMeContent.current(defaults: ProfileSettings.store(for: sibling)), .movies)
        XCTAssertTrue(SurpriseMeFeedback.load(profileID: original).entries.isEmpty)
        XCTAssertNil(AIHomeCatalogs.loadCache(profileID: original))
        XCTAssertEqual(SurpriseMeFeedback.load(profileID: sibling), siblingFeedback)
        XCTAssertEqual(AIHomeCatalogs.loadCache(profileID: sibling), siblingRows)
    }

    func testSubtitleCacheWriteKeepsAdmissionUntilTheDiskOperationReturns() async {
        let owner = profile()
        let directory = root.appendingPathComponent("subtitle-write-drain", isDirectory: true)
        let writing = expectation(description: "cache write reached disk I/O")
        let drained = expectation(description: "cache write released admission")
        let release = DispatchSemaphore(value: 0)
        defer { release.signal() }
        let fileManager = PausingCacheFileManager {
            writing.fulfill()
            guard release.wait(timeout: .now() + 10) == .success else { throw CocoaError(.fileWriteUnknown) }
        }
        let cache = AISubtitleTranslationCache(directory: directory, fileManager: fileManager)
        let write = Task.detached {
            await cache.store("Hei", for: "Hello", targetLanguage: "Norwegian",
                              model: "Gemini:test", stripHearingImpaired: true, profileScope: owner)
        }
        await fulfillment(of: [writing], timeout: 5)

        XCTAssertTrue(ProfileRetirement.retire(owner))
        let enteredSweep = ProfileRetirement.beginSweep(owner, whenDrained: { drained.fulfill() })
        XCTAssertFalse(enteredSweep)
        if enteredSweep { ProfileRetirement.endSweep(owner) }
        XCTAssertFalse(ProfileRetirement.markSwept(owner))

        release.signal()
        let saved = await write.value
        XCTAssertFalse(saved, "a write which lost its owner may not report success")
        await fulfillment(of: [drained], timeout: 5)

        await ProfileDataEraser.sweepRetiredProfiles(keychain: memoryKeychain([]), settingsDomain: { _ in [:] },
                                                     subtitleCache: cache)
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
    }

    private final class PausingCacheFileManager: FileManager, @unchecked Sendable {
        private let beforeWrite: @Sendable () throws -> Void

        init(beforeWrite: @escaping @Sendable () throws -> Void) {
            self.beforeWrite = beforeWrite
            super.init()
        }

        override func createDirectory(at url: URL, withIntermediateDirectories createIntermediates: Bool,
                                      attributes: [FileAttributeKey: Any]? = nil) throws {
            try beforeWrite()
            try super.createDirectory(at: url, withIntermediateDirectories: createIntermediates, attributes: attributes)
        }
    }

    func testSubtitleCacheRejectsLateBatchesAndSweepVerifiesTheOwnedFileIsGone() async throws {
        let owner = profile()
        let sibling = profile()
        let directory = root.appendingPathComponent("AISubtitleTranslations", isDirectory: true)
        let cache = AISubtitleTranslationCache(directory: directory)
        let model = "Gemini:test"
        let saved = await cache.store("Hei", for: "Hello", targetLanguage: "Norwegian",
                                      model: model, stripHearingImpaired: true, profileScope: owner)
        XCTAssertTrue(saved)
        let ownedFile = try XCTUnwrap(FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        ).first)
        let kept = await cache.store("Hallo", for: "Hello", targetLanguage: "Norwegian",
                                     model: model, stripHearingImpaired: true, profileScope: sibling)
        XCTAssertTrue(kept)

        // Simulate an answer arriving after the translation request's owner was retired.
        let (finishRequest, resume) = AsyncStream<Void>.makeStream()
        let late = Task {
            for await _ in finishRequest {
                return await cache.store([.init(translatedText: "Ha det", source: "Goodbye")],
                                         targetLanguage: "Norwegian", model: model,
                                         stripHearingImpaired: true, profileScope: owner)
            }
            return true
        }
        XCTAssertTrue(ProfileRetirement.retire(owner))
        let keychain = memoryKeychain([])
        let failedCleanup = AISubtitleTranslationCache(
            directory: directory, fileManager: LeavingFileInPlace(ownedFile)
        )
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] },
                                                     subtitleCache: failedCleanup)
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        XCTAssertTrue(FileManager.default.fileExists(atPath: ownedFile.path))

        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] },
                                                     subtitleCache: cache)
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: ownedFile.path))

        resume.yield(())
        resume.finish()
        let lateSaved = await late.value
        XCTAssertFalse(lateSaved)
        XCTAssertFalse(FileManager.default.fileExists(atPath: ownedFile.path))
        let siblingText = await cache.translation(for: "Hello", targetLanguage: "Norwegian",
                                                  model: model, stripHearingImpaired: true, profileScope: sibling)
        XCTAssertEqual(siblingText, "Hallo")
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 1)
    }

    private final class LeavingFileInPlace: FileManager, @unchecked Sendable {
        private let path: String

        init(_ url: URL) {
            path = url.path
            super.init()
        }

        override func removeItem(at url: URL) throws {
            if url.path != path { try super.removeItem(at: url) }
        }
    }

    func testSubtitleSettingsAndLegacyMigrationRejectRetiredOrUnavailableOwners() throws {
        let owner = profile()
        let sibling = profile()
        let ownerStore = ProfileSettings.store(for: owner)
        defer {
            ProfileSettings.eraseProfile(owner)
            ProfileSettings.eraseProfile(sibling)
        }
        // A legacy preference can exist even if migration cannot run.
        ownerStore.set("legacy-key", forKey: SettingsKey.aiSubtitlesGeminiAPIKey)
        XCTAssertTrue(AISubtitleTranslationSettings.saveOption(AISubtitleProvider.openRouter.rawValue,
                                                               forKey: SettingsKey.aiSubtitlesProvider, profileID: sibling))
        XCTAssertTrue(ProfileRetirement.retire(owner))
        XCTAssertFalse(AISubtitleTranslationSettings.saveOption(true, forKey: SettingsKey.aiSubtitlesEnabled, profileID: owner))
        XCTAssertFalse(AISubtitleKeyStore.save("late", for: .openRouter, profileScope: owner))
        XCTAssertEqual(AISubtitleKeyStore.migrateLegacyKey(profileID: owner), "")
        XCTAssertEqual(ownerStore.string(forKey: SettingsKey.aiSubtitlesGeminiAPIKey), "legacy-key")
        XCTAssertEqual(AISubtitleTranslationSettings.current(profileID: sibling).provider, .openRouter)

        try Data("invalid".utf8).write(to: registry)
        ProfileRetirement.reloadForTesting()
        XCTAssertFalse(AISubtitleTranslationSettings.saveOption(AISubtitleProvider.gemini.rawValue,
                                                               forKey: SettingsKey.aiSubtitlesProvider, profileID: sibling))
        XCTAssertFalse(AISubtitleKeyStore.save("late", for: .gemini, profileScope: sibling))
        XCTAssertEqual(AISubtitleTranslationSettings.current(profileID: sibling).provider, .openRouter)
    }

    func testMDBListOAuthSweepVerifiesExactDeviceLocalAccountAndRetries() async {
        let owner = profile()
        let sibling = owner + "-sibling"
        let service = "com.nuvio.tv.mdblist.auth"
        let ownedAccount = "tokens.\(owner)"
        let siblingAccount = "tokens.\(sibling)"
        let unrelatedAccount = "other.\(owner)"
        var accounts: Set<String> = [ownedAccount, siblingAccount, unrelatedAccount]
        var failDelete = true
        var failListing = false
        let keychain = ProfileDataEraser.Keychain(
            accounts: { itemService in
                guard itemService == service else { return [] }
                return failListing ? nil : Array(accounts)
            },
            delete: { itemService, account in
                XCTAssertEqual(itemService, service)
                XCTAssertEqual(account, ownedAccount)
                guard !failDelete else { return false }
                accounts.remove(account)
                return true
            }
        )
        XCTAssertTrue(ProfileRetirement.retire(owner))
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        XCTAssertTrue(accounts.contains(ownedAccount))

        failDelete = false
        failListing = true
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        failListing = false
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertEqual(accounts, [siblingAccount, unrelatedAccount])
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

    func testQueuedHomeAndCollectionWritesCannotRecreateSweptData() async throws {
        let owner = profile(), sibling = profile()
        let settings = ProfileSettings.store(for: owner)
        let siblingSettings = ProfileSettings.store(for: sibling)
        let order = SettingsKey.homeCatalogOrder
        let saved = Data(#"["saved"]"#.utf8)
        let exported = Data(#"[{"id":"sibling","title":"Sibling"}]"#.utf8)
        let collections = [["id": "kids", "title": "Kids"]]
        let siblingCollections = [["id": "sibling", "title": "Sibling"]]
        let legacyOwnerKey = "\(CollectionsStore.baseKey).\(owner)"
        let legacySiblingKey = "\(CollectionsStore.baseKey).\(sibling)"
        defer {
            for id in [owner, sibling] {
                CollectionsStore.eraseProfile(id)
                HomeCatalogPayloadStore.removeAll(in: ProfileSettings.store(for: id), profileID: id)
                TVHomeCatalogOrder.eraseProfileSnapshot(id)
                LargePayloadStore.remove(key: id, directory: LocalCollectionsExportFile.storageDirectoryName)
                UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)")
            }
        }

        XCTAssertTrue(HomeCatalogPayloadStore.writeBatch([order: saved], in: settings))
        XCTAssertTrue(HomeCatalogPayloadStore.write(saved, forKey: order, in: siblingSettings))
        XCTAssertFalse(HomeCatalogPayloadStore.writeBatch([order: Data("[]".utf8)], in: settings, profileID: sibling))
        CollectionsStore.saveLocalEdit(collections, profileID: owner)
        CollectionsStore.saveLocalEdit(siblingCollections, profileID: sibling)
        UserDefaults.standard.set(Data("[]".utf8), forKey: legacyOwnerKey)
        UserDefaults.standard.set(exported, forKey: legacySiblingKey)
        XCTAssertEqual(CollectionsStore.rawCollections(profileID: owner).first?["id"] as? String, "kids")
        CollectionSidebarPreferences.setEnabled(true, collectionID: "kids", profileID: owner)
        CollectionSidebarPreferences.setEnabled(true, collectionID: "sibling", profileID: sibling)
        try LocalCollectionsExportFile.write(saved, profileID: owner)
        try LocalCollectionsExportFile.write(exported, profileID: sibling)
        let queueHeld = expectation(description: "Home snapshot queue is held")
        let resume = DispatchSemaphore(value: 0)
        defer { resume.signal() }
        TVHomeCatalogOrder.enqueueBeforeSnapshotPersistenceForTesting {
            queueHeld.fulfill()
            _ = resume.wait(timeout: .now() + 10)
        }
        await fulfillment(of: [queueHeld], timeout: 5)
        TVHomeCatalogOrder.writeSnapshotRows([.init(id: "queued", title: "Queued")], in: settings)
        XCTAssertEqual(TVHomeCatalogOrder.snapshotRows(in: settings).map(\.id), ["queued"])

        XCTAssertTrue(ProfileRetirement.retire(owner))
        await ProfileDataEraser.sweepRetiredProfiles(keychain: memoryKeychain([]), settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        resume.signal()
        TVHomeCatalogOrder.waitForSnapshotPersistenceForTesting()

        // The captured suite and owner both outlive retirement.
        XCTAssertFalse(HomeCatalogPayloadStore.writeBatch([order: saved], in: settings))
        CollectionsStore.saveLocalEdit(collections, profileID: owner)
        CollectionSidebarPreferences.setEnabled(true, collectionID: "late", profileID: owner)
        XCTAssertThrowsError(try LocalCollectionsExportFile.write(saved, profileID: owner))
        XCTAssertEqual(ProfileDataEraser.ownedPayloads(profileID: owner)?.isEmpty, true)
        XCTAssertTrue(TVHomeCatalogOrder.snapshotRows(in: settings).isEmpty)
        XCTAssertTrue(CollectionSidebarPreferences.collectionIDs(profileID: owner).isEmpty)
        XCTAssertNil(UserDefaults.standard.object(forKey: legacyOwnerKey))
        XCTAssertEqual(UserDefaults.standard.data(forKey: legacySiblingKey), exported)
        XCTAssertEqual(CollectionsStore.rawCollections(profileID: sibling).first?["id"] as? String, "sibling")
        XCTAssertEqual(HomeCatalogPayloadStore.data(forKey: order, in: siblingSettings), saved)
        XCTAssertEqual(CollectionSidebarPreferences.collectionIDs(profileID: sibling), ["sibling"])
        XCTAssertEqual(try LocalCollectionsExportFile.read(profileID: sibling), exported)
    }

    func testCatalogInspectionFailureOrResidueKeepsRetirementPending() async {
        let owner = profile()
        let directory = HomeCatalogPayloadStore.directoryName
        let key = HomeCatalogPayloadStore.ownedKey(for: owner)
        XCTAssertTrue(ProfileRetirement.retire(owner))
        let empty = memoryKeychain([])
        await ProfileDataEraser.sweepRetiredProfiles(
            keychain: empty, payloadKeys: { $0 == directory ? nil : [] }, settingsDomain: { _ in [:] }
        )
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        await ProfileDataEraser.sweepRetiredProfiles(
            keychain: empty, payloadKeys: { $0 == directory ? [key] : [] }, settingsDomain: { _ in [:] }
        )
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        await ProfileDataEraser.sweepRetiredProfiles(keychain: empty, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
    }

    func testCatalogAndCollectionsWritesFailClosedWhenAuthorityIsUnreadable() throws {
        let owner = profile()
        let settings = ProfileSettings.store(for: owner)
        let order = SettingsKey.homeCatalogOrder
        let legacy = Data(#"["keep"]"#.utf8)
        settings.set(legacy, forKey: order)
        defer {
            UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(owner)")
            TVHomeCatalogOrder.eraseProfileSnapshot(owner)
            CollectionsStore.eraseProfile(owner)
        }
        try Data("invalid".utf8).write(to: registry)
        ProfileRetirement.reloadForTesting()

        XCTAssertFalse(HomeCatalogPayloadStore.writeBatch([order: Data("[]".utf8)], in: settings))
        XCTAssertFalse(HomeCatalogPayloadStore.migrateLegacyPreferences(in: settings, profileID: owner))
        TVHomeCatalogOrder.writeSnapshotRows([.init(id: "blocked", title: "Blocked")], in: settings)
        TVHomeCatalogOrder.waitForSnapshotPersistenceForTesting()
        CollectionsStore.saveLocalEdit([], profileID: owner)
        CollectionSidebarPreferences.setEnabled(true, collectionID: "blocked", profileID: owner)
        XCTAssertEqual(settings.data(forKey: order), legacy)
        XCTAssertEqual(ProfileDataEraser.ownedPayloads(profileID: owner)?.isEmpty, true)
        XCTAssertTrue(CollectionSidebarPreferences.collectionIDs(profileID: owner).isEmpty)
    }

    private final class TestJellyfinCredentials: JellyfinCredentialStorage {
        var tokens: [String: String] = [:]
        var beforeSave: (() -> Void)?
        var allowRemoval = true

        func token(forServerID id: String, profileScope: String) -> String? {
            tokens["\(id).\(profileScope)"]
        }

        func save(_ token: String, forServerID id: String, profileScope: String) -> Bool {
            beforeSave?()
            tokens["\(id).\(profileScope)"] = token
            return true
        }

        func remove(forServerID id: String, profileScope: String) -> Bool {
            guard allowRemoval else { return false }
            tokens.removeValue(forKey: "\(id).\(profileScope)")
            return true
        }
    }

    @MainActor
    func testJellyfinLateConfigurationAndCredentialsCannotWriteIntoSibling() throws {
        let owner = profile(), sibling = profile()
        let store = JellyfinServerStore.shared
        let previousID = ProfileSettings.activeProfileID
        let wasPrimary = ProfileSettings.isPrimaryProfileStore(ProfileSettings.current)
        let oldStorage = JellyfinCredentialStore.storage
        let credentials = TestJellyfinCredentials()
        JellyfinCredentialStore.storage = credentials
        defer {
            JellyfinCredentialStore.storage = oldStorage
            for id in [owner, sibling] { UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)") }
            if let previousID { ProfileSettings.setActiveProfile(previousID, isPrimary: wasPrimary) }
            else { ProfileSettings.clearActiveProfile() }
            store.reload()
        }

        let original = JellyfinServerConfig(id: "shared-server", displayName: "Original", baseURLString: "https://owner.example")
        let other = JellyfinServerConfig(id: original.id, displayName: "Sibling", baseURLString: "https://sibling.example")
        ProfileSettings.setActiveProfile(owner, isPrimary: false)
        XCTAssertTrue(store.upsert(original, profileID: owner, token: "owner-token"))

        ProfileSettings.setActiveProfile(sibling, isPrimary: false)
        // Even with the previous store's published cache, the sibling starts from its own suite.
        XCTAssertTrue(store.upsert(other, profileID: sibling, token: "sibling-token"))
        XCTAssertFalse(store.upsert(original, profileID: owner, token: "late-token"))
        XCTAssertFalse(store.remove(original.id, profileID: owner))
        XCTAssertEqual(store.servers, [other])
        XCTAssertEqual(credentials.token(forServerID: original.id, profileScope: owner), "owner-token")
        XCTAssertEqual(credentials.token(forServerID: original.id, profileScope: sibling), "sibling-token")

        ProfileSettings.setActiveProfile(owner, isPrimary: false)
        credentials.allowRemoval = false
        XCTAssertFalse(store.remove(original.id, profileID: owner))
        store.reload()
        XCTAssertEqual(store.servers, [original], "the server ID must remain available for retry")

        XCTAssertTrue(ProfileRetirement.retire(owner))
        XCTAssertFalse(store.upsert(original, profileID: owner, token: "late-token"))
        try Data("invalid".utf8).write(to: registry)
        ProfileRetirement.reloadForTesting()
        ProfileSettings.setActiveProfile(sibling, isPrimary: false)
        XCTAssertFalse(store.upsert(other, profileID: sibling, token: "late-token"))
        XCTAssertFalse(store.remove(other.id, profileID: sibling))
        XCTAssertEqual(credentials.token(forServerID: original.id, profileScope: sibling), "sibling-token")
        XCTAssertEqual(try JSONDecoder().decode([JellyfinServerConfig].self, from: XCTUnwrap(
            ProfileSettings.store(for: sibling).data(forKey: SettingsKey.jellyfinServers)
        )), [other])
    }

    @MainActor
    func testJellyfinConfigurationAdmissionDrainsAfterCredentialPersistence() async throws {
        let owner = profile(), sibling = profile()
        let previousID = ProfileSettings.activeProfileID
        let wasPrimary = ProfileSettings.isPrimaryProfileStore(ProfileSettings.current)
        let oldStorage = JellyfinCredentialStore.storage
        let credentials = TestJellyfinCredentials()
        JellyfinCredentialStore.storage = credentials
        let store = JellyfinServerStore.shared
        defer {
            JellyfinCredentialStore.storage = oldStorage
            for id in [owner, sibling] { UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)") }
            if let previousID { ProfileSettings.setActiveProfile(previousID, isPrimary: wasPrimary) }
            else { ProfileSettings.clearActiveProfile() }
            store.reload()
        }

        ProfileSettings.setActiveProfile(owner, isPrimary: false)
        let server = JellyfinServerConfig(id: "shared-server", displayName: "Jellyfin", baseURLString: "https://jellyfin.example")
        XCTAssertTrue(store.upsert(server, profileID: owner, token: "existing"))
        let drained = expectation(description: "retirement resumed after the save returned")
        let keychain = memoryKeychain([])
        credentials.beforeSave = {
            ProfileDataEraser.erase(profileID: owner, keychain: keychain, scheduleAfterDrain: { _ in drained.fulfill() })
            XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
            XCTAssertFalse(ProfileRetirement.markSwept(owner))
            XCTAssertNotNil(ProfileSettings.store(for: owner).data(forKey: SettingsKey.jellyfinServers))
        }
        XCTAssertFalse(store.upsert(server, profileID: owner, token: "late"))
        await fulfillment(of: [drained], timeout: 5)
        XCTAssertNil(credentials.token(forServerID: server.id, profileScope: owner))

        ProfileSettings.setActiveProfile(sibling, isPrimary: false)
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertNil(ProfileSettings.store(for: owner).object(forKey: SettingsKey.jellyfinServers))
    }

    func testSweepWithNoSettingsDomainErasesOnlyRetiredPayloads() async {
        let owner = profile(), sibling = profile()
        let directory = LastStreamQualityStore.storageDirectoryName
        let ownerKey = "lastStreamQuality.\(owner)"
        let siblingKey = "lastStreamQuality.\(sibling)"
        let bytes = Data("{}".utf8)
        XCTAssertEqual(ProfileDataEraser.settingsDomain(owner)?.isEmpty, true)
        XCTAssertTrue(LargePayloadStore.write(bytes, key: ownerKey, directory: directory))
        XCTAssertTrue(LargePayloadStore.write(bytes, key: siblingKey, directory: directory))

        XCTAssertTrue(ProfileRetirement.retire(owner))
        await ProfileDataEraser.sweepRetiredProfiles(keychain: memoryKeychain([]))

        XCTAssertTrue(ProfileRetirement.pendingSweep().isEmpty)
        XCTAssertNil(LargePayloadStore.read(key: ownerKey, directory: directory))
        XCTAssertEqual(LargePayloadStore.read(key: siblingKey, directory: directory), bytes)
    }

    func testSettingsInspectionDistinguishesMissingDomainFromUnreadableBackingFile() throws {
        let owner = profile()
        let file = root.appendingPathComponent("nuvio.tv.profile.settings.\(owner).plist")
        XCTAssertEqual(ProfileDataEraser.settingsDomain(owner, preferencesDirectory: root)?.isEmpty, true)

        try Data("invalid preferences".utf8).write(to: file)
        XCTAssertNil(ProfileDataEraser.settingsDomain(owner, preferencesDirectory: root))

        // The attempted inspection has no directory to traverse.
        XCTAssertNil(ProfileDataEraser.settingsDomain(owner, preferencesDirectory: file))
    }

    func testJellyfinCleanupKeepsUnreadableConfigPendingAndRetriesExactServer() async throws {
        let owner = profile(), sibling = profile()
        let serverID = "shared-server"
        let settings = ProfileSettings.store(for: owner)
        let config = JellyfinServerConfig(id: serverID, displayName: "Jellyfin", baseURLString: "https://jellyfin.example")
        let key = SettingsKey.jellyfinServers
        let directory = "jellyfinSyncCheckpoints"
        let checkpoint = JellyfinSyncCheckpoints.checkpointKey(profileID: owner, serverID: serverID)
        let page = JellyfinSyncCheckpoints.pageKey(profileID: owner, serverID: serverID, runID: "run", entity: "library", startIndex: 0)
        let siblingPage = JellyfinSyncCheckpoints.pageKey(profileID: sibling, serverID: serverID, runID: "run", entity: "library", startIndex: 0)
        let bytes = Data("{}".utf8)
        let payloadDirectory = LastStreamQualityStore.storageDirectoryName
        let ownerPayload = "lastStreamQuality.\(owner)"
        let siblingPayload = "lastStreamQuality.\(sibling)"
        defer {
            UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(owner)")
            for key in [checkpoint, page, siblingPage] { LargePayloadStore.remove(key: key, directory: directory) }
        }
        for key in [checkpoint, page, siblingPage] {
            XCTAssertTrue(LargePayloadStore.write(bytes, key: key, directory: directory))
        }
        XCTAssertTrue(LargePayloadStore.write(bytes, key: ownerPayload, directory: payloadDirectory))
        XCTAssertTrue(LargePayloadStore.write(bytes, key: siblingPayload, directory: payloadDirectory))
        settings.set("unreadable", forKey: key)
        let keychain = memoryKeychain(["\(serverID).\(owner)", "\(serverID).\(sibling)"])
        XCTAssertTrue(ProfileRetirement.retire(owner))
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        XCTAssertEqual(settings.string(forKey: key), "unreadable")
        XCTAssertEqual(LargePayloadStore.read(key: page, directory: directory), bytes)
        XCTAssertNil(LargePayloadStore.read(key: ownerPayload, directory: payloadDirectory))
        XCTAssertEqual(LargePayloadStore.read(key: siblingPayload, directory: payloadDirectory), bytes)

        settings.set(try JSONEncoder().encode([config]), forKey: key)
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertTrue(ProfileRetirement.pendingSweep().isEmpty)
        XCTAssertNil(LargePayloadStore.read(key: checkpoint, directory: directory))
        XCTAssertNil(LargePayloadStore.read(key: page, directory: directory))
        XCTAssertEqual(LargePayloadStore.read(key: siblingPage, directory: directory), bytes)
        XCTAssertTrue(ProfileDataEraser.ownedKeychainItems(profileID: owner, keychain: keychain)?.isEmpty == true)
        XCTAssertTrue(ProfileDataEraser.ownedKeychainItems(profileID: sibling, keychain: keychain)?.isEmpty == false)
    }

    @MainActor
    func testSMBScanCompletionPreservesEditsAndSiblingIndex() throws {
        let owner = profile(), sibling = profile()
        let previousID = ProfileSettings.activeProfileID
        let wasPrimary = ProfileSettings.isPrimaryProfileStore(ProfileSettings.current)
        let store = SMBServerStore.shared
        let index = SMBLibraryIndex.shared
        defer {
            for id in [owner, sibling] {
                UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)")
                LargePayloadStore.remove(key: SMBLibraryIndex.storageKey(for: id), directory: SMBLibraryIndex.storageDirectoryName)
            }
            if let previousID { ProfileSettings.setActiveProfile(previousID, isPrimary: wasPrimary) }
            else { ProfileSettings.clearActiveProfile() }
            store.reload()
            index.reload()
        }

        let original = SMBServerConfig(id: "same-server", displayName: "Owner", host: "owner.test", selectedShares: ["Movies"])
        let ownerTitle = SMBIndexedTitle(contentId: "tt1000001", type: "movie", year: 2020, files: [])
        let siblingTitle = SMBIndexedTitle(contentId: "tt1000002", type: "movie", year: 2021, files: [])
        let finished = Date(timeIntervalSince1970: 1234)
        ProfileSettings.setActiveProfile(owner, isPrimary: false)
        XCTAssertTrue(store.upsert(original, profileID: owner))
        XCTAssertTrue(store.recordScan(for: original, profileID: owner, titles: [ownerTitle], completedAt: finished))
        let captured = try XCTUnwrap(store.server(id: original.id))

        var edited = original
        edited.selectedShares = ["New share"]
        // A scan finishing while Settings is open must not make a legitimate edit stale.
        XCTAssertTrue(store.upsert(edited, profileID: owner, replacing: original))
        XCTAssertEqual(store.server(id: original.id)?.lastScanDate, finished)
        XCTAssertFalse(store.recordScan(for: captured, profileID: owner, titles: [siblingTitle], completedAt: Date()))
        XCTAssertEqual(store.server(id: original.id)?.selectedShares, ["New share"])
        XCTAssertEqual(index.titles(), [ownerTitle])

        ProfileSettings.setActiveProfile(sibling, isPrimary: false)
        XCTAssertTrue(index.titles().isEmpty)
        let other = SMBServerConfig(id: original.id, displayName: "Sibling", host: "sibling.test", selectedShares: ["Other"])
        XCTAssertTrue(store.upsert(other, profileID: sibling))
        XCTAssertTrue(store.recordScan(for: other, profileID: sibling, titles: [siblingTitle], completedAt: finished))
        XCTAssertFalse(store.recordScan(for: captured, profileID: owner, titles: [], completedAt: Date()))
        XCTAssertFalse(store.remove(captured, profileID: owner))
        XCTAssertEqual(store.server(id: other.id)?.host, other.host)
        XCTAssertEqual(index.titles(), [siblingTitle])
        XCTAssertEqual(try JSONDecoder().decode([String: [SMBIndexedTitle]].self, from: XCTUnwrap(
            LargePayloadStore.read(key: SMBLibraryIndex.storageKey(for: owner), directory: SMBLibraryIndex.storageDirectoryName)
        ))[original.id], [ownerTitle])
    }

    @MainActor
    func testSMBConfigurationAndIndexRejectRetiredOrUnreadableAuthority() throws {
        let owner = profile(), sibling = profile()
        let previousID = ProfileSettings.activeProfileID
        let wasPrimary = ProfileSettings.isPrimaryProfileStore(ProfileSettings.current)
        let store = SMBServerStore.shared
        defer {
            for id in [owner, sibling] { UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)") }
            if let previousID { ProfileSettings.setActiveProfile(previousID, isPrimary: wasPrimary) }
            else { ProfileSettings.clearActiveProfile() }
            store.reload()
            SMBLibraryIndex.shared.reload()
        }

        let server = SMBServerConfig(id: "server", displayName: "SMB", host: "smb.test")
        ProfileSettings.setActiveProfile(sibling, isPrimary: false)
        XCTAssertTrue(store.upsert(server, profileID: sibling))
        let siblingSuite = ProfileSettings.store(for: sibling)
        let saved = try XCTUnwrap(siblingSuite.data(forKey: SettingsKey.smbServers))
        ProfileSettings.setActiveProfile(owner, isPrimary: false)
        XCTAssertTrue(ProfileRetirement.retire(owner))
        XCTAssertFalse(store.upsert(server, profileID: owner, password: "late"))
        XCTAssertFalse(store.recordScan(for: server, profileID: owner, titles: [], completedAt: Date()))
        XCTAssertNil(ProfileSettings.store(for: owner).object(forKey: SettingsKey.smbServers))

        ProfileSettings.setActiveProfile(sibling, isPrimary: false)
        let validRegistry = try Data(contentsOf: registry)
        defer {
            try? validRegistry.write(to: registry)
            ProfileRetirement.reloadForTesting()
        }
        try Data("invalid".utf8).write(to: registry)
        ProfileRetirement.reloadForTesting()
        XCTAssertFalse(store.upsert(server, profileID: sibling, password: "late"))
        XCTAssertFalse(store.remove(server, profileID: sibling))
        XCTAssertEqual(siblingSuite.data(forKey: SettingsKey.smbServers), saved)
    }

    func testSMBRetirementRetriesExactCredentialAndVerifiesIndex() async throws {
        let owner = profile(), sibling = profile()
        let serverID = "same.server"
        let ownerAccount = "\(serverID).\(owner)", siblingAccount = "\(serverID).\(sibling)"
        let directory = SMBLibraryIndex.storageDirectoryName
        let keys = [owner, sibling].map { SMBLibraryIndex.storageKey(for: $0) }
        let data = Data("{}".utf8)
        defer { for key in keys { LargePayloadStore.remove(key: key, directory: directory) } }
        for key in keys { XCTAssertTrue(LargePayloadStore.write(data, key: key, directory: directory)) }

        var accounts: Set<String> = [ownerAccount, siblingAccount]
        var allowDelete = false
        let keychain = ProfileDataEraser.Keychain(
            accounts: { $0 == SMBCredentialStore.service ? Array(accounts) : [] },
            delete: { service, account in
                XCTAssertEqual(service, SMBCredentialStore.service)
                XCTAssertEqual(account, ownerAccount)
                guard allowDelete else { return false }
                accounts.remove(account)
                return true
            }
        )
        XCTAssertTrue(ProfileRetirement.retire(owner))
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        XCTAssertEqual(accounts, [ownerAccount, siblingAccount])

        allowDelete = true
        await ProfileDataEraser.sweepRetiredProfiles(
            keychain: keychain,
            payloadKeys: { $0 == directory ? nil : LargePayloadStore.keysIfReadable(directory: $0) },
            settingsDomain: { _ in [:] }
        )
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        XCTAssertEqual(accounts, [siblingAccount])

        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertTrue(ProfileRetirement.pendingSweep().isEmpty)
        XCTAssertNil(LargePayloadStore.read(key: keys[0], directory: directory))
        XCTAssertEqual(LargePayloadStore.read(key: keys[1], directory: directory), data)
    }

    @MainActor
    func testPlexDiscoveryAndSessionResultsKeepTheirCapturedOwner() async throws {
        let owner = profile(), sibling = profile()
        let previousID = ProfileSettings.activeProfileID
        let wasPrimary = ProfileSettings.isPrimaryProfileStore(ProfileSettings.current)
        let store = PlexServerStore.shared
        defer {
            for id in [owner, sibling] { UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)") }
            if let previousID { ProfileSettings.setActiveProfile(previousID, isPrimary: wasPrimary) }
            else { ProfileSettings.clearActiveProfile() }
            store.reload()
        }
        func resource(_ name: String) -> PlexResource {
            PlexResource(name: name, clientIdentifier: "server", accessToken: nil, isOwned: true, connections: [])
        }

        ProfileSettings.setActiveProfile(owner, isPrimary: false)
        let operation = try XCTUnwrap(store.operation(for: owner))
        let old = try XCTUnwrap(store.beginDiscovery(for: operation))
        let latest = try XCTUnwrap(store.beginDiscovery(for: operation))
        XCTAssertTrue(store.merge([resource("Current")], operation: operation, discovery: latest))
        XCTAssertFalse(store.merge([resource("Out of order")], operation: operation, discovery: old))
        XCTAssertTrue(store.updateServer("server", operation: operation) { $0.selectedLibraryIDs = ["movies"]; return true })
        let discovery = try XCTUnwrap(store.beginDiscovery(for: operation))
        XCTAssertTrue(store.updateServer("server", operation: operation) { $0.selectedLibraryIDs = ["new choice"]; return true })
        XCTAssertTrue(store.merge([resource("Renamed")], operation: operation, discovery: discovery))
        XCTAssertEqual(store.server(id: "server")?.selectedLibraryIDs, ["new choice"])

        let directory = PlexLibraryIndex.storageDirectoryName
        let manifest = "plexLibraryIndex.v2|\(owner)|servers"
        let corrupt = Data("unreadable".utf8)
        XCTAssertTrue(LargePayloadStore.write(corrupt, key: manifest, directory: directory, owner: owner))
        defer {
            LargePayloadStore.remove(key: manifest, directory: directory)
            PlexLibraryIndex.shared.reload()
        }
        let server = try XCTUnwrap(store.server(id: "server"))
        let removed = await PlexSessionManager.shared.remove(server, operation: operation)
        XCTAssertFalse(removed)
        XCTAssertEqual(store.server(id: "server"), server, "failed index inspection must preserve its server identifier")
        XCTAssertEqual(LargePayloadStore.read(key: manifest, directory: directory), corrupt)

        ProfileSettings.setActiveProfile(sibling, isPrimary: false)
        let siblingOperation = try XCTUnwrap(store.operation(for: sibling))
        let siblingDiscovery = try XCTUnwrap(store.beginDiscovery(for: siblingOperation))
        XCTAssertTrue(store.merge([resource("Sibling")], operation: siblingOperation, discovery: siblingDiscovery))
        XCTAssertFalse(store.updateServer("server", operation: operation) { _ in XCTFail("stale mutation ran"); return true })
        XCTAssertNil(store.setAccount(name: "Late sign-in", token: "late", ownerToken: true, operation: operation))
        XCTAssertEqual(store.server(id: "server")?.displayName, "Sibling")

        ProfileSettings.setActiveProfile(owner, isPrimary: false)
        ProfileContextGeneration.advance()
        XCTAssertFalse(store.isCurrent(operation))
        let sameProfile = try XCTUnwrap(store.operation(for: owner))
        let pending = try XCTUnwrap(store.beginDiscovery(for: sameProfile))
        let newAccount = try XCTUnwrap(store.beginAccountChange(profileID: owner))
        XCTAssertFalse(store.merge([resource("Old account")], operation: sameProfile, discovery: pending))
        XCTAssertTrue(ProfileRetirement.retire(owner))
        XCTAssertFalse(store.updateServer("server", operation: newAccount) { _ in XCTFail("retired mutation ran"); return true })

        let validRegistry = try Data(contentsOf: registry)
        defer {
            try? validRegistry.write(to: registry)
            ProfileRetirement.reloadForTesting()
        }
        ProfileSettings.setActiveProfile(sibling, isPrimary: false)
        let live = try XCTUnwrap(store.operation(for: sibling))
        try Data("invalid".utf8).write(to: registry)
        ProfileRetirement.reloadForTesting()
        XCTAssertFalse(store.updateServer("server", operation: live) { _ in XCTFail("write without authority ran"); return true })
    }

    func testPlexRetirementRetriesExactAccountsAndIndex() async throws {
        let owner = profile(), sibling = profile()
        let directory = PlexLibraryIndex.storageDirectoryName
        let keys = [owner, sibling].map { "plexLibraryIndex.v2|\($0)|library|machine|library" }
        let settingsKey = SettingsKey.plexServers
        let config = PlexServerConfig(id: "machine", displayName: "Plex")
        let bytes = try JSONEncoder().encode([config])
        for id in [owner, sibling] { ProfileSettings.store(for: id).set(bytes, forKey: settingsKey) }
        defer {
            for id in [owner, sibling] { UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)") }
            for key in keys { LargePayloadStore.remove(key: key, directory: directory) }
        }
        for key in keys { XCTAssertTrue(LargePayloadStore.write(Data("[]".utf8), key: key, directory: directory)) }

        let owned = Set(["account", "owner", "server.machine"].map { "\($0).\(owner)" })
        let retained = Set(["account", "owner", "server.machine"].map { "\($0).\(sibling)" })
        var accounts = owned.union(retained)
        var allowRemoval = false
        let keychain = ProfileDataEraser.Keychain(
            accounts: { $0 == PlexCredentialStore.service ? Array(accounts) : [] },
            delete: { service, account in
                XCTAssertEqual(service, PlexCredentialStore.service)
                XCTAssertTrue(owned.contains(account))
                guard allowRemoval else { return false }
                accounts.remove(account)
                return true
            }
        )
        XCTAssertTrue(ProfileRetirement.retire(owner))
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        XCTAssertEqual(accounts, owned.union(retained))
        allowRemoval = true
        await ProfileDataEraser.sweepRetiredProfiles(
            keychain: keychain, payloadKeys: { $0 == directory ? nil : LargePayloadStore.keysIfReadable(directory: $0) },
            settingsDomain: { _ in [:] }
        )
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [owner])
        XCTAssertEqual(accounts, retained)
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] })
        XCTAssertTrue(ProfileRetirement.pendingSweep().isEmpty)
        XCTAssertNil(ProfileSettings.store(for: owner).object(forKey: settingsKey))
        XCTAssertEqual(ProfileSettings.store(for: sibling).data(forKey: settingsKey), bytes)
        XCTAssertNil(LargePayloadStore.read(key: keys[0], directory: directory))
        XCTAssertNotNil(LargePayloadStore.read(key: keys[1], directory: directory))
    }

    private func snapshotURL(for id: String, at location: FileManager.SearchPathDirectory) throws -> URL {
        let base = try XCTUnwrap(FileManager.default.urls(for: location, in: .userDomainMask).first)
        let parent = location == .documentDirectory ? base : base.appendingPathComponent("Nuvio", isDirectory: true)
        let key = "\(ContinueWatchingStore.baseKey).\(id)"
        let name = Data(key.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        return parent.appendingPathComponent(ContinueWatchingStore.storageDirectoryName, isDirectory: true)
            .appendingPathComponent("\(name).json")
    }

    private func writeSnapshot(to url: URL, bytes: Data = Data("[]".utf8)) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: url, options: .atomic)
    }

    func testSweepErasesContinueWatchingFromCurrentAndLegacyStorageOnlyForRetiredProfile() async throws {
        let retired = profile()
        let sibling = profile()
        let locations: [FileManager.SearchPathDirectory] = [.cachesDirectory, .applicationSupportDirectory, .documentDirectory]
        let owned = try locations.map { try snapshotURL(for: retired, at: $0) }
        let kept = try locations.map { try snapshotURL(for: sibling, at: $0) }
        let main = try snapshotURL(for: Profile.mainID, at: .documentDirectory)
        let originalMain: Data?
        do {
            originalMain = try Data(contentsOf: main)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            originalMain = nil
        }
        let staged = owned[0].appendingPathExtension("pending-17")
        let unrelated = owned[0].appendingPathExtension("pending-backup")
        let defaults = UserDefaults.standard
        let snapshotKey = "\(ContinueWatchingStore.baseKey).\(retired)"
        let resumeKey = "\(snapshotKey).episodeResumePoints.v1"
        let ledgerKey = "\(WatchProgressLedger.baseKey).\(retired)"
        let preferenceKeys = [
            snapshotKey, "\(snapshotKey).userDefaultsFallback", resumeKey, ledgerKey,
            "nuvio.tv.continueWatching.dismissedKeys.\(retired)", "nuvio.tv.collectionPlaybackOrigin.v1.\(retired)",
        ]
        let remoteKey = RemoteContinueWatchingRowCache.key(profileId: retired, source: "TRAKT")
        let siblingRemoteKey = RemoteContinueWatchingRowCache.key(profileId: sibling, source: "TRAKT")
        let bytes = Data("[]".utf8)
        defer {
            for url in owned + kept + [staged, unrelated] { try? FileManager.default.removeItem(at: url) }
            if let originalMain {
                try? originalMain.write(to: main, options: .atomic)
            } else {
                try? FileManager.default.removeItem(at: main)
            }
            preferenceKeys.forEach { defaults.removeObject(forKey: $0) }
            LargePayloadStore.remove(key: resumeKey, directory: "EpisodeResumePoints")
            LargePayloadStore.remove(key: ledgerKey, directory: WatchProgressLedger.storageDirectoryName)
            LargePayloadStore.remove(key: remoteKey, directory: "RemoteContinueWatchingRow")
            LargePayloadStore.remove(key: siblingRemoteKey, directory: "RemoteContinueWatchingRow")
        }
        for url in owned + kept + [staged, unrelated, main] { try writeSnapshot(to: url) }
        preferenceKeys.forEach { defaults.set(bytes, forKey: $0) }
        defaults.set(true, forKey: "\(snapshotKey).userDefaultsFallback")
        defaults.set(["tt0000001"], forKey: "nuvio.tv.continueWatching.dismissedKeys.\(retired)")
        XCTAssertTrue(LargePayloadStore.write(bytes, key: resumeKey, directory: "EpisodeResumePoints"))
        XCTAssertTrue(LargePayloadStore.write(bytes, key: ledgerKey, directory: WatchProgressLedger.storageDirectoryName))
        let remoteRow = Data(#"{"savedAt":0,"items":[]}"#.utf8)
        XCTAssertTrue(LargePayloadStore.write(remoteRow, key: remoteKey, directory: "RemoteContinueWatchingRow"))
        XCTAssertTrue(LargePayloadStore.write(remoteRow, key: siblingRemoteKey, directory: "RemoteContinueWatchingRow"))
        XCTAssertTrue(ProfileRetirement.retire(retired))

        await ProfileDataEraser.sweepRetiredProfiles(keychain: memoryKeychain([]), settingsDomain: { _ in [:] })

        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertTrue(ProfileRetirement.isRetired(retired))
        for url in owned + [staged] { XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), url.path) }
        for url in kept + [unrelated, main] { XCTAssertEqual(try Data(contentsOf: url), bytes, url.path) }
        for key in preferenceKeys { XCTAssertNil(defaults.object(forKey: key), key) }
        XCTAssertNil(LargePayloadStore.read(key: resumeKey, directory: "EpisodeResumePoints"))
        XCTAssertNil(LargePayloadStore.read(key: ledgerKey, directory: WatchProgressLedger.storageDirectoryName))
        XCTAssertNil(LargePayloadStore.read(key: remoteKey, directory: "RemoteContinueWatchingRow"))
        XCTAssertEqual(LargePayloadStore.read(key: siblingRemoteKey, directory: "RemoteContinueWatchingRow"), remoteRow)
    }

    func testContinueWatchingSweepRetriesFailedRemovalAndFailedInventory() async throws {
        let retired = profile()
        let support = try snapshotURL(for: retired, at: .applicationSupportDirectory)
        let documents = try snapshotURL(for: retired, at: .documentDirectory)
        let fileManager = RefusingSnapshotFileManager()
        defer { try? FileManager.default.removeItem(at: support) }
        try writeSnapshot(to: support)
        XCTAssertTrue(ProfileRetirement.retire(retired))
        let keychain = memoryKeychain([])

        fileManager.refusedRemoval = support
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] },
                                                     continueWatchingFileManager: fileManager)
        XCTAssertTrue(FileManager.default.fileExists(atPath: support.path))
        ProfileRetirement.reloadForTesting()
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [retired])

        fileManager.refusedRemoval = nil
        // An empty but unreadable legacy directory still prevents verification.
        let directory = documents.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileManager.refusedInventory = directory
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] },
                                                     continueWatchingFileManager: fileManager)
        XCTAssertFalse(FileManager.default.fileExists(atPath: support.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: documents.path))
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [retired])

        fileManager.refusedInventory = nil
        await ProfileDataEraser.sweepRetiredProfiles(keychain: keychain, settingsDomain: { _ in [:] },
                                                     continueWatchingFileManager: fileManager)
        XCTAssertEqual(ProfileRetirement.pendingSweep(), [])
        XCTAssertTrue(ProfileRetirement.isRetired(retired))
    }

    private final class RefusingSnapshotFileManager: FileManager, @unchecked Sendable {
        var refusedRemoval: URL?
        var refusedInventory: URL?

        override func removeItem(at url: URL) throws {
            if url.path == refusedRemoval?.path { throw CocoaError(.fileWriteNoPermission) }
            try super.removeItem(at: url)
        }

        override func contentsOfDirectory(
            at url: URL, includingPropertiesForKeys keys: [URLResourceKey]?,
            options mask: FileManager.DirectoryEnumerationOptions = []
        ) throws -> [URL] {
            if url.path == refusedInventory?.path { throw CocoaError(.fileReadNoPermission) }
            return try super.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: mask)
        }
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

        XCTAssertFalse(ProfileRetirement.markSwept(kids), "completion requires a sweep reservation")
        XCTAssertTrue(ProfileRetirement.beginSweep(kids, whenDrained: {}))
        XCTAssertTrue(ProfileRetirement.markSwept(kids))
        ProfileRetirement.endSweep(kids)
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
        XCTAssertFalse(ProfileRetirement.commit(owner: id, write: {
            XCTFail("unavailable retirement authority must close admission")
            return true
        }, undo: { XCTFail("a rejected write cannot require compensation") }))
        XCTAssertFalse(SurpriseMeFeedback().save(profileID: id))
        XCTAssertFalse(AIHomeCatalogs.saveCache(nil, profileID: id))
        XCTAssertFalse(SurpriseMeAIKeyStore.save("test-key", for: .deepSeek, profileScope: id))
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
