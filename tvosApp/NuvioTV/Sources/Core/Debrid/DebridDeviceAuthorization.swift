import Foundation

// Fork (FlowNet TV): the Real-Debrid, TorBox and Premiumize integrations are removed: no device
// sign-in, no API clients, no resolving, no cache checks, no Cloud Library. What stays is reading
// the values a profile or the Nuvio account already holds, so the account sync carries them
// through unchanged for the user's other Nuvio apps; FlowNet TV never sends them anywhere
// else. See FORK.md.

/// Providers with the Android TV-style QR/device-code sign-in flow.
enum DebridAccountProvider: String, CaseIterable, Identifiable {
    case realDebrid
    case torbox
    case premiumize

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .realDebrid: return "Real-Debrid"
        case .torbox: return "TorBox"
        case .premiumize: return "Premiumize"
        }
    }

    var debridKind: DebridProviderKind {
        switch self {
        case .realDebrid: return .realDebrid
        case .torbox: return .torbox
        case .premiumize: return .premiumize
        }
    }
}

enum DebridCredentials {
    static func token(
        for kind: DebridProviderKind,
        store: UserDefaults,
        profileScope: String? = nil,
        keychain: ProviderCredentialKeychain = SystemProviderCredentialKeychain.shared
    ) -> String {
        let providerKey: String?
        switch kind {
        case .torbox: providerKey = SettingsKey.torboxAccessToken
        case .premiumize: providerKey = SettingsKey.premiumizeAccessToken
        case .realDebrid: providerKey = SettingsKey.realDebridAccessToken
        case .none, .allDebrid, .debridLink: providerKey = nil
        }

        let providerValue = providerKey.flatMap {
            ProviderCredentialStore.string(forKey: $0, in: store, profileScope: profileScope, keychain: keychain)
        }
        let providerToken = providerValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !providerToken.isEmpty { return providerToken }

        // Retain existing manual credentials after upgrading to the debrid UI.
        guard DebridProviderKind(settingsValue: store.string(forKey: SettingsKey.debridProvider)) == kind else {
            return ""
        }
        return (ProviderCredentialStore.string(
            forKey: SettingsKey.debridApiKey,
            in: store,
            profileScope: profileScope,
            keychain: keychain
        ) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func token(
        for provider: DebridAccountProvider,
        store: UserDefaults,
        profileScope: String? = nil,
        keychain: ProviderCredentialKeychain = SystemProviderCredentialKeychain.shared
    ) -> String {
        token(for: provider.debridKind, store: store, profileScope: profileScope, keychain: keychain)
    }

    @discardableResult
    static func save(_ token: String, for provider: DebridAccountProvider, store: UserDefaults) -> Bool {
        let value = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let key: String
        switch provider {
        case .torbox: key = SettingsKey.torboxAccessToken
        case .premiumize: key = SettingsKey.premiumizeAccessToken
        case .realDebrid: key = SettingsKey.realDebridAccessToken
        }
        guard ProviderCredentialStore.set(value, forKey: key, in: store) else { return false }

        // Keep the legacy selected-provider value in step with a new device
        // connection so stream resolution works immediately.
        store.set(provider.debridKind.rawValue, forKey: SettingsKey.debridProvider)
        _ = ProviderCredentialStore.set(value, forKey: SettingsKey.debridApiKey, in: store)
        return true
    }

    static func remove(provider: DebridAccountProvider, store: UserDefaults) {
        let key: String
        switch provider {
        case .torbox: key = SettingsKey.torboxAccessToken
        case .premiumize: key = SettingsKey.premiumizeAccessToken
        case .realDebrid: key = SettingsKey.realDebridAccessToken
        }
        guard ProviderCredentialStore.set(nil, forKey: key, in: store) else { return }

        let selected = DebridProviderKind(settingsValue: store.string(forKey: SettingsKey.debridProvider))
        guard selected == provider.debridKind else { return }
        _ = ProviderCredentialStore.set(nil, forKey: SettingsKey.debridApiKey, in: store)
        store.set(DebridProviderKind.none.rawValue, forKey: SettingsKey.debridProvider)
    }
}
