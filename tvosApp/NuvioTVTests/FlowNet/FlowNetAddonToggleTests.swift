import Foundation
import XCTest
@testable import NuvioTV

// Fork (FlowNet TV): turning a catalog add-on off hides its rows; turning it back on brings back
// the rows that were on and keeps the rows the user turned off themselves.
final class FlowNetAddonToggleTests: XCTestCase {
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

    /// Disable the add-on, then enable it again.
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

        XCTAssertEqual(TVHomeCatalogOrder.disabledCatalogKeys(), [trendingKey], "the add-on's state isn't a row choice")

        // The add-on is turned on again: the rows that were on come back, the one turned off stays off.
        TVHomeCatalogOrder.setDisabledAddonSources(ids: [], names: [])
        XCTAssertTrue(TVHomeCatalogOrder.isRowEnabled(popular))
        XCTAssertFalse(TVHomeCatalogOrder.isRowEnabled(trending))
        XCTAssertEqual(TVHomeCatalogOrder.customTitle(forCatalogKey: popularKey), "My Picks")
    }
}
