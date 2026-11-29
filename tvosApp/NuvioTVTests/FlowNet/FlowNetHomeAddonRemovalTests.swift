import Foundation
import XCTest
@testable import NuvioTV

// Fork (FlowNet TV): a deleted catalog add-on's rows leave Home with the refresh its removal
// starts, through upstream's own removal receipts (`AddonCatalogRemovalStore`); other add-ons'
// rows and collections stay. Before, Home's viewport refresh carried the deleted rows over and
// never dropped them, so they stayed until a restart or a profile switch.
@MainActor
final class FlowNetHomeAddonRemovalTests: XCTestCase {
    private var profiles: [String] = []
    // `.invalid` never resolves: a refresh asking an add-on that is still installed fails at once.
    private let aURL = "https://a.invalid/manifest.json"
    private let bURL = "https://b.invalid/manifest.json"

    override func tearDown() {
        TVHomeCatalogOrder.waitForSnapshotPersistenceForTesting()
        for id in profiles {
            let settings = ProfileSettings.store(for: id)
            HomeCatalogPayloadStore.removeAll(in: settings, profileID: id)
            LargePayloadStore.remove(key: "homeCatalogTitles_\(id)", directory: "catalogSnapshots")
            settings.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(id)")
        }
        TVHomeCatalogOrder.invalidateSnapshotCache()
        ProfileSettings.clearActiveProfile()
        super.tearDown()
    }

    private func profile() -> (String, UserDefaults) {
        let id = "home-addon-removal-\(UUID().uuidString)"
        profiles.append(id)
        ProfileSettings.setActiveProfile(id, isPrimary: false)
        let settings = ProfileSettings.store(for: id)
        // Only the test's add-ons: no built-in rows asking the network.
        CinemetaCatalogRepository.setCinemetaDisabled(true, in: settings)
        return (id, settings)
    }

    private func meta(_ id: String) throws -> NuvioMeta {
        let data = try JSONSerialization.data(withJSONObject: ["id": id, "type": "movie", "name": id])
        return try JSONDecoder().decode(NuvioMeta.self, from: data)
    }

    /// A row as Home loaded it from add-on [addon].
    private func loadedRow(_ addon: String, url: String) throws -> TVHomeSection {
        TVHomeSection(id: "addon_\(addon)_movie_top", title: addon, items: [try meta("\(addon)-1")],
                      contentType: "movie", catalogId: "top", addonId: addon, addonName: addon, manifestURL: url)
    }

    private func snapshotRow(of section: TVHomeSection) -> TVHomeCatalogOrder.SnapshotRow {
        TVHomeCatalogOrder.SnapshotRow(
            id: section.id, title: section.title, addonName: section.addonName, addonId: section.addonId,
            contentType: section.contentType, catalogId: section.catalogId, manifestURL: section.manifestURL,
            settingsKey: "\(section.addonId ?? "")_movie_top"
        )
    }

    private func install(_ urls: [String], in settings: UserDefaults) {
        CinemetaCatalogRepository.setConfiguredStreamAddonPreferences(
            urls.map { StreamAddonPreference(url: $0, enabled: true) }, in: settings)
    }

    /// Settings → Add-ons → Remove, as `persistSyncedAddons(removedAddon:)` saves it.
    private func uninstall(keeping urls: [String], knownIDs: [String: String], in settings: UserDefaults) {
        CinemetaCatalogRepository.setConfiguredStreamAddonPreferences(
            urls.map { StreamAddonPreference(url: $0, enabled: true) }, in: settings, knownManifestIDs: knownIDs)
    }

    private func refresh(_ store: TVHomeStore, profile id: String) async {
        let key = TVHomeMainCatalogLoadKey(
            identity: TVHomeContentIdentity(profileId: id, catalogRevision: 1),
            catalogInputSignature: store.mainCatalogRepository.homeCatalogInputSignature,
            tmdbSettingsKey: "", isGridLayout: false
        )
        await store.loadMainCatalog(for: key, forceReload: true, automaticallyRetry: false)
    }

    func testRemovingTheLastCatalogAddOnEmptiesHomeOnTheNextRefresh() async throws {
        let (id, settings) = profile()
        install([aURL], in: settings)
        let a = try loadedRow("a", url: aURL)
        TVHomeCatalogOrder.writeSnapshotRows([snapshotRow(of: a)], in: settings)
        let store = TVHomeStore()
        store.sections = [a]   // Home as loaded before the removal.
        store.hero = a.items.first

        uninstall(keeping: [], knownIDs: [aURL: "a"], in: settings)
        await refresh(store, profile: id)

        XCTAssertEqual(store.sections.map(\.id), [], "the deleted add-on's row is gone")
        XCTAssertNil(store.hero, "no removed title left as Home's hero or backdrop")
        XCTAssertNil(store.mainCatalogErrorMessage, "an empty Home, not a failed one")
        XCTAssertTrue(TVHomeNoCatalogsView.isShown(isMainHome: true, isLoading: store.mainCatalogIsLoading,
                                                   hasError: store.mainCatalogErrorMessage != nil, sections: store.sections))
    }

