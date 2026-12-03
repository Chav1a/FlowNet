import Security
import XCTest
@testable import NuvioTV

/// Fork (FlowNet TV): independent local profiles. Main is created on first launch and can't be
/// deleted; other profiles get ids that are never reused, start empty, and take everything they
/// kept with them when deleted.
@MainActor
final class FlowNetProfileTests: XCTestCase {
    private static let preferencesProfilesKey = "flownet.profiles.preferences.v1"
    private static let standardKeys = [
        "nuvio.profiles", preferencesProfilesKey, "nuvio.active_profile_id", "nuvio.lastActiveProfileId"
    ]

    private var tempDir: URL!
    private var savedValues: [String: Any] = [:]
    private var touchedProfileIDs: Set<String> = [Profile.mainID]
    private let savedSettingsID = ProfileSettings.activeProfileID
    private let savedSettingsPrimary = ProfileSettings.current.object(forKey: "nuvio.tv.profile.settings.isPrimary")
    private let savedContinueWatchingID = ContinueWatchingStore.activeProfileId
    private let savedLibraryID = LibraryStore.activeProfileId
    private let savedWatchedID = WatchedStore.activeProfileId
    private let savedCollectionsID = CollectionsStore.activeProfileId

    override func setUpWithError() throws {
        try super.setUpWithError()
        for key in Self.standardKeys {
            savedValues[key] = UserDefaults.standard.object(forKey: key)
            UserDefaults.standard.removeObject(forKey: key)
        }
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("flownet-profiles-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let savedSettingsID {
            ProfileSettings.setActiveProfile(savedSettingsID, isPrimary: savedSettingsPrimary as? Bool)
        } else {
            ProfileSettings.clearActiveProfile()
        }
        ContinueWatchingStore.setActiveProfile(savedContinueWatchingID)
        LibraryStore.setActiveProfile(savedLibraryID)
        WatchedStore.setActiveProfile(savedWatchedID)
        CollectionsStore.setActiveProfile(savedCollectionsID)
        for id in touchedProfileIDs {
            ContinueWatchingStore.eraseProfile(id)
            LibraryStore.eraseProfile(id)
            UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)")
        }
        for key in Self.standardKeys {
            if let value = savedValues[key] {
                UserDefaults.standard.set(value, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        try? FileManager.default.removeItem(at: tempDir)
        try super.tearDownWithError()
    }

    private func makeViewModel() throws -> (ProfileManager, ProfileViewModel) {
        let manager = try ProfileManager(baseDir: tempDir.path, readPin: { _ in nil })
        return (manager, ProfileViewModel(profileManager: manager))
    }

    private func createProfile(_ name: String, in manager: ProfileManager) throws -> Profile {
        let profile = try manager.createProfile(input: CreateProfileInput(name: name))
        touchedProfileIDs.insert(profile.id)
        return profile
    }

    func testFirstLaunchCreatesMainAndOpensIt() throws {
        let (_, viewModel) = try makeViewModel()

        XCTAssertEqual(viewModel.profiles.map(\.id), [Profile.mainID])
        XCTAssertEqual(viewModel.profiles.first?.name, "Main")
        XCTAssertEqual(viewModel.profiles.first?.isMain, true)
        XCTAssertEqual(viewModel.activeProfile?.id, Profile.mainID)
        XCTAssertEqual(ProfileSettings.activeProfileID, Profile.mainID)
        // A restart finds Main again, once.
        let (_, reloaded) = try makeViewModel()
        XCTAssertEqual(reloaded.profiles.map(\.id), [Profile.mainID])
    }

    func testFreshInstallSelectsWritableFileStorage() throws {
        let directory = tempDir.appendingPathComponent("primary")
        let manager = try ProfileManager.openProfileStorage(in: [directory])
        let viewModel = ProfileViewModel(profileManager: manager)

        XCTAssertEqual(viewModel.profiles.map(\.id), [Profile.mainID])
        let list = directory.appendingPathComponent("nuvio-profiles.json")
        XCTAssertFalse(try Data(contentsOf: list).isEmpty)
    }

    func testResolverDoesNotFallBackToPreferencesAfterFailedInspection() throws {
        let fallback = tempDir.appendingPathComponent("fallback")
        let fallbackManager = try ProfileManager(baseDir: fallback.path)
        try fallbackManager.ensureMainProfile()
        _ = try createProfile("Guest", in: fallbackManager)
        let mirror = try XCTUnwrap(UserDefaults.standard.data(forKey: "nuvio.profiles"))

        let unavailable = tempDir.appendingPathComponent("unavailable")
        let list = unavailable.appendingPathComponent("nuvio-profiles.json")
        try FileManager.default.createDirectory(at: list, withIntermediateDirectories: true)
        XCTAssertThrowsError(try ProfileManager.openProfileStorage(in: [unavailable]))
        XCTAssertThrowsError(try ProfileManager.openProfileStorage(in: [unavailable, fallback]))
        XCTAssertEqual(UserDefaults.standard.data(forKey: "nuvio.profiles"), mirror)

        try FileManager.default.removeItem(at: unavailable)
        let recovered = try ProfileManager.openProfileStorage(in: [unavailable, fallback])
        XCTAssertEqual(try recovered.getProfiles().map(\.name), ["Main", "Guest"])
    }

    func testEarlierFileRemainsPrimaryAcrossReopenWithAnOlderCopy() throws {
        let primary = tempDir.appendingPathComponent("primary")
        let older = tempDir.appendingPathComponent("older")
        let manager = try ProfileManager(baseDir: primary.path)
        try manager.ensureMainProfile()
        try FileManager.default.createDirectory(at: older, withIntermediateDirectories: true)
        let oldList = older.appendingPathComponent("nuvio-profiles.json")
        let oldBytes = try Data(contentsOf: primary.appendingPathComponent("nuvio-profiles.json"))
        try oldBytes.write(to: oldList)

        let selected = try ProfileManager.openProfileStorage(in: [primary, older])
        let guest = try createProfile("Guest", in: selected)
        let reopened = try ProfileManager.openProfileStorage(in: [primary, older])
        XCTAssertEqual(try reopened.getProfiles().map(\.id), [Profile.mainID, guest.id])
        XCTAssertEqual(try Data(contentsOf: oldList), oldBytes)
    }

    func testSelectedFileDisappearanceBlocksWritesUntilTheFileReturns() throws {
        let original = try ProfileManager(baseDir: tempDir.path)
        try original.ensureMainProfile()
        let guest = try createProfile("Guest", in: original)
        let selected = try ProfileManager.openProfileStorage(in: [tempDir])
        let viewModel = ProfileViewModel(profileManager: selected)
        let list = tempDir.appendingPathComponent("nuvio-profiles.json")
        let bytes = try Data(contentsOf: list)
        let mirror = UserDefaults.standard.data(forKey: "nuvio.profiles")

        try FileManager.default.removeItem(at: list)
        viewModel.loadProfiles()
        XCTAssertNotNil(viewModel.profileLoadError)
        XCTAssertFalse(viewModel.canAddProfile)
        XCTAssertThrowsError(try selected.ensureMainProfile())
        XCTAssertThrowsError(try selected.updateProfileName(id: guest.id, name: "Replacement"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: list.path))
        XCTAssertEqual(UserDefaults.standard.data(forKey: "nuvio.profiles"), mirror)

        try bytes.write(to: list, options: .atomic)
        viewModel.loadProfiles()
        XCTAssertNil(viewModel.profileLoadError)
        XCTAssertEqual(viewModel.profiles.map(\.id), [Profile.mainID, guest.id])
    }

    func testColdStartDoesNotPromoteAnOlderFileMirror() throws {
        let directory = tempDir.appendingPathComponent("primary")
        let manager = try ProfileManager.openProfileStorage(in: [directory])
        try manager.ensureMainProfile()
        let oldMirror = try XCTUnwrap(UserDefaults.standard.data(forKey: "nuvio.profiles"))
        let guest = try createProfile("Guest", in: manager)
        let list = directory.appendingPathComponent("nuvio-profiles.json")
        let newerBytes = try Data(contentsOf: list)
        XCTAssertNotEqual(newerBytes, oldMirror)

        // Model a file update whose defaults mirror is still old, then make the
        // primary file absent at every candidate without destroying its bytes.
        UserDefaults.standard.set(oldMirror, forKey: "nuvio.profiles")
        let savedFile = tempDir.appendingPathComponent("saved-list.json")
        try FileManager.default.moveItem(at: list, to: savedFile)
        let fallback = tempDir.appendingPathComponent("fallback")
        XCTAssertThrowsError(try ProfileManager.openProfileStorage(in: [directory, fallback])) { error in
            XCTAssertEqual(error as? ProfileManagerError, .unverifiedProfileStorage)
        }
        XCTAssertEqual(UserDefaults.standard.data(forKey: "nuvio.profiles"), oldMirror)
        XCTAssertNil(UserDefaults.standard.object(forKey: Self.preferencesProfilesKey))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fallback.path))
        XCTAssertEqual(try Data(contentsOf: savedFile), newerBytes)
        XCTAssertFalse(ProfileRetirement.isRetired(guest.id))

        try FileManager.default.moveItem(at: savedFile, to: list)
        let recovered = try ProfileManager.openProfileStorage(in: [directory, fallback])
        XCTAssertEqual(try recovered.getProfiles().map(\.id), [Profile.mainID, guest.id])
    }

