import XCTest
@testable import NuvioTV

/// Fork (FlowNet): reversible switching between Local Account and Nuvio Account
/// (`LocalAccountArchive`). Everything here runs on scratch defaults domains, a temporary folder and
/// an in-memory Keychain: no test touches the app's own settings, files or credentials.
final class FlowNetLocalAccountArchiveTests: XCTestCase {
    private var scratchName = ""
    private var defaults: UserDefaults!
    private var folder: URL!
    private var keychain: FakeLocalAccountKeychain!
    private var archive: LocalAccountArchive!

    private var dataRoot: URL { folder.appendingPathComponent("data", isDirectory: true) }
    private var cacheRoot: URL { folder.appendingPathComponent("cache", isDirectory: true) }
    private var archiveFolder: URL { folder.appendingPathComponent("archive", isDirectory: true) }
    private func suite(_ id: String) -> String { "\(scratchName).profile.\(id)" }

    override func setUpWithError() throws {
        try super.setUpWithError()
        scratchName = "flownet.tests.localAccountArchive.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: "\(scratchName).standard"))
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(scratchName, isDirectory: true)
        keychain = FakeLocalAccountKeychain(kept: ["session"])
        archive = LocalAccountArchive(configuration: .init(
            defaults: defaults,
            defaultsDomain: "\(scratchName).standard",
            profileSuitePrefix: "\(scratchName).profile",
            archiveDomainPrefix: "\(scratchName).archive",
            keptKeyPrefixes: ["flownet.", "nuvio.auth."],
            fileRoots: ["data": dataRoot, "cache": cacheRoot],
            archiveDirectoryCandidates: [archiveFolder],
            keychain: keychain
        ))

        // A Local Account with two profiles.
        defaults.set("local", forKey: "theme")
        defaults.set(Data("[1,2]".utf8), forKey: "nuvio.profiles")
        defaults.set(true, forKey: "nuvio.auth.skippedLogin")
        defaults.setPersistentDomain(["name": "Main", "trakt.connected": true], forName: suite("1"))
        defaults.setPersistentDomain(["name": "Kids"], forName: suite("2"))
        try write("local profiles", to: dataRoot.appendingPathComponent("profiles.json"))
        try write("local history", to: cacheRoot.appendingPathComponent("Library/items.1"))
        keychain.live = ["trakt|1": "local-trakt", "plex|2": "local-plex", "session|session": "device"]
    }

    override func tearDownWithError() throws {
        for domain in ["standard", "profile.1", "profile.2", "archive.standard", "archive.suite.1", "archive.suite.2"] {
            UserDefaults.standard.removePersistentDomain(forName: "\(scratchName).\(domain)")
        }
        try? FileManager.default.removeItem(at: folder)
        try super.tearDownWithError()
    }

    // MARK: - Local → Nuvio → Local

