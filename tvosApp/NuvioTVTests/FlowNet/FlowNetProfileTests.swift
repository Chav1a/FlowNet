import Security
import XCTest
@testable import NuvioTV

/// Fork (FlowNet TV): independent local profiles. Main is created on first launch and can't be
/// deleted; other profiles get ids that are never reused, start empty, and take everything they
/// kept with them when deleted.
@MainActor
final class FlowNetProfileTests: XCTestCase {
    private static let standardKeys = ["nuvio.profiles", "nuvio.active_profile_id", "nuvio.lastActiveProfileId"]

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
        let manager = try ProfileManager(baseDir: tempDir.path)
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
        // Every per-profile folder, keyed the way its store keys it.
        for directory in ProfileDataEraser.profilePayloadDirectories {
            for id in [kids.id, guest.id] {
                XCTAssertTrue(LargePayloadStore.write(Data("{}".utf8), key: "\(directory).\(id)", directory: directory))
            }
        }
        defer { ProfileDataEraser.removePayloads(profileID: guest.id) }

        XCTAssertTrue(viewModel.deleteProfile(id: kids.id))

        for directory in ProfileDataEraser.profilePayloadDirectories {
            XCTAssertNil(LargePayloadStore.read(key: "\(directory).\(kids.id)", directory: directory), directory)
            XCTAssertNotNil(LargePayloadStore.read(key: "\(directory).\(guest.id)", directory: directory), directory)
        }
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
        // The host has a Keychain: from here on, every failure is FlowNet's.
        XCTAssertTrue(UsenetCredentialStore.save("usenet-secret", forServerID: server, profileScope: kids.id))
        defer {
            ProfileDataEraser.removeKeychainItems(profileID: kids.id)
            ProfileDataEraser.removeKeychainItems(profileID: guest.id)
            PlexCredentialStore.forgetCachedValues()
        }
        XCTAssertTrue(UsenetCredentialStore.save("usenet-secret", forServerID: server, profileScope: guest.id))
        XCTAssertTrue(SMBCredentialStore.save("smb-secret", forServerID: server, profileScope: kids.id))
        PlexCredentialStore.saveAccountToken("plex-secret", profileScope: kids.id)
        PlexCredentialStore.save("plex-server-secret", forServerID: server, profileScope: kids.id)

        XCTAssertTrue(viewModel.deleteProfile(id: kids.id))

        XCTAssertEqual(UsenetCredentialStore.password(forServerID: server, profileScope: kids.id), "")
        XCTAssertEqual(SMBCredentialStore.password(forServerID: server, profileScope: kids.id), "")
        XCTAssertEqual(PlexCredentialStore.accountToken(profileScope: kids.id), "")
        XCTAssertEqual(PlexCredentialStore.token(forServerID: server, profileScope: kids.id), "")
        XCTAssertEqual(UsenetCredentialStore.password(forServerID: server, profileScope: guest.id), "usenet-secret")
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

    func testFirstRunClearsOnlyTheAppsOwnDataOnce() throws {
        let standardName = scratchDomain("standard")
        let standard = try XCTUnwrap(UserDefaults(suiteName: standardName))
        let bundleDomain = scratchDomain("bundle")
        let suiteDomain = scratchDomain("suite")
        let groupName = scratchDomain("group")
        let group = try XCTUnwrap(UserDefaults(suiteName: groupName))
        try XCTUnwrap(UserDefaults(suiteName: bundleDomain)).set("old", forKey: "flownet.account.mode")
        try XCTUnwrap(UserDefaults(suiteName: suiteDomain)).set("old", forKey: "nuvio.profiles")
        group.set("feed", forKey: "topshelf.feed")

        let preferences = try directory("Preferences")
        for domain in [suiteDomain, bundleDomain, "com.apple.system.thing"] {
            FileManager.default.createFile(atPath: preferences.appendingPathComponent("\(domain).plist").path, contents: Data())
        }
        let documents = try directory("Documents")
        FileManager.default.createFile(atPath: documents.appendingPathComponent("library.json").path, contents: Data("x".utf8))
        let nested = try directory("Documents/Nuvio")
        FileManager.default.createFile(atPath: nested.appendingPathComponent("nuvio-profiles.json").path, contents: Data("[]".utf8))
        let groupDirectory = try directory("Group")
        FileManager.default.createFile(atPath: groupDirectory.appendingPathComponent("feed.json").path, contents: Data())
        _ = try directory("Group/Library")

        var keychainQueries: [[String: Any]] = []
        let environment = FlowNetFreshStart.Environment(
            standardDefaults: standard,
            bundleDomain: bundleDomain,
            preferencesDirectory: preferences,
            dataDirectories: [documents],
            groupDefaults: group,
            groupDirectory: groupDirectory,
            deleteKeychainItems: { query in
                keychainQueries.append(query)
                return errSecSuccess
            }
        )

        XCTAssertTrue(FlowNetFreshStart.runIfNeeded(environment))

        // Preferences: the suites and the bundle domain are gone; Apple's are never touched.
        XCTAssertNil(UserDefaults(suiteName: suiteDomain)?.object(forKey: "nuvio.profiles"))
        XCTAssertNil(UserDefaults(suiteName: bundleDomain)?.object(forKey: "flownet.account.mode"))
        // Files: the folders stay, their contents go; the App Group keeps its Library folder.
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: documents.path), [])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: groupDirectory.path), ["Library"])
        XCTAssertNil(group.object(forKey: "topshelf.feed"))
        // Keychain: device-only items of this app; no query can reach iCloud Keychain.
        XCTAssertEqual(keychainQueries.count, 2)
        for query in keychainQueries {
            XCTAssertEqual(Set(query.keys), [kSecClass as String])
        }
        XCTAssertTrue(standard.bool(forKey: FlowNetFreshStart.markerKey))

        // Never again on this install.
        FileManager.default.createFile(atPath: documents.appendingPathComponent("new.json").path, contents: Data())
        XCTAssertFalse(FlowNetFreshStart.runIfNeeded(environment))
        XCTAssertEqual(keychainQueries.count, 2)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: documents.path), ["new.json"])
    }
}