    func testAuthoritativePreferencesListReopensAfterVerifiedFileAbsence() throws {
        let manager = try ProfileManager.openProfileStorage(in: [])
        try manager.ensureMainProfile()
        let guest = try createProfile("Guest", in: manager)
        let saved = try XCTUnwrap(UserDefaults.standard.data(forKey: Self.preferencesProfilesKey))
        XCTAssertNil(UserDefaults.standard.object(forKey: "nuvio.profiles"))

        let candidate = tempDir.appendingPathComponent("new")
        let reopened = try ProfileManager.openProfileStorage(in: [candidate])
        XCTAssertEqual(try reopened.getProfiles().map(\.id), [Profile.mainID, guest.id])
        XCTAssertEqual(UserDefaults.standard.data(forKey: Self.preferencesProfilesKey), saved)
        XCTAssertFalse(FileManager.default.fileExists(atPath: candidate.path))
    }

    func testColdStartPreservesFileAndPreferencesWhenBothClaimAuthority() throws {
        let directory = tempDir.appendingPathComponent("primary")
        let fileBacked = try ProfileManager.openProfileStorage(in: [directory])
        try fileBacked.ensureMainProfile()
        let list = directory.appendingPathComponent("nuvio-profiles.json")
        let saved = try Data(contentsOf: list)
        UserDefaults.standard.set(saved, forKey: Self.preferencesProfilesKey)

        XCTAssertThrowsError(try ProfileManager.openProfileStorage(in: [directory])) { error in
            XCTAssertEqual(error as? ProfileManagerError, .unverifiedProfileStorage)
        }
        XCTAssertEqual(try Data(contentsOf: list), saved)
        XCTAssertEqual(UserDefaults.standard.data(forKey: Self.preferencesProfilesKey), saved)
    }

    private func assertActiveProfile(_ id: String?, in viewModel: ProfileViewModel,
                                     file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(viewModel.activeProfile?.id, id, file: file, line: line)
        XCTAssertEqual(ProfileSettings.activeProfileID, id, file: file, line: line)
        XCTAssertEqual(ContinueWatchingStore.activeProfileId, id, file: file, line: line)
        XCTAssertEqual(LibraryStore.activeProfileId, id, file: file, line: line)
        XCTAssertEqual(WatchedStore.activeProfileId, id, file: file, line: line)
        XCTAssertEqual(CollectionsStore.activeProfileId, id, file: file, line: line)
        if id == nil {
            XCTAssertTrue(ProfileSettings.current === UserDefaults.standard, file: file, line: line)
        }
    }

    func testRememberedProtectedProfileStaysNeutralUntilCorrectPIN() throws {
        var pins: [String: String] = [:]
        let manager = try ProfileManager(baseDir: tempDir.path, readPin: { pins[$0] })
        try manager.ensureMainProfile()
        let kids = try createProfile("Kids", in: manager)
        pins[kids.id] = "1234"
        try manager.switchProfile(id: kids.id, pin: "1234")

        var publicationOwners: [String?] = []
        let viewModel = ProfileViewModel(profileManager: manager) { publicationOwners.append($0) }
        assertActiveProfile(nil, in: viewModel)
        XCTAssertEqual(publicationOwners, [nil])

        viewModel.requestSwitch(to: kids)
        viewModel.verifyAndSwitch(pin: "4321")
        viewModel.loadProfiles()
        viewModel.loadActiveProfile()
        assertActiveProfile(nil, in: viewModel)
        XCTAssertTrue(publicationOwners.allSatisfy { $0 == nil })

        viewModel.verifyAndSwitch(pin: "1234")
        assertActiveProfile(kids.id, in: viewModel)
        XCTAssertEqual(publicationOwners.compactMap { $0 }, [kids.id])
        viewModel.loadProfiles()
        assertActiveProfile(kids.id, in: viewModel)
    }

    func testUnavailablePINLookupKeepsRememberedProfileNeutral() throws {
        var unavailable = false
        let manager = try ProfileManager(baseDir: tempDir.path, readPin: { _ in
            if unavailable { throw CocoaError(.fileReadNoPermission) }
            return nil
        })
        try manager.ensureMainProfile()
        let guest = try createProfile("Guest", in: manager)
        try manager.switchProfile(id: guest.id)
        unavailable = true

        var publicationOwners: [String?] = []
        let viewModel = ProfileViewModel(profileManager: manager) { publicationOwners.append($0) }
        assertActiveProfile(nil, in: viewModel)
        XCTAssertEqual(publicationOwners, [nil])
        XCTAssertThrowsError(try manager.switchProfile(id: Profile.mainID))

        unavailable = false
        viewModel.loadActiveProfile()
        assertActiveProfile(guest.id, in: viewModel)
        XCTAssertEqual(publicationOwners.compactMap { $0 }, [guest.id])
    }

    func testProtectedMainWithMissingPINRemainsLocked() throws {
        let main = Profile(id: Profile.mainID, name: "Main", isPinProtected: true)
        let data = try JSONEncoder().encode([StoredProfile(from: main)])
        try data.write(to: tempDir.appendingPathComponent("nuvio-profiles.json"), options: .atomic)
        let manager = try ProfileManager(baseDir: tempDir.path, readPin: { _ in nil })
        var publicationOwners: [String?] = []
        let viewModel = ProfileViewModel(profileManager: manager) { publicationOwners.append($0) }

        assertActiveProfile(nil, in: viewModel)
        XCTAssertThrowsError(try manager.switchProfile(id: main.id, pin: "1234"))
        viewModel.requestSwitch(to: main)
        viewModel.verifyAndSwitch(pin: "1234")

        assertActiveProfile(nil, in: viewModel)
        XCTAssertTrue(publicationOwners.allSatisfy { $0 == nil })
        XCTAssertTrue(try XCTUnwrap(manager.getProfiles().first).isPinProtected)
        XCTAssertNil(UserDefaults.standard.string(forKey: "nuvio.active_profile_id"))
    }

