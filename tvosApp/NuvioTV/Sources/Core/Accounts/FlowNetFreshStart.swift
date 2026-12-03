import Foundation
import Security

/// Fork (FlowNet TV): the independent FlowNet (local profiles, no Nuvio Account) starts from a clean
/// slate. On its first launch on an Apple TV that ran an earlier build, the data earlier builds kept
/// is removed, once, before anything reads a profile: nothing from a Nuvio Account or a Local
/// Account is imported or adopted.
///
/// **What is removed** (and nothing else):
/// - Keychain: device-only generic passwords of the services FlowNet and NuvioTVOS used
///   (`obsoleteKeychainServices`), and of the Local Account archive and reinstall quarantine
///   (`obsoleteKeychainServicePrefixes`). Synchronizable items (iCloud Keychain, such as Newznab's
///   `flownet.newznab.icloud`) are never listed or deleted, nor are other services' items.
/// - Preferences: the bundle's own domain, the profile settings suites and the Local Account
///   archive domains (`obsoletePreferenceDomainPrefixes`). Other domains stay.
/// - Files: the contents of the app's Documents, Application Support, Caches and tmp folders
///   (except `com.apple.` items), and the `Library` folders earlier builds created (`Nuvio`,
///   `FlowNetLocalAccount`, `FlowNetNuvioAccount`).
/// - The App Group (`group.chav1a.flownet`, FlowNet's and its Top Shelf extension's): its defaults
///   and its files, except its `Library` folder.
/// iCloud key-value data is never touched.
///
/// **Completion:** each item is deleted, already absent, or failed. The completion marker is
/// written, and read back, only when nothing failed and every domain is verified empty. Otherwise
/// the result is `.failed`: the app shows that it couldn't finish and opens nothing else, so no
/// independent data is created and no obsolete data adopted. The next launch tries again from the
/// start, which can only remove obsolete data because nothing else was created meanwhile. Once
/// complete, it never runs again on this install.
enum FlowNetFreshStart {
    /// Set once the clean slate is in place; an install that has it is never wiped again.
    static let markerKey = "flownet.freshStart.independentProfiles.v1"

    static let obsoleteKeychainServices: Set<String> = [
        "com.nuvio.app.tv.auth",
        "tv.nuvio.provider-credentials.v1",
        "com.nuvio.tv.ai-subtitles",
        "com.nuvio.tv.anilist.auth",
        "com.nuvio.tv.fork.builtinUsenet",
        "com.nuvio.tv.iptv.google-drive",
        "com.nuvio.tv.iptv.sources",
        "com.nuvio.tv.jellyfin",
        "com.nuvio.tv.kitsu.auth",
        "com.nuvio.tv.mal.auth",
        "com.nuvio.tv.mdblist.auth",
        "com.nuvio.tv.plex",
        "com.nuvio.tv.plugins.settings",
        "com.nuvio.tv.plugins.web",
        "com.nuvio.tv.profile-pin",
        "com.nuvio.tv.simkl.auth",
        "com.nuvio.tv.smb",
        "com.nuvio.tv.surprise-me-ai",
        "com.nuvio.tv.trakt.auth",
        "com.nuvio.tv.usenet",
        "com.nuvio.tv.wetrakr.auth",
    ]
    static let obsoleteKeychainServicePrefixes = [
        "flownet.localAccount.archive|", "flownet.nuvioAccount.archive|", "flownet.orphaned|",
    ]
    static let obsoletePreferenceDomainPrefixes = [
        "nuvio.tv.profile.settings.", "flownet.localAccount.archive.", "flownet.nuvioAccount.archive.",
    ]

    enum Outcome: Equatable {
        case alreadyComplete
        case completed
        /// What couldn't be removed or verified; the marker isn't written.
        case failed([String])
    }

    /// The Keychain operations the clean slate needs, so tests can inject failures.
    struct Keychain {
        /// Every device-only generic password's service and account, or the status of a failed listing.
        var list: () -> Result<[(service: String, account: String)], KeychainError>
        /// Deletes one device-only generic password.
        var delete: (_ service: String, _ account: String) -> OSStatus

        struct KeychainError: Error { let status: OSStatus }