    func testRemovingOneOfTwoCatalogAddOnsKeepsTheOther() async throws {
        let (id, settings) = profile()
        install([aURL, bURL], in: settings)
        let a = try loadedRow("a", url: aURL)
        let b = try loadedRow("b", url: bURL)
        TVHomeCatalogOrder.writeSnapshotRows([snapshotRow(of: a), snapshotRow(of: b)], in: settings)
        let store = TVHomeStore()
        store.sections = [a, b]
        store.hero = a.items.first

        uninstall(keeping: [bURL], knownIDs: [aURL: "a", bURL: "b"], in: settings)
        await refresh(store, profile: id)

        // B could not be asked again (its host never answers), so Home keeps its loaded row.
        XCTAssertEqual(store.sections.map(\.id), [b.id])
        XCTAssertEqual(store.hero?.id, "b-1", "the hero is a title still on Home")
        // Home's focused title came from A's row: that row is gone, so it no longer backs the backdrop.
        XCTAssertTrue(TVHomeRemovedTitles.rowIsGone(a.id, from: store.sections))
        XCTAssertFalse(TVHomeRemovedTitles.rowIsGone(b.id, from: store.sections))
    }

    /// A row that is only loading again keeps its id: its focused title is not dropped.
    func testALoadingRowIsNotGone() throws {
        let a = try loadedRow("a", url: aURL)
        let loading = TVHomeSection(id: a.id, title: a.title, items: [], isLoadingPlaceholder: true)
        XCTAssertFalse(TVHomeRemovedTitles.rowIsGone(a.id, from: [loading]))
        XCTAssertTrue(TVHomeRemovedTitles.titleIsGone("a-1", from: [loading]))
        XCTAssertFalse(TVHomeRemovedTitles.titleIsGone("a-1", from: [a]))
    }

    func testTheRefreshCarriesOverEverythingButTheRemovedAddOnsRows() throws {
        let (_, settings) = profile()
        install([aURL, bURL], in: settings)
        let a = try loadedRow("a", url: aURL)
        let b = try loadedRow("b", url: bURL)
        TVHomeCatalogOrder.writeSnapshotRows([snapshotRow(of: a), snapshotRow(of: b)], in: settings)
        let visibility = TVHomeCatalogOrder.homeVisibilityContext()

        // Nothing removed: all of Home's loaded rows wait for their refresh, as upstream does.
        XCTAssertEqual(TVHomeStore.catalogSectionsCarriedIntoRefresh(
            [a, b], visibility: visibility, removed: AddonCatalogRemovalStore.context(in: settings)).map(\.id), [a.id, b.id])

        uninstall(keeping: [bURL], knownIDs: [aURL: "a", bURL: "b"], in: settings)
        XCTAssertEqual(TVHomeStore.catalogSectionsCarriedIntoRefresh(
            [a, b], visibility: visibility, removed: AddonCatalogRemovalStore.context(in: settings)).map(\.id), [b.id])
    }

    /// Requests that were in flight for the old add-on list belong to the old load key: the store
    /// discards their answers (`isCurrentMainCatalogRequest`), so they can't bring the rows back.
    func testRemovalStartsANewLoadKeySoOlderRequestsAreDiscarded() {
        let (_, settings) = profile()
        install([aURL, bURL], in: settings)
        let repository = CinemetaCatalogRepository()
        let before = repository.homeCatalogInputSignature
        uninstall(keeping: [bURL], knownIDs: [aURL: "a", bURL: "b"], in: settings)
        XCTAssertNotEqual(repository.homeCatalogInputSignature, before)
    }

    func testReinstallingTheAddOnBringsItsRowsBack() throws {
        let (_, settings) = profile()
        install([aURL], in: settings)
        let a = try loadedRow("a", url: aURL)
        TVHomeCatalogOrder.writeSnapshotRows([snapshotRow(of: a)], in: settings)
        uninstall(keeping: [], knownIDs: [aURL: "a"], in: settings)
        install([aURL], in: settings)
        XCTAssertEqual(TVHomeStore.catalogSectionsCarriedIntoRefresh(
            [a], visibility: TVHomeCatalogOrder.homeVisibilityContext(),
            removed: AddonCatalogRemovalStore.context(in: settings)).map(\.id), [a.id])
    }
}
