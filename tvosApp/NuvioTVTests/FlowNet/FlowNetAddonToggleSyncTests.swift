import Foundation
import XCTest
@testable import NuvioTV

// Fork (FlowNet TV): turning a catalog add-on off hides its rows; turning it back on brings back
// the rows that were on, through an account sync in between. Account sync sends each row's own
// choice: it sent a turned-off add-on's rows as disabled, and the next pull saved each of them as
// disabled, so none came back when the add-on was turned on again.
final class FlowNetAddonToggleSyncTests: XCTestCase {
    private let addonID = "example.addon"
    private var profile: (id: String, suite: UserDefaults)!

    override func setUp() {
        super.setUp()
        let id = "addon-toggle-sync-\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: "nuvio.tv.profile.settings.\(id)")!
        ProfileSettings.setActiveProfile(id, isPrimary: false)
        CollectionsStore.setActiveProfile(id)
        HomeCatalogPayloadStore.removeAll(in: suite, profileID: id)
        TVHomeCatalogOrder.invalidateSnapshotCache()
        profile = (id, suite)
    }

    override func tearDown() {
        TVHomeCatalogOrder.setDisabledAddonSources(ids: [], names: [])
        TVHomeCatalogOrder.clearOrder()
        TVHomeCatalogOrder.waitForSnapshotPersistenceForTesting()
        HomeCatalogPayloadStore.removeAll(in: profile.suite, profileID: profile.id)
        TVHomeCatalogOrder.invalidateSnapshotCache()
        CollectionsStore.setActiveProfile(nil)
        ProfileSettings.clearActiveProfile()
        profile.suite.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(profile.id)")
        super.tearDown()
    }

    private func row(_ catalogID: String) -> TVHomeCatalogOrder.SnapshotRow {
        TVHomeCatalogOrder.SnapshotRow(
            id: "addon_\(addonID)_movie_\(catalogID)",
            title: catalogID,
            addonName: "Example Addon",
            addonId: addonID,
            contentType: "movie",
            catalogId: catalogID,
            manifestURL: "https://example.invalid/manifest.json",
            manifestShowInHome: true,
            settingsKey: TVHomeCatalogOrder.catalogSettingsKey(addonId: addonID, contentType: "movie", catalogId: catalogID)
        )
    }

    private func item(_ items: [[String: Any]], _ catalogID: String) throws -> [String: Any] {
        try XCTUnwrap(items.first { ($0["catalog_id"] as? String) == catalogID })
    }

    /// Disable the add-on, sync (push, then pull what was pushed), enable it again.
    func testTurningAnAddOnBackOnRestoresItsRowsAndKeepsRowChoices() throws {
        let popular = row("popular")
        let trending = row("trending")
        let popularKey = try XCTUnwrap(popular.settingsKey)
        let trendingKey = try XCTUnwrap(trending.settingsKey)
        TVHomeCatalogOrder.writeSnapshotRows([popular, trending])
        TVHomeCatalogOrder.setRowEnabled(trending, isEnabled: false)   // the user's own choice
        TVHomeCatalogOrder.setCustomCatalogTitles([popularKey: "My Picks"])
        XCTAssertTrue(TVHomeCatalogOrder.isRowEnabled(popular))

        // Settings > Add-ons: the add-on is turned off. Its rows leave Home.
        TVHomeCatalogOrder.setDisabledAddonSources(ids: [addonID], names: ["Example Addon"])
        XCTAssertFalse(TVHomeCatalogOrder.isRowEnabled(popular))
        XCTAssertFalse(TVHomeCatalogOrder.isRowEnabled(trending))

        // Account sync sends each row's own choice, not the add-on's state.
        let pushed = TVHomeCatalogOrder.syncItems()
        XCTAssertEqual(try item(pushed, "popular")["enabled"] as? Bool, true)
        XCTAssertEqual(try item(pushed, "trending")["enabled"] as? Bool, false)
        XCTAssertEqual(try item(pushed, "popular")["custom_title"] as? String, "My Picks")
        XCTAssertLessThan(try XCTUnwrap(try item(pushed, "popular")["order"] as? Int),
                          try XCTUnwrap(try item(pushed, "trending")["order"] as? Int))

        // The account's copy comes back on the next pull.
        _ = NuvioSyncManager.applyHomeCatalogSettings(
            HomeCatalogSyncPayload(dictionary: ["items": pushed, "show_catalog_type": true]),
            localProfileId: profile.id
        )
        XCTAssertEqual(TVHomeCatalogOrder.disabledCatalogKeys(), [trendingKey])
        XCTAssertFalse(TVHomeCatalogOrder.isRowEnabled(popular), "still off while the add-on is off")

        // The add-on is turned on again: the rows that were on come back, the one turned off stays off.
        TVHomeCatalogOrder.setDisabledAddonSources(ids: [], names: [])
        XCTAssertTrue(TVHomeCatalogOrder.isRowEnabled(popular))
        XCTAssertFalse(TVHomeCatalogOrder.isRowEnabled(trending))
        XCTAssertEqual(TVHomeCatalogOrder.customTitle(forCatalogKey: popularKey), "My Picks")
    }

    /// A row turned off on its own still syncs as off, add-on on or off.
    func testARowTurnedOffOnItsOwnStillSyncsAsOff() throws {
        let popular = row("popular")
        TVHomeCatalogOrder.writeSnapshotRows([popular])
        TVHomeCatalogOrder.setRowEnabled(popular, isEnabled: false)
        XCTAssertEqual(try item(TVHomeCatalogOrder.syncItems(), "popular")["enabled"] as? Bool, false)
        TVHomeCatalogOrder.setDisabledAddonSources(ids: [addonID], names: ["Example Addon"])
        XCTAssertEqual(try item(TVHomeCatalogOrder.syncItems(), "popular")["enabled"] as? Bool, false)
    }
}
