import Foundation
import Security

/// Fork (FlowNet): keeps a Local Account on this Apple TV while a Nuvio Account is in use, and
/// brings it back when Local Account is chosen again.
///
/// Only one account's data is ever live. Choosing Nuvio Account sets the Local Account aside, and
/// the existing sign-out reset then clears the live storage, so the Nuvio Account starts from the
/// same clean slate as after any sign-out:
///
/// - **Settings:** the app's standard defaults (except device keys, `keptKeyPrefixes`) and each
///   profile's settings suite are copied into separate archive domains.
/// - **Files:** the app's data folders (`fileRoots`) move into the archive folder.
/// - **Keychain:** the app's items move under an archive service name; they stay in the Keychain.
///
/// Nothing reads the archive: not Nuvio sync, iCloud settings sync, the sign-out reset or any
/// profile. Profile ids can't collide and no credential is visible to the other account. Every step
/// is recorded (`stateKey`), so a switch interrupted by a crash or a forced quit is finished or
/// rolled back on the next launch (`recoverIfNeeded`), never left half-done.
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
        /// Where the folders go: the first that exists or can be created.
        var archiveDirectoryCandidates: [URL]
        var keychain: LocalAccountKeychain
    }

    static let stateKey = "flownet.localAccount.archiveState"
    static let profileIDsKey = "flownet.localAccount.archivedProfileIDs"
    static let directoryKey = "flownet.localAccount.archiveDirectory"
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
    /// reset. On any failure everything is put back and the error is rethrown: nothing is lost.
    func archive(profileIDs: [String]) throws {
        guard state == nil else { throw ArchiveError.alreadyArchived }
        guard let directory = makeArchiveDirectory() else { throw ArchiveError.noArchiveFolder }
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
                try moveIfPresent(root, to: directory.appendingPathComponent(name, isDirectory: true))
                try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
            }
            try configuration.keychain.archiveItems()
            setState(.archived)
        } catch {
            rollBack()
            throw error
        }
    }

    // MARK: - Bringing the Local Account back

    /// Brings the Local Account back over the live storage, which the caller has cleared with the
    /// sign-out reset. Safe to run again after an interruption.
    func restore() throws {
        guard hasArchive else { throw ArchiveError.nothingToRestore }
        setState(.restoring)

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
                let source = directory.appendingPathComponent(name, isDirectory: true)
                guard fileManager.fileExists(atPath: source.path) else { continue }
                if fileManager.fileExists(atPath: root.path) {
                    try fileManager.removeItem(at: root)
                }
                try fileManager.createDirectory(at: root.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fileManager.moveItem(at: source, to: root)
            }
        }
        try configuration.keychain.restoreItems()
        discardArchive()
    }

    // MARK: - Recovery

    /// Finishes or undoes a switch a crash or a forced quit interrupted. Run at launch, before the
    /// app reads any profile.
    func recoverIfNeeded() {
        switch state {
        case .archiving?:
            // The live data is still the Local Account's: put back what had already moved.
            rollBack()
        case .archived?:
            // Still signed in to nothing and Local Account still chosen: the switch stopped before
            // the live storage was cleared, so the live data is complete. Put the rest back.
            if configuration.defaults.bool(forKey: Self.skippedLoginKey) {
                rollBack()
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

    // MARK: - Helpers

    /// Undoes `archive`: the folders and Keychain items go back, the copies are deleted. The live
    /// settings were only copied, never removed, so they are already in place.
    private func rollBack() {
        if let directory = archiveDirectory {
            for (name, root) in configuration.fileRoots {
                let source = directory.appendingPathComponent(name, isDirectory: true)
                guard fileManager.fileExists(atPath: source.path) else { continue }
                try? fileManager.removeItem(at: root)
                try? fileManager.createDirectory(at: root.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? fileManager.moveItem(at: source, to: root)
            }
        }
        try? configuration.keychain.restoreItems()
        discardArchive()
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
            if (try? fileManager.createDirectory(at: candidate, withIntermediateDirectories: true)) != nil {
                return candidate
            }
        }
        return nil
    }

    private func moveIfPresent(_ source: URL, to destination: URL) throws {
        guard fileManager.fileExists(atPath: source.path) else { return }
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.moveItem(at: source, to: destination)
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
    let status: OSStatus
}

/// Moves every generic password of the app, except `keptServices`, under
/// `flownet.localAccount.archive|<service>`, and back. The account, data and accessibility of each
/// item are unchanged.
struct SystemLocalAccountKeychain: LocalAccountKeychain {
    static let archivePrefix = "flownet.localAccount.archive|"
    let keptServices: Set<String>

    func archiveItems() throws {
        for item in items() {
            guard !item.service.hasPrefix(Self.archivePrefix), !keptServices.contains(item.service) else { continue }
            try move(item, to: Self.archivePrefix + item.service)
        }
    }

    func restoreItems() throws {
        for item in items() where item.service.hasPrefix(Self.archivePrefix) {
            try move(item, to: String(item.service.dropFirst(Self.archivePrefix.count)))
        }
    }

    func discardArchivedItems() {
        for item in items() where item.service.hasPrefix(Self.archivePrefix) {
            SecItemDelete([
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: item.service,
                kSecAttrAccount as String: item.account
            ] as CFDictionary)
        }
    }

    private struct Item {
        let service: String
        let account: String
    }

    private func items() -> [Item] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecReturnAttributes as String: kCFBooleanTrue as Any,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let attributes = result as? [[String: Any]] else { return [] }
        return attributes.compactMap { item in
            guard let service = item[kSecAttrService as String] as? String,
                  let account = item[kSecAttrAccount as String] as? String else { return nil }
            return Item(service: service, account: account)
        }
    }

    private func move(_ item: Item, to service: String) throws {
        let source: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: item.service,
            kSecAttrAccount as String: item.account
        ]
        let destination: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: item.account
        ]
        var status = SecItemUpdate(source as CFDictionary, [kSecAttrService as String: service] as CFDictionary)
        if status == errSecDuplicateItem {
            // Left by an interrupted switch: the item being moved is the authoritative copy.
            SecItemDelete(destination as CFDictionary)
            status = SecItemUpdate(source as CFDictionary, [kSecAttrService as String: service] as CFDictionary)
        }
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw LocalAccountKeychainError(status: status)
        }
    }
}
