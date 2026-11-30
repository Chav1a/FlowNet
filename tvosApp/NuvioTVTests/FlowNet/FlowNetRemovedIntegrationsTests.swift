import Foundation
import XCTest
@testable import NuvioTV

// Fork (FlowNet TV): native P2P, the Real-Debrid, TorBox and Premiumize integrations and the
// built-in AIOStreams are removed (FORK.md, "Removed integrations"); since 2026-11-30 their code is
// gone too, not only switched off. These prove that saved settings and account data from earlier
// builds stay readable and turn nothing on, and that ordinary playable sources are unaffected.
final class FlowNetRemovedIntegrationsTests: XCTestCase {
    private var suiteName: String!
    private var store: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "FlowNetRemovedIntegrationsTests.\(UUID().uuidString)"
        store = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() {
        store.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testLegacyP2PSettingsAreKeptAsTheyWere() {
        store.set(true, forKey: SettingsKey.p2pEnabled)
        store.set(true, forKey: SettingsKey.p2pConsentAccepted)
        store.set(12.0, forKey: SettingsKey.p2pCacheLimitGB)
        // Nothing reads them to play torrents, and nothing deletes them either.
        XCTAssertTrue(store.bool(forKey: SettingsKey.p2pEnabled))
        XCTAssertEqual(store.double(forKey: SettingsKey.p2pCacheLimitGB), 12.0)
    }

    func testTorrentOnlySourcesAreNotPlayableButDirectOnesAre() {
        let torrent = NuvioStream(
            url: nil,
            name: "Torrent 1080p",
            description: nil,
            addonName: "Add-on",
            infoHash: "abcdefabcdefabcdefabcdefabcdefabcdefabcd"
        )
        let direct = NuvioStream(url: "https://example.com/movie.mkv", name: "Direct", description: nil, addonName: "Add-on")
        let second = NuvioStream(url: "https://example.com/episode.mp4", name: "Direct 2", description: nil, addonName: "Add-on")
        XCTAssertTrue(torrent.isTorrentStream)
        XCTAssertTrue(torrent.isDebridResolvable)

        let playable = SmartPlaybackSelector.playableStreams(from: [torrent, direct, second], includeDebrid: false)
        XCTAssertEqual(Set(playable.map(\.name)), ["Direct", "Direct 2"])
    }

    func testALeftoverBuiltInAIOStreamsAddressIsRecognised() {
        // A local address of the removed AIOStreams, saved by an earlier build, is skipped.
        XCTAssertTrue(AIOStreamsHost.isAIOAddon(URL(string: "http://127.0.0.1:8770/stremio/abc/manifest.json")!))
        XCTAssertTrue(AIOStreamsHost.isAIOAddon(URL(string: "http://127.0.0.1:8767/stremio/abc/manifest.json")!))
        // AIOStreams installed as an ordinary add-on from elsewhere is a normal add-on.
        XCTAssertFalse(AIOStreamsHost.isAIOAddon(URL(string: "https://aiostreams.example.com/stremio/abc/manifest.json")!))
        XCTAssertFalse(AIOStreamsHost.isAIOAddon(URL(string: "http://127.0.0.1:8770/other/manifest.json")!))
    }

    func testStoredDebridCredentialsStayReadableAndTurnNothingOn() {
        store.set(DebridProviderKind.realDebrid.rawValue, forKey: SettingsKey.debridProvider)
        store.set(true, forKey: SettingsKey.debridEnabled)
        store.set("legacy-token", forKey: SettingsKey.debridApiKey)

        // The Nuvio account sync still reads what a profile holds, to carry it through unchanged.
        XCTAssertEqual(DebridProviderKind(settingsValue: store.string(forKey: SettingsKey.debridProvider)), .realDebrid)
        XCTAssertEqual(DebridProviderKind(androidProviderId: "realdebrid"), .realDebrid)
        XCTAssertEqual(DebridProviderKind.torbox.androidProviderId, "torbox")
        // Nothing uses them: no Cloud Library.
        XCTAssertFalse(CloudLibraryService(store: store).isAvailable)
    }

    @MainActor
    func testLicenseTextsShipInTheApp() throws {
        let bundle = Bundle(for: PluginStore.self)
        for name in ["GPL-3.0", "LGPL-3.0", "LGPL-2.1", "Apache-2.0", "AetherEngine-LICENSE", "THIRD_PARTY_NOTICES"] {
            let url = try XCTUnwrap(
                bundle.url(forResource: name, withExtension: "txt") ?? Bundle.main.url(forResource: name, withExtension: "txt"),
                name
            )
            XCTAssertFalse(try String(contentsOf: url, encoding: .utf8).isEmpty, name)
        }
    }
}