    func testLocalAccountIsSetAsideAndComesBackUnchanged() throws {
        try archive.archive(profileIDs: ["1", "2"])
        XCTAssertEqual(archive.state, .archived)
        XCTAssertTrue(archive.hasArchive)

        // Set aside: the live folders are empty and no Local Account credential is readable.
        XCTAssertEqual(try contents(of: dataRoot), [])
        XCTAssertEqual(try contents(of: cacheRoot), [])
        XCTAssertEqual(keychain.live, ["session|session": "device"], "only the device's own item stays live")

        // The sign-out reset clears the live storage, and a Nuvio Account uses it.
        signOutReset()
        defaults.set("nuvio", forKey: "theme")
        defaults.set("x", forKey: "nuvioOnly")
        defaults.setPersistentDomain(["name": "Nuvio profile 1"], forName: suite("1"))
        try write("nuvio profiles", to: dataRoot.appendingPathComponent("profiles.json"))
        keychain.live["trakt|1"] = "nuvio-trakt"
        defaults.set(false, forKey: "nuvio.auth.skippedLogin")

        // Signing out of the Nuvio Account, then choosing Local Account.
        signOutReset()
        try archive.restore()

        XCTAssertNil(archive.state)
        XCTAssertFalse(archive.hasArchive)
        XCTAssertEqual(defaults.string(forKey: "theme"), "local")
        XCTAssertNil(defaults.object(forKey: "nuvioOnly"), "nothing of the Nuvio Account follows")
        XCTAssertEqual(defaults.data(forKey: "nuvio.profiles"), Data("[1,2]".utf8))
        XCTAssertEqual(defaults.persistentDomain(forName: suite("1"))?["name"] as? String, "Main")
        XCTAssertEqual(defaults.persistentDomain(forName: suite("1"))?["trakt.connected"] as? Bool, true)
        XCTAssertEqual(defaults.persistentDomain(forName: suite("2"))?["name"] as? String, "Kids")
        XCTAssertEqual(try read(dataRoot.appendingPathComponent("profiles.json")), "local profiles")
        XCTAssertEqual(try read(cacheRoot.appendingPathComponent("Library/items.1")), "local history")
        XCTAssertEqual(keychain.live, ["trakt|1": "local-trakt", "plex|2": "local-plex", "session|session": "device"])
        XCTAssertTrue(keychain.archived.isEmpty)
        // The archive is gone once the Local Account is back.
        XCTAssertTrue(defaults.persistentDomain(forName: "\(scratchName).archive.standard")?.isEmpty ?? true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: archiveFolder.path))
        // Device keys are never archived or restored: the app sets Local Account itself.
        XCTAssertFalse(defaults.bool(forKey: "nuvio.auth.skippedLogin"))
    }

    func testCancellingTheNuvioSignInBringsTheLocalAccountBack() throws {
        try archive.archive(profileIDs: ["1", "2"])
        signOutReset()                       // the clean slate the Nuvio sign-in starts from
        try archive.restore()               // Back on the sign-in, then Local Account
        XCTAssertEqual(defaults.string(forKey: "theme"), "local")
        XCTAssertEqual(try read(dataRoot.appendingPathComponent("profiles.json")), "local profiles")
        XCTAssertEqual(keychain.live["trakt|1"], "local-trakt")
    }

    func testAnArchiveIsNeverOverwrittenAndARestoreNeedsOne() throws {
        XCTAssertThrowsError(try archive.restore()) { error in
            XCTAssertEqual(error as? LocalAccountArchive.ArchiveError, .nothingToRestore)
        }
        try archive.archive(profileIDs: ["1", "2"])
        XCTAssertThrowsError(try archive.archive(profileIDs: [])) { error in
            XCTAssertEqual(error as? LocalAccountArchive.ArchiveError, .alreadyArchived)
        }
        XCTAssertEqual(keychain.archived["trakt|1"], "local-trakt", "the first archive is untouched")
    }

    // MARK: - Failures and interruptions lose nothing

    func testAFailedArchiveChangesNothing() throws {
        keychain.failAfterMoving = 1
        XCTAssertThrowsError(try archive.archive(profileIDs: ["1", "2"]))
        XCTAssertNil(archive.state)
        assertLocalAccountIsLive()
    }

    func testASwitchInterruptedWhileArchivingIsUndoneAtLaunch() throws {
        try archive.archive(profileIDs: ["1", "2"])
        defaults.set(LocalAccountArchive.State.archiving.rawValue, forKey: LocalAccountArchive.stateKey)
        archive.recoverIfNeeded()
        XCTAssertNil(archive.state)
        assertLocalAccountIsLive()
    }

    func testASwitchInterruptedBeforeTheResetIsUndoneAtLaunch() throws {
        // Set aside, but Local Account is still chosen: the live settings were never cleared.
        try archive.archive(profileIDs: ["1", "2"])
        archive.recoverIfNeeded()
        XCTAssertNil(archive.state)
        assertLocalAccountIsLive()
    }

    func testANuvioAccountInUseKeepsTheArchiveAcrossLaunches() throws {
        try archive.archive(profileIDs: ["1", "2"])
        defaults.set(false, forKey: "nuvio.auth.skippedLogin")
        signOutReset()
        archive.recoverIfNeeded()
        XCTAssertEqual(archive.state, .archived)
        XCTAssertEqual(keychain.archived["plex|2"], "local-plex")
        XCTAssertNil(keychain.live["plex|2"])
    }

    func testAnInterruptedReturnIsFinishedAtLaunch() throws {
        try archive.archive(profileIDs: ["1", "2"])
        defaults.set(false, forKey: "nuvio.auth.skippedLogin")
        signOutReset()
        defaults.set(LocalAccountArchive.State.restoring.rawValue, forKey: LocalAccountArchive.stateKey)
        archive.recoverIfNeeded()
        XCTAssertNil(archive.state)
        XCTAssertTrue(defaults.bool(forKey: "nuvio.auth.skippedLogin"))
        XCTAssertEqual(FlowNetAccountMode.current(in: defaults), .local)
        XCTAssertEqual(defaults.string(forKey: "theme"), "local")
        XCTAssertEqual(keychain.live["trakt|1"], "local-trakt")
    }

    func testAReinstallDropsLocalAccountItemsNoOneOwns() {
        keychain.archived = ["trakt|1": "orphan"]
        archive.recoverIfNeeded()           // no install marker: a fresh install
        XCTAssertTrue(keychain.archived.isEmpty)
        defaults.set(true, forKey: "nuvio.auth.installMarker")
        keychain.archived = ["trakt|1": "kept"]
        archive.recoverIfNeeded()
        XCTAssertEqual(keychain.archived["trakt|1"], "kept")
    }

    // MARK: - What a physical Apple TV does differently

    /// The failure seen on device: physical Apple TVs refuse writes to Application Support (and
    /// Documents), Cocoa error 513, while the Simulator allows them. Archiving used to move that whole
    /// folder, so it failed at its first step. A folder the app can't write to can't hold anything it
    /// saved: it is left where it is, and the rest is still set aside and brought back.
    func testAReadOnlySystemFolderIsLeftWhereItIs() throws {
        let system = folder.appendingPathComponent("system", isDirectory: true)
        try write("system's", to: system.appendingPathComponent("Info.plist"))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: system.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: system.path) }
        XCTAssertFalse(FileManager.default.isWritableFile(atPath: system.path), "the test folder must be read-only")
        archive = LocalAccountArchive(configuration: .init(
            defaults: defaults,
            defaultsDomain: "\(scratchName).standard",
            profileSuitePrefix: "\(scratchName).profile",
            archiveDomainPrefix: "\(scratchName).archive",
            keptKeyPrefixes: ["flownet.", "nuvio.auth."],
            fileRoots: ["application-support": system, "data": dataRoot, "cache": cacheRoot],
            archiveDirectoryCandidates: [archiveFolder],
            keychain: keychain
        ))

        try archive.archive(profileIDs: ["1", "2"])
        XCTAssertEqual(archive.state, .archived)
        XCTAssertEqual(try read(system.appendingPathComponent("Info.plist")), "system's")
        XCTAssertEqual(try contents(of: dataRoot), [])

        signOutReset()
        try archive.restore()
        XCTAssertEqual(try read(system.appendingPathComponent("Info.plist")), "system's")
        XCTAssertEqual(try read(dataRoot.appendingPathComponent("profiles.json")), "local profiles")
        XCTAssertEqual(keychain.live["trakt|1"], "local-trakt")
    }

    /// "Nothing was changed or lost" is said only when it is true. When putting back fails too,
    /// the switch reports it, keeps what didn't go back in the archive, and the next launch finishes.
    func testARollbackThatFailsLosesNothingAndIsFinishedAtLaunch() throws {
        keychain.failAfterMoving = 1
        keychain.failNextRestore = true
        XCTAssertThrowsError(try archive.archive(profileIDs: ["1", "2"])) { error in
            XCTAssertTrue(error is LocalAccountArchive.RollbackIncomplete, "\(error)")
        }
        XCTAssertEqual(archive.state, .archiving)
        // Every credential is either live or set aside: none is lost.
        XCTAssertEqual(keychain.live.merging(keychain.archived) { live, _ in live },
                       ["trakt|1": "local-trakt", "plex|2": "local-plex", "session|session": "device"])
        XCTAssertEqual(try read(dataRoot.appendingPathComponent("profiles.json")), "local profiles")

        keychain.failAfterMoving = nil
        archive.recoverIfNeeded()
        XCTAssertNil(archive.state)
        assertLocalAccountIsLive()
    }

    func testAFailureNamesItsStepAndCodeButNoCredential() {
        let keychainFailure = LocalAccountArchive.stepFailure(
            LocalAccountKeychainError(operation: "list", status: -34018), step: "archive")
        XCTAssertEqual(keychainFailure.description, "keychain.list (-34018)")
        let fileFailure = LocalAccountArchive.stepFailure(
            NSError(domain: NSCocoaErrorDomain, code: 513), step: "files.application-support.move")
        XCTAssertEqual(fileFailure.description, "files.application-support.move (513)")
    }

    // MARK: - Helpers

    /// What the sign-out reset does to the storage the archive covers: settings, suites, files and
    /// credentials of the live account go.
    private func signOutReset() {
        for key in ["theme", "nuvioOnly", "nuvio.profiles"] { defaults.removeObject(forKey: key) }
        for id in ["1", "2"] { defaults.removePersistentDomain(forName: suite(id)) }
        for root in [dataRoot, cacheRoot] {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }
        keychain.live = keychain.live.filter { $0.key.hasPrefix("session|") }
    }

    private func assertLocalAccountIsLive(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(defaults.string(forKey: "theme"), "local", file: file, line: line)
        XCTAssertEqual(defaults.persistentDomain(forName: suite("1"))?["name"] as? String, "Main", file: file, line: line)
        XCTAssertEqual(try? read(dataRoot.appendingPathComponent("profiles.json")), "local profiles", file: file, line: line)
        XCTAssertEqual(try? read(cacheRoot.appendingPathComponent("Library/items.1")), "local history", file: file, line: line)
        XCTAssertEqual(keychain.live, ["trakt|1": "local-trakt", "plex|2": "local-plex", "session|session": "device"],
                       file: file, line: line)
        XCTAssertTrue(keychain.archived.isEmpty, file: file, line: line)
        XCTAssertTrue(defaults.persistentDomain(forName: "\(scratchName).archive.standard")?.isEmpty ?? true,
                      file: file, line: line)
        XCTAssertFalse(FileManager.default.fileExists(atPath: archiveFolder.path), file: file, line: line)
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ url: URL) throws -> String {
        String(decoding: try Data(contentsOf: url), as: UTF8.self)
    }

    private func contents(of url: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.path)
    }
}

/// The Keychain as `service|account` → secret, with the system implementation's rules: kept
/// services never move, and a moved item replaces a leftover with the same name.
private final class FakeLocalAccountKeychain: LocalAccountKeychain {
    var live: [String: String] = [:]
    var archived: [String: String] = [:]
    var failAfterMoving: Int?
    var failNextRestore = false
    private let kept: Set<String>

    init(kept: Set<String>) { self.kept = kept }

    func archiveItems() throws {
        var moved = 0
        for (key, secret) in live.sorted(by: { $0.key < $1.key }) {
            guard let service = key.split(separator: "|").first, !kept.contains(String(service)) else { continue }
            if let limit = failAfterMoving, moved == limit { throw LocalAccountKeychainError(status: -25300) }
            archived[key] = secret
            live[key] = nil
            moved += 1
        }
    }

    func restoreItems() throws {
        if failNextRestore {
            failNextRestore = false
            throw LocalAccountKeychainError(operation: "move", status: -25299)
        }
        for (key, secret) in archived { live[key] = secret }
        archived.removeAll()
    }

    func discardArchivedItems() { archived.removeAll() }
}