        static let system = Keychain(
            list: {
                let query: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
                    kSecReturnAttributes as String: kCFBooleanTrue as Any,
                    kSecMatchLimit as String: kSecMatchLimitAll,
                ]
                var result: CFTypeRef?
                let status = SecItemCopyMatching(query as CFDictionary, &result)
                if status == errSecItemNotFound { return .success([]) }
                guard status == errSecSuccess, let items = result as? [[String: Any]] else {
                    return .failure(KeychainError(status: status == errSecSuccess ? errSecDecode : status))
                }
                return .success(items.compactMap { item in
                    guard let service = item[kSecAttrService as String] as? String else { return nil }
                    return (service: service, account: item[kSecAttrAccount as String] as? String ?? "")
                })
            },
            delete: { service, account in
                let query: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
                    kSecAttrService as String: service,
                    kSecAttrAccount as String: account,
                ]
                return SecItemDelete(query as CFDictionary)
            }
        )
    }

    struct Environment {
        var standardDefaults: UserDefaults
        /// The bundle's own preferences domain.
        var bundleDomain: String
        /// `Library/Preferences`, where the profile suites and archive domains are found.
        var preferencesDirectory: URL
        /// Folders whose contents are FlowNet's (Documents, Application Support, Caches, tmp).
        var contentDirectories: [URL]
        /// Folders earlier builds created, removed whole when present.
        var obsoleteItems: [URL]
        /// The App Group: its defaults domain name, defaults and folder, when available.
        var groupID: String?
        var groupDefaults: UserDefaults?
        var groupDirectory: URL?
        var keychain: Keychain
        var fileManager: FileManager = .default
    }

    /// Set at launch when the clean slate couldn't finish: the app then opens nothing else.
    nonisolated(unsafe) static var launchFailure: [String]?

    static func isObsoleteKeychainService(_ service: String) -> Bool {
        obsoleteKeychainServices.contains(service) || obsoleteKeychainServicePrefixes.contains { service.hasPrefix($0) }
    }

    static func isObsoletePreferenceDomain(_ domain: String, bundleDomain: String) -> Bool {
        domain == bundleDomain || obsoletePreferenceDomainPrefixes.contains { domain.hasPrefix($0) }
    }

    /// Runs the clean slate when this install doesn't have it yet.
    static func runIfNeeded(_ environment: Environment) -> Outcome {
        let defaults = environment.standardDefaults
        guard !defaults.bool(forKey: markerKey) else { return .alreadyComplete }
        let fileManager = environment.fileManager
        var failures: [String] = []

        // Keychain: obsolete services only, device-only items only.
        switch environment.keychain.list() {
        case .failure(let error):
            failures.append("keychain.list \(error.status)")
        case .success(let items):
            for item in items where isObsoleteKeychainService(item.service) {
                let status = environment.keychain.delete(item.service, item.account)
                if status != errSecSuccess && status != errSecItemNotFound {
                    failures.append("keychain.delete \(item.service) \(status)")
                }
            }
        }

        // Preferences: the obsolete suites and archive domains, then the bundle's own domain.
        let plists = (try? fileManager.contentsOfDirectory(at: environment.preferencesDirectory,
                                                            includingPropertiesForKeys: nil)) ?? []
        var domains = plists.filter { $0.pathExtension == "plist" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .filter { $0 != environment.bundleDomain && isObsoletePreferenceDomain($0, bundleDomain: environment.bundleDomain) }
        domains.append(environment.bundleDomain)
        for domain in domains {
            defaults.removePersistentDomain(forName: domain)
            if !(defaults.persistentDomain(forName: domain) ?? [:]).isEmpty {
                failures.append("preferences \(domain)")
            }
        }

        // Files: the contents of the app's folders, and the folders earlier builds created.
        for directory in environment.contentDirectories {
            let items = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            for item in items where !item.lastPathComponent.hasPrefix("com.apple.") {
                if let failure = remove(item, fileManager) { failures.append(failure) }
            }
        }
        for item in environment.obsoleteItems {
            if let failure = remove(item, fileManager) { failures.append(failure) }
        }

        // App Group: its defaults, and its files except the Library folder (its preferences).
        if let groupDefaults = environment.groupDefaults {
            for key in groupDefaults.dictionaryRepresentation().keys {
                groupDefaults.removeObject(forKey: key)
            }
            if let groupID = environment.groupID,
               !(groupDefaults.persistentDomain(forName: groupID) ?? [:]).isEmpty {
                failures.append("preferences \(groupID)")
            }
        }
        if let groupDirectory = environment.groupDirectory {
            let items = (try? fileManager.contentsOfDirectory(at: groupDirectory, includingPropertiesForKeys: nil)) ?? []
            for item in items where item.lastPathComponent != "Library" {
                if let failure = remove(item, fileManager) { failures.append(failure) }
            }
        }

        guard failures.isEmpty else { return .failed(failures) }
        defaults.set(true, forKey: markerKey)
        guard defaults.bool(forKey: markerKey) else { return .failed(["marker"]) }
        return .completed
    }

    /// Removes one item: nil when it is gone (deleted, or already absent), else what failed.
    private static func remove(_ item: URL, _ fileManager: FileManager) -> String? {
        do {
            try fileManager.removeItem(at: item)
            return nil
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return nil
        } catch let error as NSError where error.domain == NSPOSIXErrorDomain && error.code == Int(ENOENT) {
            return nil
        } catch {
            return fileManager.fileExists(atPath: item.path) ? "file \(item.lastPathComponent) \((error as NSError).code)" : nil
        }
    }

    /// The real app's environment; nil without a bundle identifier.
    static func appEnvironment() -> Environment? {
        guard let bundleDomain = Bundle.main.bundleIdentifier else { return nil }
        let fileManager = FileManager.default
        let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        let library = home.appendingPathComponent("Library", isDirectory: true)
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? library.appendingPathComponent("Caches", isDirectory: true)
        let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? library.appendingPathComponent("Application Support", isDirectory: true)
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? home.appendingPathComponent("Documents", isDirectory: true)
        let groupID = topShelfAppGroupID
        return Environment(
            standardDefaults: .standard,
            bundleDomain: bundleDomain,
            preferencesDirectory: library.appendingPathComponent("Preferences", isDirectory: true),
            contentDirectories: [documents, applicationSupport, caches,
                                 URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)],
            obsoleteItems: ["Nuvio", "FlowNetLocalAccount", "FlowNetNuvioAccount"]
                .map { library.appendingPathComponent($0, isDirectory: true) },
            groupID: groupID,
            groupDefaults: UserDefaults(suiteName: groupID),
            groupDirectory: fileManager.containerURL(forSecurityApplicationGroupIdentifier: groupID),
            keychain: .system
        )
    }
}
