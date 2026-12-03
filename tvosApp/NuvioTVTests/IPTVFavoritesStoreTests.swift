import XCTest
@testable import NuvioTV

final class IPTVFavoritesStoreTests: XCTestCase {
    func testFavoritesAreScopedAndDoNotExposeChannelIdentifiers() throws {
        let suiteOne = "iptv-favorites-\(UUID().uuidString)"
        let suiteTwo = "iptv-favorites-\(UUID().uuidString)"
        defer {
            for id in [suiteOne, suiteTwo] {
                UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)")
            }
        }
        let source = UUID()
        let other = UUID()
        let key = IPTVFavoritesStore.key(sourceID: source, channelID: "https://example.test/live?token=secret")
        let otherKey = IPTVFavoritesStore.key(sourceID: other, channelID: "channel")
        XCTAssertFalse(key.contains("secret"))
        IPTVFavoritesStore(profileID: suiteOne).save([key, otherKey])
        XCTAssertTrue(IPTVFavoritesStore(profileID: suiteTwo).load().isEmpty)
        XCTAssertEqual(IPTVFavoritesStore.removingSource(source, from: IPTVFavoritesStore(profileID: suiteOne).load()), [otherKey])
    }

    func testFavoriteOrderPersistsAndReconcilesLegacyPlaylistOrder() throws {
        let suite = "iptv-favorite-order-\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(suite)") }
        let store = IPTVFavoritesStore(profileID: suite)
        let favorites: Set<String> = ["legacy-a", "legacy-b", "moved", "stale"]
        store.saveOrder(["stale", "moved"])

        let reconciled = store.reconciledOrder(store.loadOrder(), playlistOrder: ["legacy-b", "legacy-a"], favorites: favorites)
        XCTAssertEqual(reconciled, ["stale", "moved", "legacy-b", "legacy-a"])
        store.saveOrder(reconciled)
        XCTAssertEqual(store.loadOrder(), reconciled)
        XCTAssertEqual(store.reconciledOrder(reconciled, playlistOrder: [], favorites: ["moved", "legacy-a"]), ["moved", "legacy-a"])
    }

    func testLegacyOrderBuildsInPlaylistOrderAsSourcesLoadAndSurvivesReload() throws {
        let suite = "iptv-favorite-sources-\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(suite)") }
        let store = IPTVFavoritesStore(profileID: suite)
        let favorites: Set<String> = ["source-a-2", "source-a-1", "source-b-2", "source-b-1"]

        var order = store.reconciledOrder([], playlistOrder: ["source-a-2", "source-a-1"], favorites: favorites)
        store.saveOrder(order)
        XCTAssertEqual(order, ["source-a-2", "source-a-1"])

        order = store.reconciledOrder(store.loadOrder(), playlistOrder: ["source-b-2", "source-b-1"], favorites: favorites)
        store.saveOrder(order)
        XCTAssertEqual(store.loadOrder(), ["source-a-2", "source-a-1", "source-b-2", "source-b-1"])
        XCTAssertEqual(store.reconciledOrder(store.loadOrder(), playlistOrder: [], favorites: favorites), store.loadOrder())
    }

    func testDuplicatePersistedOrderKeysAreDeduplicated() throws {
        let suite = "iptv-favorite-duplicates-\(UUID().uuidString)"
        let defaults = ProfileSettings.store(for: suite)
        defer { defaults.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(suite)") }
        defaults.set(["same", "same", "other"], forKey: "nuvio.tv.iptv.favorites.order.v1")
        XCTAssertEqual(IPTVFavoritesStore(profileID: suite).loadOrder(), ["same", "other"])
    }
}
