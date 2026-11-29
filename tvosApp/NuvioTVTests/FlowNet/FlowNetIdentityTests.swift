import Foundation
import XCTest
@testable import NuvioTV

// Fork (FlowNet): FlowNet's own identity (since 1.0.1), read from the built app. It installs
// beside NuvioTVOS and FlowNet TV 1.0.0, and its own links never open NuvioTVOS.
final class FlowNetIdentityTests: XCTestCase {
    private func info(_ key: String) -> Any? { Bundle.main.object(forInfoDictionaryKey: key) }

    func testTheAppIsFlowNet() {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "chav1a.flownet")
        XCTAssertEqual(info("CFBundleDisplayName") as? String, "FlowNet")
        XCTAssertEqual(info("BGTaskSchedulerPermittedIdentifiers") as? [String], ["chav1a.flownet.topshelf.refresh"])
        XCTAssertEqual(TopShelfBackgroundRefresh.taskIdentifier, "chav1a.flownet.topshelf.refresh")
    }

    func testFlowNetOpensItsOwnSchemeAndNuvioAddOnLinks() {
        let types = info("CFBundleURLTypes") as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        XCTAssertTrue(schemes.contains("flownet"))
        XCTAssertTrue(schemes.contains("nuvio"))
        XCTAssertTrue(schemes.contains("stremio"))
        XCTAssertFalse(schemes.contains("nuvio-tv"), "NuvioTVOS's own scheme stays NuvioTVOS's")
    }

    func testTopShelfCardsOpenFlowNet() throws {
        let json = #"{"contentId":"tt1","contentType":"movie","title":"A","progress":0.5,"artworkFileName":"a.jpg"}"#
        let entry = try JSONDecoder().decode(TopShelfEntry.self, from: Data(json.utf8))
        XCTAssertEqual(entry.detailsURL?.scheme, "flownet")
        XCTAssertEqual(entry.deepLinkURL?.scheme, "flownet")
    }

    func testExternalPlayersReturnToFlowNet() {
        XCTAssertEqual(ExternalPlaybackCallback.parse(URL(string: "flownet://external-playback/ABC")!)?.id, "ABC")
        XCTAssertNil(ExternalPlaybackCallback.parse(URL(string: "nuvio-tv://external-playback/ABC")!))
    }

    func testUpdatesAndAnnouncementsComeFromFlowNet() {
        XCTAssertEqual(FlowNetRelease.repository, "Chav1a/FlowNetTV")
        XCTAssertEqual(AnnouncementService.feedEndpoint.absoluteString,
                       "https://raw.githubusercontent.com/Chav1a/FlowNetTV/main/announcements.json")
    }

    func testOriginalIsThePrimaryIcon() {
        XCTAssertNil(NuvioAppIcon.original.alternateIconName)
        XCTAssertEqual(NuvioAppIcon.allCases.compactMap(\.alternateIconName).count, 5)
    }
}
