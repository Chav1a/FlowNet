import Foundation
import Security
import os

private let archiveLog = Logger(subsystem: "chav1a.flownet", category: "localAccountArchive")

/// Fork (FlowNet): keeps a Local Account on this Apple TV while a Nuvio Account is in use, and
/// brings it back when Local Account is chosen again.
///
/// Only one account's data is ever live. Choosing Nuvio Account sets the Local Account aside, and
/// the existing sign-out reset then clears the live storage, so the Nuvio Account starts from the
/// same clean slate as after any sign-out:
///
/// - **Settings:** the app's standard defaults (except device keys, `keptKeyPrefixes`) and each
///   profile's settings suite are copied into separate archive domains.
/// - **Files:** the contents of the app's data folders (`fileRoots`) move into the archive folder.
///   The folders themselves stay: some are the system's (Application Support, Documents), which a
///   physical Apple TV doesn't let the app rename or write to. A folder or item the app can't write
///   to can't hold anything the app saved, so it is left where it is.
/// - **Keychain:** the app's items move under an archive service name; they stay in the Keychain.
///
/// Nothing reads the archive: not Nuvio sync, iCloud settings sync, the sign-out reset or any
/// profile. Profile ids can't collide and no credential is visible to the other account. Every step
/// is recorded (`stateKey`), so a switch interrupted by a crash or a forced quit is finished or
/// rolled back on the next launch (`recoverIfNeeded`), never left half-done. Failures are logged
/// with the step and its error code, never with a credential or its account name.
final class LocalAccountArchive {
    enum State: String {
        /// Copying and moving the Local Account aside; the live data is still authoritative.
        case archiving
        /// Set aside; the live storage belongs to Nuvio Account (or nothing yet).
        case archived
        /// Bringing it back; the archive is authoritative until this finishes.
        case restoring
    }

    enum ArchiveError: Error, Equatable {
        case alreadyArchived
        case nothingToRestore
        case noArchiveFolder
    }

    /// A step that failed, and its error code (an `NSError` code, or an `OSStatus` for the Keychain).
    struct StepFailure: Error, Equatable, CustomStringConvertible {
        let step: String
        let code: Int
        var description: String { "\(step) (\(code))" }
    }

    /// Setting the Local Account aside failed, and putting back what had already moved failed too.
    /// Nothing is lost: what didn't go back stays in the archive, and the next launch puts it back.
    struct RollbackIncomplete: Error, Equatable {
        let failure: StepFailure
    }

    struct Configuration {
        /// The app's standard defaults and the name of their persistent domain.
        var defaults: UserDefaults
        var defaultsDomain: String
        /// Profile settings suites are `<profileSuitePrefix>.<profile id>`.
        var profileSuitePrefix: String
        /// Archive domains are `<archiveDomainPrefix>.standard` and `<archiveDomainPrefix>.suite.<id>`.
        var archiveDomainPrefix: String
        /// Standard keys that belong to this Apple TV, not to an account; never archived or restored.
        var keptKeyPrefixes: [String]
        /// The app's data folders, by a stable name used inside the archive folder.
        var fileRoots: [String: URL]
        /// Where the folders' contents go: the first that exists or can be created.
        var archiveDirectoryCandidates: [URL]
        var keychain: LocalAccountKeychain
    }

    static let stateKey = "flownet.localAccount.archiveState"
    static let profileIDsKey = "flownet.localAccount.archivedProfileIDs"
    static let directoryKey = "flownet.localAccount.archiveDirectory"
    /// Folders whose live contents a restore already cleared, so an interrupted restore never clears
    /// what it had already put back.
    static let clearedRootsKey = "flownet.localAccount.clearedRoots"
    static let skippedLoginKey = "nuvio.auth.skippedLogin"
    static let installMarkerKey = "nuvio.auth.installMarker"

    private let configuration: Configuration
    private let fileManager = FileManager.default

    init(configuration: Configuration) {
        self.configuration = configuration
    }

    // MARK: - State

    var state: State? {
        State(rawValue: configuration.defaults.string(forKey: Self.stateKey) ?? "")
    }

    /// A Local Account is set aside and can be brought back.
    var hasArchive: Bool { state == .archived || state == .restoring }

    private func setState(_ state: State?) {
        if let state {
            configuration.defaults.set(state.rawValue, forKey: Self.stateKey)
        } else {
            configuration.defaults.removeObject(forKey: Self.stateKey)
        }
    }