    func testRememberedUnprotectedProfileAutomaticallyActivates() throws {
        let manager = try ProfileManager(baseDir: tempDir.path, readPin: { _ in nil })
        try manager.ensureMainProfile()
        let guest = try createProfile("Guest", in: manager)
        try manager.switchProfile(id: guest.id)

        var publicationOwners: [String?] = []
        let viewModel = ProfileViewModel(profileManager: manager) { publicationOwners.append($0) }
        assertActiveProfile(guest.id, in: viewModel)
        XCTAssertEqual(publicationOwners, [guest.id])
    }

    func testDeletingActiveProfileLeavesProtectedMainLocked() throws {
        let manager = try ProfileManager(baseDir: tempDir.path, readPin: { id in
            id == Profile.mainID ? "1234" : nil
        })
        try manager.ensureMainProfile()
        let kids = try createProfile("Kids", in: manager)
        try manager.switchProfile(id: kids.id)

        var publicationOwners: [String?] = []
        let viewModel = ProfileViewModel(profileManager: manager) { publicationOwners.append($0) }
        assertActiveProfile(kids.id, in: viewModel)
        XCTAssertThrowsError(try manager.switchProfile(id: Profile.mainID))

        XCTAssertTrue(viewModel.deleteProfile(id: kids.id))
        XCTAssertEqual(viewModel.profiles.map(\.id), [Profile.mainID])
        assertActiveProfile(nil, in: viewModel)
        XCTAssertNil(UserDefaults.standard.string(forKey: "nuvio.active_profile_id"))
        XCTAssertEqual(publicationOwners, [kids.id, nil])

        viewModel.loadActiveProfile()
        assertActiveProfile(nil, in: viewModel)
        XCTAssertEqual(publicationOwners.compactMap { $0 }, [kids.id])
    }

    func testUnavailablePINLookupCannotSwitchOrClearProtection() throws {
        var unavailable = false
        let manager = try ProfileManager(baseDir: tempDir.path, readPin: { _ in
            if unavailable { throw CocoaError(.fileReadNoPermission) }
            return "1234"
        })
        let guest = try createProfile("Guest", in: manager)
        XCTAssertThrowsError(try manager.switchProfile(id: guest.id))
        unavailable = true
        XCTAssertThrowsError(try manager.switchProfile(id: guest.id, pin: "1234"))
        XCTAssertNotEqual(UserDefaults.standard.string(forKey: "nuvio.active_profile_id"), guest.id)
        unavailable = false
        XCTAssertNoThrow(try manager.switchProfile(id: guest.id, pin: "1234"))
    }

    func testMainCanNeverBeDeleted() throws {
        let (manager, viewModel) = try makeViewModel()

        XCTAssertThrowsError(try manager.deleteProfile(id: Profile.mainID)) { error in
            XCTAssertEqual(error as? ProfileManagerError, .mainProfileProtected)
        }
        XCTAssertFalse(viewModel.deleteProfile(id: Profile.mainID))
        XCTAssertEqual(viewModel.profiles.map(\.id), [Profile.mainID])
    }

    func testNewProfilesGetIdsThatAreNeverReused() throws {
        let (manager, viewModel) = try makeViewModel()

        let first = try createProfile("Kids", in: manager)
        viewModel.loadProfiles()
        XCTAssertTrue(viewModel.deleteProfile(id: first.id))
        let second = try createProfile("Kids", in: manager)

        XCTAssertNotEqual(second.id, first.id)
        XCTAssertNotNil(UUID(uuidString: first.id))
        XCTAssertNotNil(UUID(uuidString: second.id))
        XCTAssertFalse([first.id, second.id].contains(Profile.mainID))
    }

    func testANewProfileStartsEmpty() throws {
        let (manager, viewModel) = try makeViewModel()
        let marker = "flownet.tests.profileMarker"
        ProfileSettings.store(for: Profile.mainID).set("main", forKey: marker)

        viewModel.createProfile(name: "Guest Room", pin: nil)
        let created = try XCTUnwrap(viewModel.profiles.first { !$0.isMain })
        touchedProfileIDs.insert(created.id)

        // Nothing is copied from Main (or any other profile).
        XCTAssertNil(ProfileSettings.store(for: created.id).string(forKey: marker))
        XCTAssertEqual(try manager.getProfiles().count, 2)

        // Nor are Main's provider keys: a new profile's own scope reads none, with no fallback.
        let keychain = InMemoryProviderCredentialKeychain()
        let main = ProfileSettings.store(for: Profile.mainID)
        for key in ProviderCredentialStore.keys {
            XCTAssertTrue(ProviderCredentialStore.set("main-\(key)", forKey: key, in: main, profileScope: Profile.mainID,
                                                      keychain: keychain, notifyChange: false), key)
        }
        defer {
            for key in ProviderCredentialStore.keys {
                ProviderCredentialStore.set(nil, forKey: key, in: main, profileScope: Profile.mainID, keychain: keychain, notifyChange: false)
            }
            ProviderCredentialStore.forgetCachedValues()
        }
        let fresh = ProfileSettings.store(for: created.id)
        for key in ProviderCredentialStore.keys {
            XCTAssertNil(ProviderCredentialStore.string(forKey: key, in: fresh, profileScope: created.id, keychain: keychain), key)
        }
    }

    func testDeletingAProfileErasesWhatItKeptAndHandsOverToMain() throws {
        let (manager, viewModel) = try makeViewModel()
        let kids = try createProfile("Kids", in: manager)
        viewModel.loadProfiles()
        try manager.switchProfile(id: kids.id)
        viewModel.loadActiveProfile()
        XCTAssertEqual(ProfileSettings.activeProfileID, kids.id)

        let marker = "flownet.tests.profileMarker"
        ProfileSettings.store(for: kids.id).set("kids", forKey: marker)
        LibraryStore.add(NuvioMeta(id: "tt0000001", name: "Kept by Kids", type: "movie"))
        let continueWatchingKey = "nuvio.tv.continueWatching.items.\(kids.id)"
        UserDefaults.standard.set(Data("[]".utf8), forKey: continueWatchingKey)
        XCTAssertEqual(LibraryStore.items(forProfileId: kids.id).count, 1)
        let generation = ProfileContextGeneration.generation

        XCTAssertTrue(viewModel.deleteProfile(id: kids.id))

        XCTAssertEqual(viewModel.profiles.map(\.id), [Profile.mainID])
        XCTAssertEqual(viewModel.activeProfile?.id, Profile.mainID)
        XCTAssertEqual(ProfileSettings.activeProfileID, Profile.mainID)
        XCTAssertNotEqual(ProfileContextGeneration.generation, generation, "work bound to Kids must stop")
        XCTAssertNil(ProfileSettings.store(for: kids.id).string(forKey: marker))
        XCTAssertTrue(LibraryStore.items(forProfileId: kids.id).isEmpty)
        XCTAssertNil(UserDefaults.standard.object(forKey: continueWatchingKey))
    }

