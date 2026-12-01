import Foundation
@testable import NuvioTV

/// Provider API keys (TMDB, MDBList, …) for tests, stored the way the app stores them.
///
/// The app keeps these keys in the Keychain through `ProviderCredentialStore`. A key written
/// straight into a settings store is only a legacy mirror. The store ignores it once a profile's
/// credential was explicitly cleared, for example by the MDBList isolation migration that
/// `ProfileSettings.setActiveProfile` runs for every new non-primary profile. That is deliberate:
/// a cleared or new profile must not pick up a stale copy.
///
/// So tests write keys through `ProviderCredentialStore.set`, which clears that marker. They use an
/// in-memory stand-in for the Keychain, which the CI simulator doesn't provide. The code under
/// test still reads through the real `ProviderCredentialStore.string`, and the store's own cache
/// answers it as it would after a user saved the key.
enum TestProviderCredentials {
    /// Sets (or, with nil, clears) `key` for `scope`'s credentials in `store`.
    @discardableResult
    static func set(_ value: String?, forKey key: String, in store: UserDefaults, scope: String) -> Bool {
        ProviderCredentialStore.set(
            value,
            forKey: key,
            in: store,
            profileScope: scope,
            keychain: InMemoryProviderCredentialKeychain()
        )
    }

    /// A profile settings store with its own credential scope. A suite that `ProfileSettings`
    /// doesn't know falls back to the shared "default" scope, whose markers and cached values
    /// other tests also touch.
    static func isolatedStore(_ prefix: String) -> (store: UserDefaults, scope: String) {
        let scope = "\(prefix)-\(UUID().uuidString)"
        return (ProfileSettings.store(for: scope), scope)
    }

    /// Clears the scope's provider credentials and removes its settings suite.
    static func remove(scope: String, store: UserDefaults) {
        for key in ProviderCredentialStore.keys {
            set(nil, forKey: key, in: store, scope: scope)
        }
        UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(scope)")
    }
}
