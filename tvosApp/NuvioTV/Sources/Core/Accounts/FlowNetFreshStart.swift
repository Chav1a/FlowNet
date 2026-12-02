import Foundation
import Security

/// Fork (FlowNet TV): the independent FlowNet (local profiles, no Nuvio Account) starts from a clean
/// slate. On its first launch on an Apple TV that ran an earlier build, everything this app kept on
/// the device is removed once, before anything reads a profile: nothing from a Nuvio Account or an
/// old Local Account is imported.
///
/// Only the app's own data goes: its preferences, its files and the App Group's, and its Keychain
/// items that stay on this device. Items in iCloud Keychain and iCloud key-value data are left
/// alone: they belong to the iCloud account and its other devices, and nothing reads the old ones.
enum FlowNetFreshStart {
    /// Set once the clean slate is in place; an install that has it is never wiped again.
    static let markerKey = "flownet.freshStart.independentProfiles.v1"

    struct Environment {
        var standardDefaults: UserDefaults
        /// The bundle's own preferences domain.
        var bundleDomain: String
        /// `Library/Preferences`: every other domain there is one of this app's settings suites.
        var preferencesDirectory: URL
        /// Folders whose contents are this app's files (Documents, Library's other folders, tmp).
        var dataDirectories: [URL]
        /// The App Group's shared defaults and folder (Top Shelf feeds), when available.
        var groupDefaults: UserDefaults?
        var groupDirectory: URL?
        /// Deletes Keychain items matching a query; returns the `SecItemDelete` status.
        var deleteKeychainItems: ([String: Any]) -> OSStatus
        var fileManager: FileManager = .default
    }

    /// Runs the clean slate when this install doesn't have it yet. Returns whether it ran.
    @discardableResult
    static func runIfNeeded(_ environment: Environment) -> Bool {
        guard !environment.standardDefaults.bool(forKey: markerKey) else { return false }
        let fileManager = environment.fileManager

        // Keychain: this app's items, device-only ones only. A query without
        // kSecAttrSynchronizable matches no iCloud Keychain item.
        for itemClass in [kSecClassGenericPassword, kSecClassInternetPassword] {
            _ = environment.deleteKeychainItems([kSecClass as String: itemClass])
        }

        // Preferences: the settings suites, then the bundle's own domain.
        let suites = (try? fileManager.contentsOfDirectory(
            at: environment.preferencesDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for plist in suites where plist.pathExtension == "plist" {
            let domain = plist.deletingPathExtension().lastPathComponent
            guard domain != environment.bundleDomain, !domain.hasPrefix("com.apple.") else { continue }
            environment.standardDefaults.removePersistentDomain(forName: domain)
        }
        environment.standardDefaults.removePersistentDomain(forName: environment.bundleDomain)

        // Files: the contents of the app's folders, never the folders themselves.
        for directory in environment.dataDirectories {
            let items = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            for item in items {
                try? fileManager.removeItem(at: item)
            }
        }

        // App Group: the Top Shelf's feeds and preferences.
        if let groupDefaults = environment.groupDefaults {
            for key in groupDefaults.dictionaryRepresentation().keys {
                groupDefaults.removeObject(forKey: key)
            }
        }
        if let groupDirectory = environment.groupDirectory {
            let items = (try? fileManager.contentsOfDirectory(at: groupDirectory, includingPropertiesForKeys: nil)) ?? []
            for item in items where item.lastPathComponent != "Library" {
                try? fileManager.removeItem(at: item)
            }
        }

        environment.standardDefaults.set(true, forKey: markerKey)
        return true
    }

    /// The real app's environment.
    static func appEnvironment() -> Environment? {
        guard let bundleDomain = Bundle.main.bundleIdentifier else { return nil }
        let fileManager = FileManager.default
        let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        let library = home.appendingPathComponent("Library", isDirectory: true)
        let preferences = library.appendingPathComponent("Preferences", isDirectory: true)
        // Library's folders other than Preferences (handled through the defaults API above).
        let libraryFolders = ((try? fileManager.contentsOfDirectory(at: library, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent != "Preferences" }
        let groupID = topShelfAppGroupID
        return Environment(
            standardDefaults: .standard,
            bundleDomain: bundleDomain,
            preferencesDirectory: preferences,
            dataDirectories: [home.appendingPathComponent("Documents", isDirectory: true),
                              URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)] + libraryFolders,
            groupDefaults: UserDefaults(suiteName: groupID),
            groupDirectory: fileManager.containerURL(forSecurityApplicationGroupIdentifier: groupID),
            deleteKeychainItems: { SecItemDelete($0 as CFDictionary) }
        )
    }
}