    func testDeletingAProfileRemovesItsFilesAndNoOtherProfiles() throws {
        let (manager, viewModel) = try makeViewModel()
        let kids = try createProfile("Kids", in: manager)
        let guest = try createProfile("Guest", in: manager)
        viewModel.loadProfiles()
        let payloads: [(directory: String, key: (String) -> String, json: String)] = [
            (PlexLibraryIndex.storageDirectoryName, { "plexLibraryIndex.\($0)" }, "{}"),
            (JellyfinLibraryIndex.storageDirectoryName, { "jellyfinLibraryIndex.\($0)" }, "{}"),
            (SMBLibraryIndex.storageDirectoryName, { "smbLibraryIndex.\($0)" }, "{}"),
            (BingeGroupStore.storageDirectoryName, { "bingeGroups.\($0)" }, "{}"),
            (LastStreamQualityStore.storageDirectoryName, { "lastStreamQuality.\($0)" }, "{}"),
            (LastPlaybackStreamStore.storageDirectoryName, { "lastPlaybackStream.\($0)" }, "{}"),
            (WatchProgressLedger.storageDirectoryName, { "\(WatchProgressLedger.baseKey).\($0)" }, "[]"),
            (LibraryStore.storageDirectoryName, { "\(LibraryStore.baseKey).\($0)" }, #"{"items":[]}"#),
            (CollectionsStore.storageDirectoryName, { "\(CollectionsStore.baseKey).\($0)" }, "[]"),
            (WatchedStore.storageDirectoryName, { "\(WatchedStore.baseKey).\($0)" }, "[]"),
            (HomeCatalogPayloadStore.directoryName, HomeCatalogPayloadStore.ownedKey(for:), "{}"),
            (TVHomeCatalogOrder.snapshotDirectoryName, TVHomeCatalogOrder.snapshotStorageKey(for:), "[]"),
            (LocalCollectionsExportFile.storageDirectoryName, { $0 }, "[]"),
        ]
        XCTAssertEqual(Set(payloads.map { $0.directory }),
                       Set(ProfileDataEraser.profilePayloadDirectories))

        // Continue Watching writes its live snapshot directly under Caches/Nuvio.
        let fileManager = FileManager.default
        let caches = try XCTUnwrap(fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first)
        let snapshotDirectory = caches.appendingPathComponent("Nuvio", isDirectory: true)
            .appendingPathComponent(ContinueWatchingStore.storageDirectoryName, isDirectory: true)
        func snapshotURL(for id: String) -> URL {
            let key = "\(ContinueWatchingStore.baseKey).\(id)"
            let name = Data(key.utf8).base64EncodedString()
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "=", with: "")
            return snapshotDirectory.appendingPathComponent("\(name).json")
        }

        let ids = [kids.id, guest.id]
        defer {
            for id in ids {
                for payload in payloads {
                    LargePayloadStore.remove(key: payload.key(id), directory: payload.directory)
                }
                try? fileManager.removeItem(at: snapshotURL(for: id))
            }
        }
        let snapshot = Data("[]".utf8)
        try fileManager.createDirectory(at: snapshotDirectory, withIntermediateDirectories: true)
        for id in ids {
            for payload in payloads {
                XCTAssertTrue(LargePayloadStore.write(Data(payload.json.utf8), key: payload.key(id),
                                                     directory: payload.directory, owner: id), payload.directory)
            }
            try snapshot.write(to: snapshotURL(for: id), options: .atomic)
        }

        XCTAssertTrue(viewModel.deleteProfile(id: kids.id))

        for payload in payloads {
            XCTAssertNil(LargePayloadStore.read(key: payload.key(kids.id), directory: payload.directory),
                         payload.directory)
            XCTAssertEqual(LargePayloadStore.read(key: payload.key(guest.id), directory: payload.directory),
                           Data(payload.json.utf8), payload.directory)
        }
        XCTAssertFalse(fileManager.fileExists(atPath: snapshotURL(for: kids.id).path))
        XCTAssertEqual(try Data(contentsOf: snapshotURL(for: guest.id)), snapshot)
    }

    func testKeychainItemsAreRemovedByTheirProfileIDOnly() {
        let kids = UUID().uuidString
        let guest = UUID().uuidString
        let unrelatedService = "com.example.unrelated"
        var items: Set<String> = []
        for service in ProfileDataEraser.profileKeychainServices + [unrelatedService] {
            for account in ["server-1.\(kids)", "owner.\(kids)", "server-1.\(guest)", "\(kids).server-1", "default"] {
                items.insert("\(service)|\(account)")
            }
        }
        let keychain = ProfileDataEraser.Keychain(
            accounts: { service in
                items.filter { $0.hasPrefix(service + "|") }.map { String($0.dropFirst(service.count + 1)) }
            },
            delete: { service, account in items.remove("\(service)|\(account)") != nil }
        )

        let removed = ProfileDataEraser.removeKeychainItems(profileID: kids, keychain: keychain)

        XCTAssertEqual(removed, ProfileDataEraser.profileKeychainServices.count * 2)
        for service in ProfileDataEraser.profileKeychainServices {
            XCTAssertFalse(items.contains("\(service)|server-1.\(kids)"), service)
            XCTAssertFalse(items.contains("\(service)|owner.\(kids)"), service)
            // Another profile's items, an account that only starts with the id, and shared items stay.
            XCTAssertTrue(items.contains("\(service)|server-1.\(guest)"), service)
            XCTAssertTrue(items.contains("\(service)|\(kids).server-1"), service)
            XCTAssertTrue(items.contains("\(service)|default"), service)
        }
        // Services outside the list are never touched.
        XCTAssertTrue(items.contains("\(unrelatedService)|server-1.\(kids)"))
    }