    // MARK: - Setting the Local Account aside

    /// Sets the Local Account aside. The caller then clears the live storage with the sign-out
    /// reset. On failure everything is put back and the step that failed is thrown; if putting back
    /// fails too, `RollbackIncomplete` is thrown and the next launch finishes it.
    func archive(profileIDs: [String]) throws {
        guard state == nil else { throw ArchiveError.alreadyArchived }
        guard let directory = makeArchiveDirectory() else {
            archiveLog.error("archive: no archive folder could be created")
            throw ArchiveError.noArchiveFolder
        }
        configuration.defaults.set(directory.path, forKey: Self.directoryKey)
        setState(.archiving)
        do {
            let standard = (configuration.defaults.persistentDomain(forName: configuration.defaultsDomain) ?? [:])
                .filter { !isKept($0.key) }
            setDomain(standard, named: archiveName("standard"))
            let ids = Array(Set(profileIDs)).sorted()
            for id in ids {
                setDomain(configuration.defaults.persistentDomain(forName: suiteName(id)) ?? [:],
                          named: archiveName("suite.\(id)"))
            }
            configuration.defaults.set(ids, forKey: Self.profileIDsKey)
            for (name, root) in configuration.fileRoots.sorted(by: { $0.key < $1.key }) {
                try archiveContents(of: root, named: name, into: directory)
            }
            try configuration.keychain.archiveItems()
            setState(.archived)
            archiveLog.info("archive: Local Account set aside (\(ids.count, privacy: .public) profiles)")
        } catch {
            let failure = Self.stepFailure(error, step: "archive")
            archiveLog.error("archive failed at \(failure.description, privacy: .public)")
            guard rollBack() else { throw RollbackIncomplete(failure: failure) }
            throw failure
        }
    }

    // MARK: - Bringing the Local Account back

    /// Brings the Local Account back over the live storage, which the caller has cleared with the
    /// sign-out reset. Safe to run again after an interruption; on failure the archive stays.
    func restore() throws {
        guard hasArchive else { throw ArchiveError.nothingToRestore }
        setState(.restoring)
        do {
            let defaults = configuration.defaults
            let archived = domain(named: archiveName("standard"))
            let live = defaults.persistentDomain(forName: configuration.defaultsDomain) ?? [:]
            for key in live.keys where !isKept(key) && archived[key] == nil {
                defaults.removeObject(forKey: key)
            }
            for (key, value) in archived where !isKept(key) {
                defaults.set(value, forKey: key)
            }
            for id in archivedProfileIDs {
                let suite = domain(named: archiveName("suite.\(id)"))
                if suite.isEmpty {
                    defaults.removePersistentDomain(forName: suiteName(id))
                } else {
                    defaults.setPersistentDomain(suite, forName: suiteName(id))
                }
            }
            if let directory = archiveDirectory {
                for (name, root) in configuration.fileRoots.sorted(by: { $0.key < $1.key }) {
                    try restoreContents(of: root, named: name, from: directory)
                }
            }
            try configuration.keychain.restoreItems()
        } catch {
            let failure = Self.stepFailure(error, step: "restore")
            archiveLog.error("restore failed at \(failure.description, privacy: .public); the archive stays")
            throw failure
        }
        discardArchive()
        archiveLog.info("restore: Local Account back")
    }

    // MARK: - Recovery

    /// Finishes or undoes a switch a crash, a forced quit or an earlier failure interrupted. Run at
    /// launch, before the app reads any profile.
    func recoverIfNeeded() {
        switch state {
        case .archiving?:
            // The live data is still the Local Account's: put back what had already moved.
            _ = rollBack()
        case .archived?:
            // Still signed in to nothing and Local Account still chosen: the switch stopped before
            // the live storage was cleared, so the live data is complete. Put the rest back.
            if configuration.defaults.bool(forKey: Self.skippedLoginKey) {
                _ = rollBack()
            }
        case .restoring?:
            if (try? restore()) != nil {
                configuration.defaults.set(true, forKey: Self.skippedLoginKey)
                FlowNetAccountMode.set(.local, in: configuration.defaults)
            }
        case nil:
            // A reinstall keeps Keychain items but not settings: Local Account items set aside by
            // the deleted install are no one's any more.
            if !configuration.defaults.bool(forKey: Self.installMarkerKey) {
                configuration.keychain.discardArchivedItems()
            }
        }
    }

