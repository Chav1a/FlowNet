import Foundation

// Fork (FlowNet TV): the Real-Debrid, TorBox and Premiumize integrations are removed: no device
// sign-in, no API clients, no resolving, no cache checks, no Cloud Library. What stays is reading
// the values a profile or the Nuvio account already holds, so the account sync carries them
// through unchanged for the user's other Nuvio apps; FlowNet TV never sends them anywhere
// else. See FORK.md.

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
}
