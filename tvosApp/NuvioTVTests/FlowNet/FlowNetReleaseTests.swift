import Foundation
import XCTest
@testable import NuvioTV

// Fork (FlowNet TV): the update check follows FlowNet TV's own releases. Upstream NuvioTVOS
// releases (3.x) must never be offered to FlowNet TV (1.x), whose versions are independent.
final class FlowNetReleaseTests: XCTestCase {
    @MainActor
    func testUpdateCheckReadsFlowNetReleases() {
        XCTAssertEqual(FlowNetRelease.repository, "Chav1a/FlowNet")
        XCTAssertEqual(
            ReleaseUpdateService.latestReleaseEndpoint.absoluteString,
            "https://api.github.com/repos/Chav1a/FlowNet/releases/latest"
        )
    }

    func testFlowNetReleaseLinkIsAccepted() throws {
        let release = try XCTUnwrap(ReleaseUpdateMetadata(
            tagName: "v1.0.1",
            releaseURLString: "https://github.com/Chav1a/FlowNet/releases/tag/v1.0.1"
        ))
        XCTAssertEqual(release.displayVersion, "1.0.1")
        XCTAssertGreaterThan(release.version, try XCTUnwrap(NumericReleaseVersion(tag: "1.0.0")))
    }

    func testUpstreamReleaseLinksAreRejected() {
        XCTAssertNil(ReleaseUpdateMetadata(
            tagName: "tvos-beta-3.5.5",
            releaseURLString: "https://github.com/bobsupra/NuvioTVOS/releases/tag/tvos-beta-3.5.5"
        ))
        XCTAssertNil(ReleaseUpdateMetadata(
            tagName: "tvos-beta-3.5.4-usenet.3",
            releaseURLString: "https://github.com/Chav1a/NuvioTVOS/releases/tag/tvos-beta-3.5.4-usenet.3"
        ))
    }

    @MainActor
    func testCachedUpstreamReleaseIsDropped() throws {
        // A release cached by an earlier NuvioTVOS install must not survive the update to FlowNet TV.
        let suite = "FlowNetReleaseTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let upstream = #"{"tagName":"tvos-beta-3.5.5","releaseURL":"https:\/\/github.com\/bobsupra\/NuvioTVOS\/releases\/tag\/tvos-beta-3.5.5"}"#
        defaults.set(Data(upstream.utf8), forKey: ReleaseUpdateService.cachedReleaseKey)

        let service = ReleaseUpdateService(defaults: defaults, runningVersion: "1.0.0")

        XCTAssertNil(service.latestRelease)
        XCTAssertFalse(service.isUpdateAvailable)
    }

    // Moved from the removed FlowNetAccountModeTests (2026-12-02), unchanged.
    func testAnInstalledVersionNewerThanTheLatestReleaseIsNotOfferedADowngrade() throws {
        let installed = try XCTUnwrap(NumericReleaseVersion(tag: "1.0.1"))
        let published = try XCTUnwrap(NumericReleaseVersion(tag: "v1.0.0"))
        XCTAssertFalse(published > installed)
        XCTAssertTrue(try XCTUnwrap(NumericReleaseVersion(tag: "v1.0.2")) > installed)
    }
}