    /// The stores' own writes, removed from the system Keychain by deleting the profile. Skipped
    /// only when the host itself refuses Keychain access (CI's simulator test host: see
    /// `keychainEnvironmentFailure`); the matching runs everywhere in the test above.
    func testDeletingAProfileRemovesTheCredentialsTheStoresWrote() throws {
        if let status = Self.keychainEnvironmentFailure() {
            throw XCTSkip("The test host has no usable Keychain: SecItemAdd returned \(status).")
        }
        let (manager, viewModel) = try makeViewModel()
        let kids = try createProfile("Kids", in: manager)
        let guest = try createProfile("Guest", in: manager)
        viewModel.loadProfiles()
        let server = "server-\(UUID().uuidString)"
        // Use the same server id in both profiles to exercise Keychain account ownership.
        let entry = UsenetSavedServer(id: server, name: "Server", host: "news.example", port: 563,
                                      useSSL: true, username: "reader", connections: 2)
        let mdbList = MdbListKeychainTokenStorage()
        let kidsTokens = MdbListStoredTokens(accessToken: "kids-mdb", refreshToken: "kids-refresh", expiresAtMillis: 1)
        let guestTokens = MdbListStoredTokens(accessToken: "guest-mdb", refreshToken: "guest-refresh", expiresAtMillis: 1)
        let iptv = IPTVSourceStore()
        let kidsSource = IPTVSource(id: UUID(), name: "Kids", playlistURL: "https://example.test/list?token=kids")
        let guestSource = IPTVSource(id: UUID(), name: "Guest", playlistURL: "https://example.test/list?token=guest")
        defer {
            ProfileDataEraser.removeKeychainItems(profileID: kids.id)
            ProfileDataEraser.removeKeychainItems(profileID: guest.id)
            try? IPTVKeychainStorage().remove(profileID: kids.id)
            try? IPTVKeychainStorage().remove(profileID: guest.id)
            MdbListKeychainTokenStorage.forgetCachedValues(profileScope: kids.id)
            MdbListKeychainTokenStorage.forgetCachedValues(profileScope: guest.id)
            PlexCredentialStore.forgetCachedValues()
        }
        XCTAssertTrue(MdbListAuthStore.saveTokens(kidsTokens, user: nil, profileScope: kids.id,
                                                  store: ProfileSettings.store(for: kids.id), tokenStorage: mdbList))
        XCTAssertTrue(MdbListAuthStore.saveTokens(guestTokens, user: nil, profileScope: guest.id,
                                                  store: ProfileSettings.store(for: guest.id), tokenStorage: mdbList))
        try iptv.save([kidsSource], profileID: kids.id)
        try iptv.save([guestSource], profileID: guest.id)
        let iptvAccounts = ProfileDataEraser.Keychain.system.accounts("com.nuvio.tv.iptv.sources")
        XCTAssertEqual(iptvAccounts?.contains(kids.id), true)
        XCTAssertEqual(iptvAccounts?.contains(guest.id), true)
        XCTAssertTrue(UsenetSettings.upsert(entry, password: "kids-secret", profileID: kids.id))
        XCTAssertTrue(UsenetSettings.upsert(entry, password: "guest-secret", profileID: guest.id))
        XCTAssertEqual(UsenetSettings.configuredServers(store: ProfileSettings.store(for: kids.id)).first?.password,
                       "kids-secret")
        XCTAssertEqual(UsenetSettings.configuredServers(store: ProfileSettings.store(for: guest.id)).first?.password,
                       "guest-secret")
        XCTAssertTrue(SurpriseMeAIKeyStore.save("kids-ai", for: .deepSeek, profileScope: kids.id))
        XCTAssertTrue(SurpriseMeAIKeyStore.save("guest-ai", for: .deepSeek, profileScope: guest.id))
        XCTAssertEqual(SurpriseMeAIKeyStore.ownKey(for: .deepSeek, profileScope: kids.id), "kids-ai")
        XCTAssertTrue(AISubtitleKeyStore.save("kids-gemini", for: .gemini, profileScope: kids.id))
        XCTAssertTrue(AISubtitleKeyStore.save("guest-gemini", for: .gemini, profileScope: guest.id))
        XCTAssertTrue(AISubtitleKeyStore.save("kids-router", for: .openRouter, profileScope: kids.id))
        XCTAssertTrue(AISubtitleKeyStore.save("guest-router", for: .openRouter, profileScope: guest.id))
        XCTAssertEqual(SurpriseMeAIKeyStore.apiKey(for: .gemini, profileScope: kids.id), "kids-gemini")
        XCTAssertEqual(SurpriseMeAIKeyStore.apiKey(for: .openRouter, profileScope: kids.id), "kids-router")
        XCTAssertTrue(SMBCredentialStore.save("smb-secret", forServerID: server, profileScope: kids.id))
        PlexCredentialStore.saveAccountToken("plex-secret", profileScope: kids.id)
        PlexCredentialStore.save("plex-server-secret", forServerID: server, profileScope: kids.id)

        XCTAssertTrue(viewModel.deleteProfile(id: kids.id))
        let mdbListAccounts = ProfileDataEraser.Keychain.system.accounts("com.nuvio.tv.mdblist.auth")
        XCTAssertEqual(mdbListAccounts?.contains("tokens.\(kids.id)"), false)
        XCTAssertEqual(mdbListAccounts?.contains("tokens.\(guest.id)"), true)
        XCTAssertEqual(mdbList.tokens(for: guest.id), guestTokens)
        XCTAssertNil(try IPTVKeychainStorage().read(profileID: kids.id))
        XCTAssertEqual(try iptv.load(profileID: guest.id), [guestSource])
        XCTAssertThrowsError(try iptv.save([kidsSource], profileID: kids.id))
        XCTAssertFalse(UsenetSettings.upsert(entry, password: "late", profileID: kids.id))
        XCTAssertFalse(UsenetCredentialStore.save("late", forServerID: server, profileScope: kids.id))

        XCTAssertEqual(UsenetCredentialStore.password(forServerID: server, profileScope: kids.id), "")
        XCTAssertFalse(SurpriseMeAIKeyStore.save("late-ai", for: .deepSeek, profileScope: kids.id))
        let remainingAI = ProfileDataEraser.Keychain.system.accounts(SurpriseMeAIKeyStore.service)
        XCTAssertEqual(remainingAI?.contains("deepseek.\(kids.id)"), false)
        XCTAssertEqual(SurpriseMeAIKeyStore.ownKey(for: .deepSeek, profileScope: guest.id), "guest-ai")
        XCTAssertFalse(AISubtitleKeyStore.save("late-gemini", for: .gemini, profileScope: kids.id))
        XCTAssertNil(AISubtitleKeyStore.read(for: .gemini, profileScope: kids.id))
        XCTAssertNil(AISubtitleKeyStore.read(for: .openRouter, profileScope: kids.id))
        let subtitleAccounts = ProfileDataEraser.Keychain.system.accounts(AISubtitleKeyStore.service)
        XCTAssertEqual(subtitleAccounts?.contains("gemini.\(kids.id)"), false)
        XCTAssertEqual(subtitleAccounts?.contains("openrouter.\(kids.id)"), false)
        XCTAssertEqual(SurpriseMeAIKeyStore.apiKey(for: .gemini, profileScope: guest.id), "guest-gemini")
        XCTAssertEqual(SurpriseMeAIKeyStore.apiKey(for: .openRouter, profileScope: guest.id), "guest-router")
        XCTAssertEqual(SMBCredentialStore.password(forServerID: server, profileScope: kids.id), "")
        XCTAssertEqual(PlexCredentialStore.accountToken(profileScope: kids.id), "")
        XCTAssertEqual(PlexCredentialStore.token(forServerID: server, profileScope: kids.id), "")
        XCTAssertEqual(UsenetCredentialStore.password(forServerID: server, profileScope: guest.id), "guest-secret")
    }

