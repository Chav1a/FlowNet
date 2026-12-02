import XCTest
@testable import NuvioTV

/// Fork (FlowNet TV): the welcome screen's account choice. Nuvio Account keeps the existing sign-in
/// and sync; Local Account uses every feature from this Apple TV's own storage, with its own
/// profiles (Main first), Local Continue Watching and Library sources, and no Nuvio or iCloud sync.
final class FlowNetAccountModeTests: XCTestCase {
    private static let skippedLoginKey = "nuvio.auth.skippedLogin"
    private static let profilesKey = "nuvio.profiles"
    private static let activeProfileKey = "nuvio.active_profile_id"
    private static let lastActiveProfileKey = "nuvio.lastActiveProfileId"

    private var savedStandardValues: [String: Any] = [:]
    private var scratchSuites: [String] = []

    override func setUp() {
        super.setUp()
        for key in Self.savedKeys {
            savedStandardValues[key] = UserDefaults.standard.object(forKey: key)
        }
    }

    override func tearDown() {
        for key in Self.savedKeys {
            if let value = savedStandardValues[key] {
                UserDefaults.standard.set(value, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        for suite in scratchSuites {
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        super.tearDown()
    }

    private static var savedKeys: [String] {
        [
            FlowNetAccountMode.key, skippedLoginKey, profilesKey, activeProfileKey, lastActiveProfileKey,
            SettingsKey.iCloudSyncEnabled
        ]
    }

    private func scratchDefaults() -> UserDefaults {
        let name = "flownet.tests.account.\(UUID().uuidString)"
        scratchSuites.append(name)
        return UserDefaults(suiteName: name)!
    }

    // MARK: - The account mode

    func testTheRestoredStateDecidesTheAccountMode() {
        // A session is a Nuvio Account: existing signed-in users are never asked again.
        XCTAssertEqual(FlowNetAccountMode.resolved(hasSession: true, skippedLogin: false), .nuvio)
        XCTAssertEqual(FlowNetAccountMode.resolved(hasSession: true, skippedLogin: true), .nuvio)
        XCTAssertEqual(FlowNetAccountMode.resolved(hasSession: false, skippedLogin: true), .local)
        // Nothing chosen yet: the welcome screen shows.
        XCTAssertNil(FlowNetAccountMode.resolved(hasSession: false, skippedLogin: false))
    }

    func testTheModeIsKeptOnThisAppleTVOutsideSettingsSync() {
        let defaults = scratchDefaults()
        XCTAssertNil(FlowNetAccountMode.current(in: defaults))
        FlowNetAccountMode.set(.local, in: defaults)
        XCTAssertEqual(FlowNetAccountMode.current(in: defaults), .local)
        FlowNetAccountMode.set(.nuvio, in: defaults)
        XCTAssertEqual(FlowNetAccountMode.current(in: defaults), .nuvio)
        FlowNetAccountMode.set(nil, in: defaults)
        XCTAssertNil(FlowNetAccountMode.current(in: defaults))
        XCTAssertFalse(SettingsKey.all.contains(FlowNetAccountMode.key))
        XCTAssertEqual(FlowNetAccountMode.nuvio.title, "Nuvio Account")
        XCTAssertEqual(FlowNetAccountMode.local.title, "Local Account")
    }

    /// Change Account away from Nuvio puts the session away rather than signing out: the sign-out
    /// observer recognises it once (and so leaves the account being switched to alone), and with no
    /// session to bring back, Nuvio Account asks for a sign-in. A real retained session coming back
    /// needs the Keychain, so a device.
    @MainActor
    func testChangeAccountPutsTheSessionAwayWithoutSigningOut() {
        UserDefaults.standard.set(false, forKey: Self.skippedLoginKey)
        let auth = AuthManager()
        FlowNetAccountMode.current = .nuvio
        auth.deactivateSessionForAccountSwitch()
        XCTAssertFalse(auth.isAuthenticated)
        XCTAssertNil(FlowNetAccountMode.current, "no account is active until one is chosen")
        XCTAssertTrue(auth.consumeAccountSwitchDeactivation())
        XCTAssertFalse(auth.consumeAccountSwitchDeactivation(), "answers once")
        XCTAssertFalse(auth.reactivateRetainedSession(), "without a retained session, sign in")
        XCTAssertTrue(auth.shouldShowLoginGate)
    }

    @MainActor
    func testLocalAccountNeedsNoSignInAndChangeAccountReturnsToTheWelcomeScreen() {
        // The test host has no stored Nuvio session.
        UserDefaults.standard.set(false, forKey: Self.skippedLoginKey)
        let auth = AuthManager()
        XCTAssertFalse(auth.isAuthenticated)
        XCTAssertNil(auth.accountMode)
        XCTAssertTrue(auth.shouldShowLoginGate, "the welcome screen shows first")

        // Local Account, on the welcome screen.
        auth.skipLogin()
        XCTAssertEqual(auth.accountMode, .local)
        XCTAssertEqual(FlowNetAccountMode.current, .local)
        XCTAssertFalse(auth.shouldShowLoginGate)

        // Restarting the app keeps Local Account, without the welcome screen or a sign-in.
        let relaunched = AuthManager()
        XCTAssertEqual(relaunched.accountMode, .local)
        XCTAssertEqual(FlowNetAccountMode.current, .local)
        XCTAssertFalse(relaunched.shouldShowLoginGate)

        // Settings → Account → Change Account, and Nuvio Account on the welcome screen.
        relaunched.requireLogin()
        XCTAssertNil(relaunched.accountMode)
        XCTAssertNil(FlowNetAccountMode.current)
        XCTAssertTrue(relaunched.shouldShowLoginGate)
    }

    // MARK: - Continue Watching and Library sources

    func testLocalAccountOffersLocalSourcesInsteadOfNuvioSyncAndNuvioLibrary() {
        let store = scratchDefaults()

        FlowNetAccountMode.current = .local
        XCTAssertEqual(RemoteTrackingState.availableProgressSources(in: store), [.nuvioSync])
        XCTAssertEqual(RemoteTrackingState.availableLibrarySources(in: store), [.local])
        XCTAssertEqual(RemoteTrackingState.availableProgressSources(in: store).map(\.label), ["Local"])
        XCTAssertEqual(RemoteTrackingState.availableLibrarySources(in: store).map(\.label), ["Local"])
        XCTAssertEqual(TraktSettingsStore.watchProgressSource(in: store).label, "Local")
        XCTAssertEqual(TraktSettingsStore.librarySourceMode(in: store).label, "Local")
        XCTAssertEqual(SimklHistoryTransferSource.nuvioSync.label, "Local")
        XCTAssertEqual(SimklLibraryTransferSource.nuvioLibrary.label, "Local")
        XCTAssertEqual(SimklProgressTransferSource.nuvioSync.label, "Local")

        // Nuvio Account keeps its account-backed sources exactly as before.
        FlowNetAccountMode.current = .nuvio
        XCTAssertEqual(TraktWatchProgressSource.nuvioSync.label, "Nuvio Sync")
        XCTAssertEqual(TraktLibrarySourceMode.local.label, "Nuvio Library")
        XCTAssertEqual(SimklHistoryTransferSource.nuvioSync.label, "Nuvio Sync")
        XCTAssertEqual(SimklLibraryTransferSource.nuvioLibrary.label, "Nuvio Library")
    }

    func testADisconnectedTrackerFallsBackToLocal() {
        FlowNetAccountMode.current = .local
        let store = scratchDefaults()
        // Trakt and Simkl were chosen, then disconnected (no credentials in this store).
        store.set(TraktWatchProgressSource.trakt.rawValue, forKey: SettingsKey.traktWatchProgressSource)
        store.set(TraktLibrarySourceMode.simkl.rawValue, forKey: SettingsKey.traktLibrarySourceMode)

        RemoteTrackingState.normalizeWatchProgressSource(in: store)
        RemoteTrackingState.normalizeLibrarySource(in: store)

        XCTAssertEqual(TraktSettingsStore.watchProgressSource(in: store), .nuvioSync)
        XCTAssertEqual(TraktSettingsStore.watchProgressSource(in: store).label, "Local")
        XCTAssertEqual(TraktSettingsStore.librarySourceMode(in: store), .local)
        XCTAssertEqual(TraktSettingsStore.librarySourceMode(in: store).label, "Local")
    }

    // MARK: - Nothing leaves this Apple TV

    @MainActor
    func testLocalAccountKeepsSettingsOffICloudWhateverTheSwitchSays() {
        UserDefaults.standard.set(true, forKey: SettingsKey.iCloudSyncEnabled)
        FlowNetAccountMode.current = .local
        XCTAssertFalse(ICloudSettingsSyncManager.shared.isActive)
        FlowNetAccountMode.current = .nuvio
        XCTAssertTrue(ICloudSettingsSyncManager.shared.isActive)
        UserDefaults.standard.set(false, forKey: SettingsKey.iCloudSyncEnabled)
        XCTAssertFalse(ICloudSettingsSyncManager.shared.isActive)
    }

    // MARK: - Updates

    func testAnInstalledVersionNewerThanTheLatestReleaseIsNotOfferedADowngrade() throws {
        let installed = try XCTUnwrap(NumericReleaseVersion(tag: "1.0.1"))
        let published = try XCTUnwrap(NumericReleaseVersion(tag: "v1.0.0"))
        XCTAssertFalse(published > installed)
        XCTAssertTrue(try XCTUnwrap(NumericReleaseVersion(tag: "v1.0.2")) > installed)
    }
}

/// Fork (FlowNet TV): Local Account profiles, on the existing profile storage.
@MainActor
final class FlowNetLocalProfileTests: XCTestCase {
    private static let standardKeys = [
        FlowNetAccountMode.key, "nuvio.profiles", "nuvio.active_profile_id", "nuvio.lastActiveProfileId"
    ]

    private var tempDir: URL!
    private var savedValues: [String: Any] = [:]
    private var touchedProfileIDs: Set<String> = []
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
        }
        UserDefaults.standard.set(Data("[]".utf8), forKey: "nuvio.profiles")
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("flownet-local-profiles-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        // A fresh install: only the placeholder profile.
        let guest = Profile(id: "guest", name: "Nuvio Guest", isAdmin: true)
        let data = try JSONEncoder().encode([StoredProfile(from: guest)])
        try data.write(to: tempDir.appendingPathComponent("nuvio-profiles.json"))
        FlowNetAccountMode.current = .local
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

    func testLocalAccountStartsWithMainThenAddsSwitchesAndDeletesProfiles() throws {
        let manager = try ProfileManager(baseDir: tempDir.path)
        let viewModel = ProfileViewModel(profileManager: manager)
        touchedProfileIDs.formUnion(["guest", ProfileViewModel.localMainProfileID])
        XCTAssertFalse(viewModel.hasLocalProfiles, "a fresh install holds only the placeholder")

        // First choice of Local Account: Main, the primary profile.
        viewModel.setUpLocalAccount()
        XCTAssertEqual(viewModel.profiles.map(\.name), ["Main"])
        XCTAssertEqual(viewModel.profiles.first?.isAdmin, true)
        XCTAssertEqual(viewModel.activeProfile?.id, ProfileViewModel.localMainProfileID)
        XCTAssertTrue(viewModel.hasLocalProfiles)
        XCTAssertTrue(viewModel.canAddProfile)

        // Add Profile, as on who's watching.
        let kids = try manager.createProfile(input: CreateProfileInput(name: "Kids"))
        touchedProfileIDs.insert(kids.id)
        viewModel.loadProfiles()
        XCTAssertEqual(viewModel.profiles.map(\.name), ["Main", "Kids"])
        XCTAssertNotEqual(kids.id, ProfileViewModel.localMainProfileID)

        // Choosing Local Account again, or restarting, keeps the profiles as they are.
        viewModel.setUpLocalAccount()
        XCTAssertEqual(viewModel.profiles.map(\.name), ["Main", "Kids"])
        let reloaded = ProfileViewModel(profileManager: try ProfileManager(baseDir: tempDir.path))
        XCTAssertEqual(reloaded.profiles.map(\.name), ["Main", "Kids"])

        // Switch to Kids; its data stays its own.
        try manager.switchProfile(id: kids.id)
        viewModel.loadActiveProfile()
        XCTAssertEqual(viewModel.activeProfile?.id, kids.id)
        XCTAssertEqual(ProfileSettings.activeProfileID, kids.id)
        let marker = "flownet.tests.profileMarker"
        ProfileSettings.store(for: kids.id).set("kids", forKey: marker)
        let continueWatchingKey = "nuvio.tv.continueWatching.items.\(kids.id)"
        UserDefaults.standard.set(Data("[]".utf8), forKey: continueWatchingKey)
        XCTAssertNil(ProfileSettings.store(for: ProfileViewModel.localMainProfileID).string(forKey: marker))

        // The primary profile can't be deleted.
        XCTAssertFalse(viewModel.deleteLocalProfile(id: ProfileViewModel.localMainProfileID))
        XCTAssertEqual(viewModel.profiles.count, 2)

        // Deleting the active profile hands over to Main and removes its data.
        XCTAssertTrue(viewModel.deleteLocalProfile(id: kids.id))
        XCTAssertEqual(viewModel.profiles.map(\.name), ["Main"])
        XCTAssertEqual(viewModel.activeProfile?.id, ProfileViewModel.localMainProfileID)
        XCTAssertEqual(ProfileSettings.activeProfileID, ProfileViewModel.localMainProfileID)
        XCTAssertNil(UserDefaults.standard.object(forKey: continueWatchingKey))
        XCTAssertNil(ProfileSettings.store(for: kids.id).string(forKey: marker))

        // A new profile that reuses the id starts clean.
        let next = try manager.createProfile(input: CreateProfileInput(name: "Guest Room"))
        touchedProfileIDs.insert(next.id)
        XCTAssertEqual(next.id, kids.id)
        XCTAssertNil(ProfileSettings.store(for: next.id).string(forKey: marker))
    }

    func testANuvioAccountNeverDeletesProfilesThroughLocalAccount() throws {
        let manager = try ProfileManager(baseDir: tempDir.path)
        let viewModel = ProfileViewModel(profileManager: manager)
        touchedProfileIDs.formUnion(["guest", ProfileViewModel.localMainProfileID])
        viewModel.setUpLocalAccount()
        let other = try manager.createProfile(input: CreateProfileInput(name: "Other"))
        touchedProfileIDs.insert(other.id)
        viewModel.loadProfiles()

        FlowNetAccountMode.current = .nuvio
        XCTAssertFalse(viewModel.deleteLocalProfile(id: other.id))
        XCTAssertEqual(viewModel.profiles.count, 2)
    }
}