    // MARK: - Files

    /// Moves what the app saved in [root] into `<archive>/<name>`. The folder itself stays.
    private func archiveContents(of root: URL, named name: String, into directory: URL) throws {
        let children = (try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        guard !children.isEmpty else { return }
        guard fileManager.isWritableFile(atPath: root.path) else {
            // Physical Apple TVs refuse writes to Application Support and Documents (Cocoa 513):
            // nothing the app saved can be in such a folder.
            archiveLog.info("archive: \(name, privacy: .public) is read-only here; nothing of the app's to move")
            return
        }
        let target = directory.appendingPathComponent(name, isDirectory: true)
        try step("files.\(name).create") {
            try fileManager.createDirectory(at: target, withIntermediateDirectories: true)
        }
        for child in children {
            guard fileManager.isWritableFile(atPath: child.path) else { continue }
            let destination = target.appendingPathComponent(child.lastPathComponent)
            try step("files.\(name).move") {
                if fileManager.fileExists(atPath: destination.path) {
                    try fileManager.removeItem(at: destination)
                }
                try fileManager.moveItem(at: child, to: destination)
            }
        }
    }

    /// Replaces what is live in [root] with `<archive>/<name>`: first clears the live contents (once,
    /// even across interruptions), then moves the archived items back.
    private func restoreContents(of root: URL, named name: String, from directory: URL) throws {
        let source = directory.appendingPathComponent(name, isDirectory: true)
        guard fileManager.fileExists(atPath: source.path) else { return }
        var cleared = configuration.defaults.stringArray(forKey: Self.clearedRootsKey) ?? []
        if !cleared.contains(name) {
            for child in (try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
            where fileManager.isWritableFile(atPath: child.path) {
                try step("files.\(name).clear") { try fileManager.removeItem(at: child) }
            }
            cleared.append(name)
            configuration.defaults.set(cleared, forKey: Self.clearedRootsKey)
        }
        try step("files.\(name).create") {
            try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        }
        try putBack(from: source, to: root, name: name)
    }

    /// Moves every item of [source] back into [root], replacing anything with the same name, and
    /// removes [source] once it is empty.
    private func putBack(from source: URL, to root: URL, name: String) throws {
        for child in (try? fileManager.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)) ?? [] {
            let destination = root.appendingPathComponent(child.lastPathComponent)
            try step("files.\(name).putBack") {
                if fileManager.fileExists(atPath: destination.path) {
                    try fileManager.removeItem(at: destination)
                }
                try fileManager.moveItem(at: child, to: destination)
            }
        }
        try? fileManager.removeItem(at: source)
    }

    // MARK: - Helpers

    /// Undoes `archive`: the moved items and Keychain items go back, the copies are deleted. The
    /// live settings were only copied, never removed, so they are already in place. Returns false,
    /// keeping the state and the archive for the next launch, when anything couldn't go back.
    private func rollBack() -> Bool {
        var complete = true
        if let directory = archiveDirectory {
            for (name, root) in configuration.fileRoots {
                let source = directory.appendingPathComponent(name, isDirectory: true)
                guard fileManager.fileExists(atPath: source.path) else { continue }
                do {
                    try putBack(from: source, to: root, name: name)
                } catch {
                    complete = false
                    archiveLog.error("rollback: \(Self.stepFailure(error, step: "files.\(name)").description, privacy: .public)")
                }
            }
        }
        do {
            try configuration.keychain.restoreItems()
        } catch {
            complete = false
            archiveLog.error("rollback: \(Self.stepFailure(error, step: "keychain").description, privacy: .public)")
        }
        if complete {
            discardArchive()
            archiveLog.info("rollback: Local Account unchanged")
        } else {
            setState(.archiving)
        }
        return complete
    }

    private func discardArchive() {
        let defaults = configuration.defaults
        defaults.removePersistentDomain(forName: archiveName("standard"))
        for id in archivedProfileIDs {
            defaults.removePersistentDomain(forName: archiveName("suite.\(id)"))
        }
        if let directory = archiveDirectory {
            try? fileManager.removeItem(at: directory)
        }
        defaults.removeObject(forKey: Self.profileIDsKey)
        defaults.removeObject(forKey: Self.directoryKey)
        defaults.removeObject(forKey: Self.clearedRootsKey)
        setState(nil)
    }

    private var archivedProfileIDs: [String] {
        configuration.defaults.stringArray(forKey: Self.profileIDsKey) ?? []
    }

    private var archiveDirectory: URL? {
        configuration.defaults.string(forKey: Self.directoryKey).map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    private func makeArchiveDirectory() -> URL? {
        for candidate in configuration.archiveDirectoryCandidates {
            if (try? fileManager.createDirectory(at: candidate, withIntermediateDirectories: true)) != nil,
               fileManager.isWritableFile(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    private func step(_ name: String, _ body: () throws -> Void) throws {
        do {
            try body()
        } catch {
            throw Self.stepFailure(error, step: name)
        }
    }

    static func stepFailure(_ error: Error, step: String) -> StepFailure {
        switch error {
        case let failure as StepFailure: return failure
        case let failure as LocalAccountKeychainError: return StepFailure(step: "keychain.\(failure.operation)", code: Int(failure.status))
        default: return StepFailure(step: step, code: (error as NSError).code)
        }
    }

    private func isKept(_ key: String) -> Bool {
        configuration.keptKeyPrefixes.contains { key.hasPrefix($0) }
    }

    private func suiteName(_ id: String) -> String { "\(configuration.profileSuitePrefix).\(id)" }
    private func archiveName(_ name: String) -> String { "\(configuration.archiveDomainPrefix).\(name)" }

    private func domain(named name: String) -> [String: Any] {
        configuration.defaults.persistentDomain(forName: name) ?? [:]
    }

    private func setDomain(_ values: [String: Any], named name: String) {
        configuration.defaults.removePersistentDomain(forName: name)
        if !values.isEmpty {
            configuration.defaults.setPersistentDomain(values, forName: name)
        }
    }
}

// MARK: - The app's archive

extension LocalAccountArchive {
    /// The app's own storage: standard defaults, the profile suites (`ProfileSettings`), the data
    /// folders the stores use (`Library/Nuvio`, `Caches/Nuvio`, Application Support, and the
    /// fallbacks `ProfileManager` may pick), and its Keychain items except the Nuvio session.
    static let shared: LocalAccountArchive = {
        let fileManager = FileManager.default
        let library = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library", isDirectory: true)
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? library.appendingPathComponent("Caches", isDirectory: true)
        let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? library.appendingPathComponent("Application Support", isDirectory: true)
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).appendingPathComponent("Documents")
        let temporary = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return LocalAccountArchive(configuration: Configuration(
            defaults: .standard,
            defaultsDomain: Bundle.main.bundleIdentifier ?? "chav1a.flownet",
            profileSuitePrefix: "nuvio.tv.profile.settings",
            archiveDomainPrefix: "flownet.localAccount.archive",
            keptKeyPrefixes: [
                "flownet.", "nuvio.auth.", "nuvio.tv.device.",
                "releaseUpdates", "announcement", "atvloadly"
            ],
            fileRoots: [
                "library-nuvio": library.appendingPathComponent("Nuvio", isDirectory: true),
                "caches-nuvio": caches.appendingPathComponent("Nuvio", isDirectory: true),
                "application-support": applicationSupport,
                "documents-nuvio": documents.appendingPathComponent("Nuvio", isDirectory: true),
                "tmp-nuvio": temporary.appendingPathComponent("Nuvio", isDirectory: true)
            ],
            archiveDirectoryCandidates: [
                library.appendingPathComponent("FlowNetLocalAccount", isDirectory: true),
                caches.appendingPathComponent("FlowNetLocalAccount", isDirectory: true)
            ],
            keychain: SystemLocalAccountKeychain(keptServices: ["com.nuvio.app.tv.auth"])
        ))
    }()

    /// Forgets what the stores read from the Keychain and the profile suites they opened, after the
    /// archive moved them. Nothing read for one account survives into the other.
    static func forgetCachedValues() {
        TraktKeychainStorage.forgetCachedValues()
        PlexCredentialStore.forgetCachedValues()
        ProviderCredentialStore.forgetCachedValues()
        AISubtitleKeyStore.forgetCachedValues()
        MdbListKeychainTokenStorage.forgetCachedValues()
        AniListKeychainTokenStorage.forgetCachedValues()
        BuiltInUsenetStore.forgetCachedValues()
        ProfileSettings.forgetCachedStores()
    }
}

// MARK: - Keychain

/// Moves the app's Keychain items aside and back. The items stay in the Keychain throughout.
protocol LocalAccountKeychain {
    func archiveItems() throws
    func restoreItems() throws
    func discardArchivedItems()
}

struct LocalAccountKeychainError: Error, Equatable {
    let operation: String
    let status: OSStatus

    init(operation: String = "move", status: OSStatus) {
        self.operation = operation
        self.status = status
    }
}

/// Moves every generic password of the app, except `keptServices`, under
/// `flownet.localAccount.archive|<service>`, and back. Each item is addressed by its persistent
/// reference, so its account, data, accessibility and synchronizable attribute stay as they are,
/// whatever type its account attribute has. After moving, the Keychain is read again: a move that
/// left anything behind fails rather than leaving an account half isolated.
struct SystemLocalAccountKeychain: LocalAccountKeychain {
    static let archivePrefix = "flownet.localAccount.archive|"
    let keptServices: Set<String>

    func archiveItems() throws {
        let items = try listItems()
        var moved = 0
        for item in items where !item.service.hasPrefix(Self.archivePrefix) && !keptServices.contains(item.service) {
            try move(item, to: Self.archivePrefix + item.service)
            moved += 1
        }
        let left = try listItems().filter {
            !$0.service.hasPrefix(Self.archivePrefix) && !keptServices.contains($0.service)
        }.count
        archiveLog.info("keychain: \(moved, privacy: .public) items set aside, \(left, privacy: .public) left")
        guard left == 0 else { throw LocalAccountKeychainError(operation: "verifyArchive", status: errSecDuplicateItem) }
    }

    func restoreItems() throws {
        let items = try listItems()
        var moved = 0
        for item in items where item.service.hasPrefix(Self.archivePrefix) {
            try move(item, to: String(item.service.dropFirst(Self.archivePrefix.count)))
            moved += 1
        }
        let left = try listItems().filter { $0.service.hasPrefix(Self.archivePrefix) }.count
        archiveLog.info("keychain: \(moved, privacy: .public) items put back, \(left, privacy: .public) left")
        guard left == 0 else { throw LocalAccountKeychainError(operation: "verifyRestore", status: errSecDuplicateItem) }
    }

    func discardArchivedItems() {
        guard let items = try? listItems() else { return }
        for item in items where item.service.hasPrefix(Self.archivePrefix) {
            SecItemDelete([kSecValuePersistentRef as String: item.reference] as CFDictionary)
        }
    }

    private struct Item {
        let service: String
        let account: Any?
        let reference: Data
    }

    /// Every generic password of the app, synchronizable or not. An empty Keychain is no error.
    private func listItems() throws -> [Item] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecReturnAttributes as String: kCFBooleanTrue as Any,
            kSecReturnPersistentRef as String: kCFBooleanTrue as Any,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess else {
            archiveLog.error("keychain: listing failed (\(status, privacy: .public))")
            throw LocalAccountKeychainError(operation: "list", status: status)
        }
        return (result as? [[String: Any]] ?? []).compactMap { attributes in
            guard let service = attributes[kSecAttrService as String] as? String,
                  let reference = attributes[kSecValuePersistentRef as String] as? Data else { return nil }
            return Item(service: service, account: attributes[kSecAttrAccount as String], reference: reference)
        }
    }

    private func move(_ item: Item, to service: String) throws {
        let source: [String: Any] = [kSecValuePersistentRef as String: item.reference]
        let change: [String: Any] = [kSecAttrService as String: service]
        var status = SecItemUpdate(source as CFDictionary, change as CFDictionary)
        if status == errSecDuplicateItem {
            // Left by an interrupted switch: the item being moved is the authoritative copy.
            var leftover: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
            ]
            if let account = item.account { leftover[kSecAttrAccount as String] = account }
            SecItemDelete(leftover as CFDictionary)
            status = SecItemUpdate(source as CFDictionary, change as CFDictionary)
        }
        // Not found: the item went away meanwhile; there is nothing left to move.
        guard status == errSecSuccess || status == errSecItemNotFound else {
            archiveLog.error("keychain: moving an item failed (\(status, privacy: .public))")
            throw LocalAccountKeychainError(operation: "move", status: status)
        }
    }
}