    /// Writes and deletes a throwaway item of a test-only service. Returns its status when the
    /// host refuses Keychain access for environmental reasons: a missing entitlement (-34018), no
    /// Keychain (-25291) or no user interaction (-25308). Any other result is nil, and the test
    /// runs: a failure after that is FlowNet's, never a reason to skip.
    static func keychainEnvironmentFailure() -> OSStatus? {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "flownet.tests.keychainProbe",
            kSecAttrAccount as String: UUID().uuidString,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: Data("probe".utf8),
        ]
        let status = SecItemAdd(item as CFDictionary, nil)
        if status == errSecSuccess {
            SecItemDelete(item.filter { $0.key != kSecValueData as String } as CFDictionary)
            return nil
        }
        return [errSecMissingEntitlement, errSecNotAvailable, errSecInteractionNotAllowed].contains(status) ? status : nil
    }

    // Ported from the removed AuthReauthFlowTests (2026-12-02); ids are now unique per profile.
    func testProfileLimitEnforcedInProfileManager() throws {
        let manager = try ProfileManager(baseDir: tempDir.path)
        XCTAssertTrue(manager.canCreateProfile)

        for i in 1...ProfileManager.maxProfiles {
            XCTAssertTrue(manager.canCreateProfile, "Should be able to create profile \(i)")
            _ = try createProfile("User \(i)", in: manager)
        }

        XCTAssertEqual(try manager.getProfiles().count, ProfileManager.maxProfiles)
        XCTAssertFalse(manager.canCreateProfile)
        XCTAssertThrowsError(try manager.createProfile(input: CreateProfileInput(name: "User 7"))) { error in
            XCTAssertEqual(error as? ProfileManagerError, .maxProfilesReached)
            XCTAssertEqual(
                (error as? ProfileManagerError)?.errorDescription,
                "You've reached the maximum of 6 profiles. Remove one to create another."
            )
        }
        XCTAssertEqual(try manager.getProfiles().count, ProfileManager.maxProfiles)
    }

    // Ported from the removed AuthReauthFlowTests (2026-12-02): Main plus five others is the limit.
    func testProfileViewModelCanAddProfileAndErrorHandling() throws {
        let (manager, viewModel) = try makeViewModel()
        for i in 1..<ProfileManager.maxProfiles {
            _ = try createProfile("User \(i)", in: manager)
        }
        viewModel.loadProfiles()
        XCTAssertEqual(viewModel.profiles.count, ProfileManager.maxProfiles)
        XCTAssertFalse(viewModel.canAddProfile)

        viewModel.createProfile(name: "Overflow", pin: nil)
        XCTAssertEqual(viewModel.profileCreationError, "You've reached the maximum of 6 profiles. Remove one to create another.")

        let toDelete = try XCTUnwrap(viewModel.profiles.first { !$0.isMain })
        XCTAssertTrue(viewModel.deleteProfile(id: toDelete.id))
        XCTAssertFalse(viewModel.profiles.contains { $0.id == toDelete.id })
        XCTAssertTrue(viewModel.canAddProfile)
    }
}

/// Fork (FlowNet TV): the one-time clean slate of the independent FlowNet.
final class FlowNetFreshStartTests: XCTestCase {
    private var root: URL!
    private var scratchDomains: [String] = []

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = FileManager.default.temporaryDirectory.appendingPathComponent("flownet-fresh-start-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        for domain in scratchDomains {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        try? FileManager.default.removeItem(at: root)
        try super.tearDownWithError()
    }

    /// A Keychain of (service, account) items whose listing or deletions can fail.
    private final class FakeKeychain {
        var items: [(service: String, account: String)]
        var listFails = false
        var refusedServices: Set<String> = []
        private(set) var deleted: [String] = []

        init(_ items: [(service: String, account: String)]) { self.items = items }

        var keychain: FlowNetFreshStart.Keychain {
            FlowNetFreshStart.Keychain(
                list: { [unowned self] in
                    self.listFails ? .failure(.init(status: errSecInteractionNotAllowed)) : .success(self.items)
                },
                delete: { [unowned self] service, account in
                    if self.refusedServices.contains(service) { return errSecInteractionNotAllowed }
                    guard let index = self.items.firstIndex(where: { $0.service == service && $0.account == account }) else {
                        return errSecItemNotFound
                    }
                    self.items.remove(at: index)
                    self.deleted.append(service)
                    return errSecSuccess
                }
            )
        }
    }

