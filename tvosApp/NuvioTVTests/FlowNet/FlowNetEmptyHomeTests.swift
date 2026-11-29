import Foundation
import XCTest
@testable import NuvioTV

// Fork (FlowNet TV): Home without rows (every add-on removed) shows a focusable message, so the
// remote can still reach the sidebar or top bar; with rows, Home is unchanged.
final class FlowNetEmptyHomeTests: XCTestCase {
    private func title(_ id: String) throws -> NuvioMeta {
        let data = try JSONSerialization.data(withJSONObject: ["id": id, "type": "movie", "name": id])
        return try JSONDecoder().decode(NuvioMeta.self, from: data)
    }

    func testHomeWithoutRowsShowsTheFocusableMessage() {
        XCTAssertTrue(TVHomeNoCatalogsView.isShown(isMainHome: true, isLoading: false, hasError: false, sections: []))
        // Rows that are there but empty (none reach Home's visible rows) leave nothing to focus either.
        let empty = TVHomeSection(id: "addon_movie_top", title: "Popular", items: [])
        XCTAssertTrue(TVHomeNoCatalogsView.isShown(isMainHome: true, isLoading: false, hasError: false, sections: [empty]))
    }

    func testRowsKeepHomeAsItIs() throws {
        let row = TVHomeSection(id: "addon_movie_top", title: "Popular", items: [try title("a")])
        XCTAssertFalse(TVHomeNoCatalogsView.isShown(isMainHome: true, isLoading: false, hasError: false, sections: [row]))
        // A row still loading has focusable cards of its own.
        let loading = TVHomeSection(id: "addon_series_top", title: "Popular", items: [], isLoadingPlaceholder: true)
        XCTAssertFalse(TVHomeNoCatalogsView.isShown(isMainHome: true, isLoading: false, hasError: false, sections: [loading]))
    }

    func testLoadingErrorsAndCollectionsKeepTheirOwnStates() {
        XCTAssertFalse(TVHomeNoCatalogsView.isShown(isMainHome: true, isLoading: true, hasError: false, sections: []))
        XCTAssertFalse(TVHomeNoCatalogsView.isShown(isMainHome: true, isLoading: false, hasError: true, sections: []))
        XCTAssertFalse(TVHomeNoCatalogsView.isShown(isMainHome: false, isLoading: false, hasError: false, sections: []))
    }

    func testRowsAreNotWorkedOutWhileHomeLoads() {
        var read = false
        func sections() -> [TVHomeSection] { read = true; return [] }
        _ = TVHomeNoCatalogsView.isShown(isMainHome: true, isLoading: true, hasError: false, sections: sections())
        XCTAssertFalse(read)
    }

    func testTheMessageUsesUpstreamsText() {
        L10n.reload(languageTag: "en")
        XCTAssertEqual(L10n.string("home_no_catalog_addons", fallback: ""),
                       "No catalog addons installed. Install a catalog addon to see content.")
    }
}
