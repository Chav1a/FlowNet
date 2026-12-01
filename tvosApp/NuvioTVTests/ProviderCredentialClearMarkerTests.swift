import XCTest
@testable import NuvioTV

/// A cleared provider credential stays cleared: a value later written straight into the profile's
/// UserDefaults (a legacy mirror) doesn't bring it back, while a key saved through the credential
/// store does. New non-primary profiles start with their MDBList key cleared this way
/// (`ProfileSettings.setActiveProfile`), and test fixtures therefore store keys through
/// `TestProviderCredentials`.
final class ProviderCredentialClearMarkerTests: XCTestCase {
    func testARawUserDefaultsKeyIsIgnoredOnceTheProfilesCredentialWasCleared() {
        let (store, scope) = TestProviderCredentials.isolatedStore("clear-marker")
        defer { TestProviderCredentials.remove(scope: scope, store: store) }
        let keychain = InMemoryProviderCredentialKeychain()
        let key = SettingsKey.mdbListApiKey

        XCTAssertTrue(ProviderCredentialStore.set(nil, forKey: key, in: store, profileScope: scope, keychain: keychain))
        store.set("stale-mirror", forKey: key)
        XCTAssertNil(
            ProviderCredentialStore.string(forKey: key, in: store, profileScope: scope, keychain: keychain),
            "A legacy mirror must not resurrect a cleared credential"
        )

        XCTAssertTrue(ProviderCredentialStore.set("saved-key", forKey: key, in: store, profileScope: scope, keychain: keychain))
        XCTAssertEqual(
            ProviderCredentialStore.string(forKey: key, in: store, profileScope: scope, keychain: keychain),
            "saved-key"
        )
        XCTAssertNil(store.object(forKey: key), "The saved key is never mirrored into UserDefaults")
    }

    func testIsolatedStoresHaveTheirOwnCredentialScope() {
        let (first, firstScope) = TestProviderCredentials.isolatedStore("scope-a")
        let (second, secondScope) = TestProviderCredentials.isolatedStore("scope-b")
        defer {
            TestProviderCredentials.remove(scope: firstScope, store: first)
            TestProviderCredentials.remove(scope: secondScope, store: second)
        }
        XCTAssertEqual(ProfileSettings.credentialScope(for: first), firstScope)
        XCTAssertEqual(ProfileSettings.credentialScope(for: second), secondScope)

        TestProviderCredentials.set("key-a", forKey: SettingsKey.tmdbApiKey, in: first, scope: firstScope)
        XCTAssertEqual(ProviderCredentialStore.string(forKey: SettingsKey.tmdbApiKey, in: first), "key-a")
        XCTAssertNil(ProviderCredentialStore.string(forKey: SettingsKey.tmdbApiKey, in: second),
                     "One profile's key never answers for another")
    }
}