    /// Refuses to delete items with the given names, as a file the app can't write would.
    private final class RefusingFileManager: FileManager, @unchecked Sendable {
        var unreadable: URL?
        override func contentsOfDirectory(at url: URL, includingPropertiesForKeys keys: [URLResourceKey]?,
                                          options mask: FileManager.DirectoryEnumerationOptions = []) throws -> [URL] {
            if url == unreadable { throw CocoaError(.fileReadNoPermission) }
            return try super.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: mask)
        }
        var refused: Set<String> = []
        override func removeItem(at url: URL) throws {
            if refused.contains(url.lastPathComponent) { throw CocoaError(.fileWriteNoPermission) }
            try super.removeItem(at: url)
        }
    }

    private struct Install {
        var environment: FlowNetFreshStart.Environment
        let standard: UserDefaults
        let bundle: String
        let suite: String
        let otherDomain: String
        let documents: URL
        let caches: URL
        let obsoleteFolder: URL
        let otherFolder: URL
        let group: UserDefaults
        let groupDirectory: URL
        let keychain: FakeKeychain
        let fileManager: RefusingFileManager
    }

    private func scratchDomain(_ label: String) -> String {
        let name = "flownet.tests.freshStart.\(label).\(UUID().uuidString)"
        scratchDomains.append(name)
        return name
    }

    private func directory(_ name: String) throws -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func file(_ name: String, in directory: URL) {
        FileManager.default.createFile(atPath: directory.appendingPathComponent(name).path, contents: Data("x".utf8))
    }

    /// An Apple TV that ran an earlier build: obsolete data everywhere, plus data that isn't FlowNet's.
    private func earlierInstall() throws -> Install {
        let standardName = scratchDomain("standard")
        let standard = try XCTUnwrap(UserDefaults(suiteName: standardName))
        let bundle = scratchDomain("bundle")
        let suite = "nuvio.tv.profile.settings.\(UUID().uuidString)"
        scratchDomains.append(suite)
        let otherDomain = scratchDomain("other")
        try XCTUnwrap(UserDefaults(suiteName: bundle)).set("nuvio", forKey: "flownet.account.mode")
        try XCTUnwrap(UserDefaults(suiteName: suite)).set("old", forKey: "nuvio.tv.settings.tmdbApiKey")
        try XCTUnwrap(UserDefaults(suiteName: otherDomain)).set("keep", forKey: "unrelated")

        let preferences = try directory("Library/Preferences")
        for domain in [bundle, suite, otherDomain, "com.apple.system.thing"] {
            file("\(domain).plist", in: preferences)
        }
        let documents = try directory("Documents")
        file("library.json", in: documents)
        file("nuvio-profiles.json", in: try directory("Documents/Nuvio"))
        let caches = try directory("Library/Caches")
        file("payload.bin", in: caches)
        file("com.apple.keep", in: caches)
        let obsoleteFolder = try directory("Library/FlowNetLocalAccount")
        file("archived.json", in: obsoleteFolder)
        let otherFolder = try directory("Library/SomethingElse")
        file("keep.txt", in: otherFolder)

        let groupName = scratchDomain("group")
        let group = try XCTUnwrap(UserDefaults(suiteName: groupName))
        group.set("feed", forKey: "topshelf.feed")
        let groupDirectory = try directory("Group")
        file("feed.json", in: groupDirectory)
        file("another-product.json", in: groupDirectory)
        _ = try directory("Group/Library")

        let keychain = FakeKeychain([
            ("com.nuvio.app.tv.auth", "session"),
            ("com.nuvio.tv.jellyfin", "server.1"),
            ("tv.nuvio.provider-credentials.v1", "tmdb.1"),
            ("flownet.orphaned|com.nuvio.tv.plex", "account.1"),
            ("com.example.other-app-service", "keep"),
            ("flownet.newznab.icloud", "keep"),
        ])
        let fileManager = RefusingFileManager()
        let environment = FlowNetFreshStart.Environment(
            standardDefaults: standard,
            bundleDomain: bundle,
            preferencesDirectory: preferences,
            contentDirectories: [documents, caches],
            obsoleteItems: [obsoleteFolder, root.appendingPathComponent("Library/Nuvio")],
            groupID: groupName,
            groupDefaults: group,
            groupDirectory: groupDirectory,
            initializationRecord: root.appendingPathComponent("Library/flownet-initialization-v2"),
            retirementRecord: root.appendingPathComponent("Library/Application Support/FlowNet/retired-profiles.json"),
            keychain: keychain.keychain,
            fileManager: fileManager
        )
        return Install(environment: environment, standard: standard, bundle: bundle, suite: suite,
                       otherDomain: otherDomain, documents: documents, caches: caches,
                       obsoleteFolder: obsoleteFolder, otherFolder: otherFolder, group: group,
                       groupDirectory: groupDirectory, keychain: keychain, fileManager: fileManager)
    }

    private func names(_ directory: URL) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
    }

    func testFirstRunRemovesOnlyObsoleteDataAndNeverRunsAgain() throws {
        let install = try earlierInstall()

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .completed)

        XCTAssertNil(UserDefaults(suiteName: install.bundle)?.object(forKey: "flownet.account.mode"))
        XCTAssertNil(UserDefaults(suiteName: install.suite)?.object(forKey: "nuvio.tv.settings.tmdbApiKey"))
        XCTAssertEqual(names(install.documents), [])
        XCTAssertEqual(names(install.caches), ["com.apple.keep"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: install.obsoleteFolder.path))
        XCTAssertEqual(names(install.groupDirectory), ["Library", "another-product.json"])
        XCTAssertNil(install.group.object(forKey: "topshelf.feed"))
        XCTAssertEqual(Set(install.keychain.deleted), ["com.nuvio.app.tv.auth", "com.nuvio.tv.jellyfin",
                                                         "tv.nuvio.provider-credentials.v1", "flownet.orphaned|com.nuvio.tv.plex"])
        // What isn't FlowNet's obsolete data stays.
        XCTAssertEqual(UserDefaults(suiteName: install.otherDomain)?.string(forKey: "unrelated"), "keep")
        XCTAssertEqual(names(install.otherFolder), ["keep.txt"])
        XCTAssertEqual(install.keychain.items.map(\.service), ["com.example.other-app-service", "flownet.newznab.icloud"])
        XCTAssertTrue(install.standard.bool(forKey: FlowNetFreshStart.markerKey))

        // Independent data created afterwards is never touched again.
        file("new.json", in: install.documents)
        install.keychain.items.append(("com.nuvio.tv.jellyfin", "server.\(UUID().uuidString)"))
        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .alreadyComplete)
        XCTAssertEqual(names(install.documents), ["new.json"])
        XCTAssertEqual(install.keychain.items.count, 3)
    }

    func testDataThatIsAlreadyGoneCountsAsRemoved() throws {
        var install = try earlierInstall()
        install.keychain.items = [("com.nuvio.tv.smb", "server.1")]
        // Listed, but gone by the time it is deleted.
        install.environment.keychain = FlowNetFreshStart.Keychain(
            list: { .success([(service: "com.nuvio.tv.smb", account: "server.1")]) },
            delete: { _, _ in errSecItemNotFound }
        )
        try FileManager.default.removeItem(at: install.obsoleteFolder)

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .completed)
        XCTAssertTrue(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
    }

    func testUnavailableInventoryCannotPublishCompletion() throws {
        let install = try earlierInstall()
        install.fileManager.unreadable = install.documents
        XCTAssertNotEqual(FlowNetFreshStart.runIfNeeded(install.environment), .completed)
        XCTAssertFalse(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertTrue(names(install.documents).contains("library.json"))
    }

    func testAFileThatCantBeDeletedLeavesItUnfinishedUntilARelaunchSucceeds() throws {
        let install = try earlierInstall()
        install.fileManager.refused = ["library.json"]

        guard case .failed(.cleanupIncomplete(let reasons)) = FlowNetFreshStart.runIfNeeded(install.environment) else {
            return XCTFail("a failed deletion must not complete the clean slate")
        }
        XCTAssertTrue(reasons.contains { $0.hasPrefix("file library.json") }, "\(reasons)")
        XCTAssertFalse(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        // Everything else went in that attempt.
        XCTAssertEqual(names(install.documents), ["library.json"])
        XCTAssertTrue(install.keychain.items.allSatisfy { !FlowNetFreshStart.isObsoleteKeychainService($0.service) })

        // The next launch, where nothing new was created meanwhile, finishes the job.
        install.fileManager.refused = []
        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .completed)
        XCTAssertEqual(names(install.documents), [])
        XCTAssertTrue(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
    }

    func testAKeychainItemThatCantBeDeletedLeavesItUnfinished() throws {
        let install = try earlierInstall()
        install.keychain.refusedServices = ["tv.nuvio.provider-credentials.v1"]

        guard case .failed(.cleanupIncomplete(let reasons)) = FlowNetFreshStart.runIfNeeded(install.environment) else {
            return XCTFail("a failed Keychain deletion must not complete the clean slate")
        }
        XCTAssertEqual(reasons, ["keychain.delete tv.nuvio.provider-credentials.v1 \(errSecInteractionNotAllowed)"])
        XCTAssertFalse(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertTrue(install.keychain.items.contains { $0.service == "tv.nuvio.provider-credentials.v1" })

        install.keychain.refusedServices = []
        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .completed)
        XCTAssertFalse(install.keychain.items.contains { $0.service == "tv.nuvio.provider-credentials.v1" })
    }

    func testAKeychainThatCantBeListedLeavesItUnfinished() throws {
        let install = try earlierInstall()
        install.keychain.listFails = true

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment),
                       .failed(.cleanupIncomplete(["keychain.list \(errSecInteractionNotAllowed)"])))
        XCTAssertFalse(install.standard.bool(forKey: FlowNetFreshStart.markerKey))

        install.keychain.listFails = false
        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .completed)
    }

    private func removeLegacyMode(from install: Install) {
        UserDefaults(suiteName: install.bundle)?.removeObject(forKey: "flownet.account.mode")
    }

    private func recordRetirement(_ id: String, in install: Install) throws -> Data {
        let record = install.environment.retirementRecord
        let data = try JSONEncoder().encode(ProfileRetirement.State(retired: [id], pendingSweep: [id]))
        try FileManager.default.createDirectory(at: record.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: record, options: .atomic)
        return data
    }

    func testMissingDefaultsMarkerIsRecoveredFromCompletedPhase() throws {
        let install = try earlierInstall()
        removeLegacyMode(from: install)
        try "independent".write(to: install.environment.initializationRecord, atomically: true, encoding: .utf8)
        XCTAssertFalse(install.standard.bool(forKey: FlowNetFreshStart.markerKey))

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .alreadyComplete)
        XCTAssertTrue(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertTrue(install.keychain.deleted.isEmpty)
        XCTAssertTrue(names(install.documents).contains("library.json"))
    }

    func testMissingSetupRecordsRecoverFromValidRetirementWithoutErasingData() throws {
        let install = try earlierInstall()
        removeLegacyMode(from: install)
        let id = UUID().uuidString
        let record = try recordRetirement(id, in: install)
        let checkpoint = [id]
        install.standard.set(checkpoint, forKey: "flownet.profiles.retired.v1")

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .alreadyComplete)
        XCTAssertTrue(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertEqual(try String(contentsOf: install.environment.initializationRecord, encoding: .utf8), "independent")
        XCTAssertEqual(try Data(contentsOf: install.environment.retirementRecord), record)
        XCTAssertEqual(install.standard.stringArray(forKey: "flownet.profiles.retired.v1"), checkpoint)
        XCTAssertTrue(install.keychain.deleted.isEmpty)
        XCTAssertTrue(names(install.documents).contains("Nuvio"))
        XCTAssertEqual(UserDefaults(suiteName: install.suite)?.string(forKey: "nuvio.tv.settings.tmdbApiKey"), "old")
    }

    func testCheckpointRetirementsCanRecoverSetupWithoutImportingOrRewritingThem() throws {
        let install = try earlierInstall()
        removeLegacyMode(from: install)
        let retired = [UUID().uuidString]
        let pending = [UUID().uuidString]
        install.standard.set(retired, forKey: "flownet.profiles.retired.v1")
        install.standard.set(pending, forKey: "flownet.profiles.retiredPendingSweep.v1")

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .alreadyComplete)
        XCTAssertTrue(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertEqual(install.standard.stringArray(forKey: "flownet.profiles.retired.v1"), retired)
        XCTAssertEqual(install.standard.stringArray(forKey: "flownet.profiles.retiredPendingSweep.v1"), pending)
        XCTAssertFalse(FileManager.default.fileExists(atPath: install.environment.retirementRecord.path))
        XCTAssertTrue(install.keychain.deleted.isEmpty)
    }

    func testLegacyModeConflictingWithIndependentEvidenceNeverAuthorizesReset() throws {
        let install = try earlierInstall()
        let record = try recordRetirement(UUID().uuidString, in: install)

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .failed(.inconsistentEvidence))
        XCTAssertEqual(try Data(contentsOf: install.environment.retirementRecord), record)
        XCTAssertFalse(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertTrue(install.keychain.deleted.isEmpty)
        XCTAssertTrue(names(install.documents).contains("library.json"))
    }

    func testTemporaryRetirementReadFailureCanRetryWithoutResetting() throws {
        var install = try earlierInstall()
        removeLegacyMode(from: install)
        let recordURL = install.environment.retirementRecord
        _ = try recordRetirement(UUID().uuidString, in: install)
        var blocked = true
        install.environment.readRecord = { url in
            if blocked && url == recordURL { throw CocoaError(.fileReadNoPermission) }
            return try Data(contentsOf: url)
        }

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .failed(.storageUnavailable))
        XCTAssertFalse(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertFalse(FileManager.default.fileExists(atPath: install.environment.initializationRecord.path))
        blocked = false
        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .alreadyComplete)
        XCTAssertTrue(install.keychain.deleted.isEmpty)
        XCTAssertTrue(names(install.documents).contains("library.json"))
    }

    func testResetIntentConflictingWithRetirementEvidenceStaysIncomplete() throws {
        let install = try earlierInstall()
        removeLegacyMode(from: install)
        let record = try recordRetirement(UUID().uuidString, in: install)
        try "resetting".write(to: install.environment.initializationRecord, atomically: true, encoding: .utf8)

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .failed(.inconsistentEvidence))
        XCTAssertEqual(try String(contentsOf: install.environment.initializationRecord, encoding: .utf8), "resetting")
        XCTAssertEqual(try Data(contentsOf: install.environment.retirementRecord), record)
        XCTAssertFalse(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertTrue(install.keychain.deleted.isEmpty)
    }

    func testRecoveryRefusesRetirementRecordThatLostAnEarlierRetirement() throws {
        let install = try earlierInstall()
        removeLegacyMode(from: install)
        let record = try recordRetirement(UUID().uuidString, in: install)
        install.standard.set([UUID().uuidString], forKey: "flownet.profiles.retired.v1")

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .failed(.inconsistentEvidence))
        XCTAssertEqual(try Data(contentsOf: install.environment.retirementRecord), record)
        XCTAssertFalse(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertTrue(install.keychain.deleted.isEmpty)
    }

    func testMissingEstablishedRegistryDoesNotAuthorizeResetOrCompletion() throws {
        let install = try earlierInstall()
        removeLegacyMode(from: install)
        install.standard.set(true, forKey: "flownet.profiles.retirementFile.v1")

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .failed(.inconsistentEvidence))
        XCTAssertFalse(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertTrue(install.keychain.deleted.isEmpty)
    }

    func testUnknownPhaseIsNotOverwrittenByAnOldCompletionMarker() throws {
        let install = try earlierInstall()
        removeLegacyMode(from: install)
        let record = install.environment.initializationRecord
        try "unknown".write(to: record, atomically: true, encoding: .utf8)
        install.standard.set(true, forKey: FlowNetFreshStart.markerKey)

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .failed(.inconsistentEvidence))
        XCTAssertEqual(try String(contentsOf: record, encoding: .utf8), "unknown")
        XCTAssertTrue(install.keychain.deleted.isEmpty)
    }

    func testMissingMarkersAloneDoNotAuthorizeResetOfUnclassifiedData() throws {
        let install = try earlierInstall()
        removeLegacyMode(from: install)
        let bundlePlist = install.environment.preferencesDirectory.appendingPathComponent("\(install.bundle).plist")
        try FileManager.default.removeItem(at: bundlePlist)

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .failed(.inconsistentEvidence))
        XCTAssertFalse(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertTrue(install.keychain.deleted.isEmpty)
        XCTAssertTrue(names(install.documents).contains("Nuvio"))
    }

    func testVerifiedEmptyInstallationCompletesWithoutDestructiveReset() throws {
        var install = try earlierInstall()
        removeLegacyMode(from: install)
        install.environment.preferencesDirectory = try directory("EmptyPreferences")
        install.environment.contentDirectories = [try directory("EmptyDocuments")]
        install.environment.obsoleteItems = []
        install.environment.groupID = nil
        install.keychain.items = [("com.example.unrelated", "keep")]

        XCTAssertEqual(FlowNetFreshStart.runIfNeeded(install.environment), .completed)
        XCTAssertTrue(install.standard.bool(forKey: FlowNetFreshStart.markerKey))
        XCTAssertTrue(install.keychain.deleted.isEmpty)
        XCTAssertTrue(names(install.documents).contains("library.json"))
    }

    func testOnlyFlowNetsObsoleteServicesAndDomainsAreEligible() {
        for service in ["com.nuvio.app.tv.auth", "com.nuvio.tv.usenet", "flownet.localAccount.archive|com.nuvio.tv.smb",
                        "flownet.nuvioAccount.archive|com.nuvio.app.tv.auth", "flownet.orphaned|com.nuvio.tv.plex"] {
            XCTAssertTrue(FlowNetFreshStart.isObsoleteKeychainService(service), service)
        }
        for service in ["flownet.newznab.icloud", "com.example.other", "com.nuvio.tv", "com.nuvio.tv.usenet.extra", ""] {
            XCTAssertFalse(FlowNetFreshStart.isObsoleteKeychainService(service), service)
        }
        XCTAssertTrue(FlowNetFreshStart.isObsoletePreferenceDomain("chav1a.flownet", bundleDomain: "chav1a.flownet"))
        XCTAssertTrue(FlowNetFreshStart.isObsoletePreferenceDomain("nuvio.tv.profile.settings.2", bundleDomain: "chav1a.flownet"))
        XCTAssertFalse(FlowNetFreshStart.isObsoletePreferenceDomain("com.apple.Accessibility", bundleDomain: "chav1a.flownet"))
        XCTAssertFalse(FlowNetFreshStart.isObsoletePreferenceDomain("group.chav1a.flownet", bundleDomain: "chav1a.flownet"))
    }
}
