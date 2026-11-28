import Foundation
import XCTest
@testable import NuvioTV

// Fork (FlowNet TV): native P2P, the Real-Debrid, TorBox and Premiumize integrations and the
// built-in AIOStreams are removed (FORK.md, "Removed integrations"). These prove that nothing can
// start them again, that legacy settings and account data are inert but preserved, and that
// ordinary playable sources are unaffected.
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

    func testLegacyP2PSettingsCannotEnableTorrentPlayback() {
        store.set(true, forKey: SettingsKey.p2pEnabled)
        store.set(true, forKey: SettingsKey.p2pConsentAccepted)
        XCTAssertFalse(TorrentSettings.isEnabled(store: store))
    }

    @MainActor
    func testTorrentEngineCannotStart() async {
        let engine = TorrentEngineManager.shared
        do {
            _ = try await engine.startStream(infoHash: "0123456789abcdef0123456789abcdef01234567")
            XCTFail("FlowNet TV has no torrent engine")
        } catch {}
        XCTAssertFalse(engine.isStreaming)
        XCTAssertNil(engine.activeStreamURL)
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

        let playable = SmartPlaybackSelector.playableStreams(from: [torrent, direct, second], includeDebrid: false)
        XCTAssertEqual(Set(playable.map(\.name)), ["Direct", "Direct 2"])
    }

    @MainActor
    func testBuiltInAIOStreamsNeverRunsOrIsAsked() async {
        XCTAssertFalse(AIOStreamsHost.isServingAddon)
        XCTAssertTrue(AIOStreamsHost.aioAddonURLs(besides: []).isEmpty)
        XCTAssertNil(AIOStreamsHost.startingAddonURL(besides: []))
        let waited = await AIOStreamsHost.waitForAddon(seconds: 20)
        XCTAssertNil(waited)
        AIOStreamsHost.shared.startIfWanted()
        XCTAssertFalse(AIOStreamsHost.isServingAddon)

        // A leftover local address of the removed AIOStreams is recognised and never asked.
        let leftover = URL(string: "http://127.0.0.1:8770/stremio/abc/manifest.json")!
        XCTAssertTrue(AIOStreamsHost.isAIOAddon(leftover))
        XCTAssertTrue(AIOStreamsHost.requestIDs(videoId: "tt0133093", alternatives: []) { _ in true }.isEmpty)
        // AIOStreams installed as an ordinary add-on from elsewhere is a normal add-on.
        XCTAssertFalse(AIOStreamsHost.isAIOAddon(URL(string: "https://aiostreams.example.com/stremio/abc/manifest.json")!))
        XCTAssertNil(AIOStreamsHost.loadBackup())
    }

    func testAccountCopyOfAIOStreamsSettingsIsPassedThroughUnchanged() {
        let remote: [String: Any] = ["enabled": true, "settings": ["source": "x"], "backup": ["config": "c"]]
        let exported = AIOSettingsSync.export(store: store, existing: remote, backup: nil)
        XCTAssertEqual(exported as NSDictionary?, remote as NSDictionary)
        XCTAssertNil(AIOSettingsSync.export(store: store, existing: nil, backup: nil))
        XCTAssertNil(AIOSettingsSync.importPayload(remote, store: store, localBackup: nil) { _ in
            XCTFail("Nothing is saved from the account")
            return false
        })
        XCTAssertTrue(AIOSettingsSync.observedValues(store: store).isEmpty)
    }

    func testStoredDebridCredentialsAreNeverUsed() {
        store.set(DebridProviderKind.realDebrid.rawValue, forKey: SettingsKey.debridProvider)
        store.set(true, forKey: SettingsKey.debridEnabled)
        store.set("legacy-token", forKey: SettingsKey.realDebridAccessToken)

        // Stored or synced credentials (kept for the account sync) turn nothing on.
        XCTAssertFalse(DebridResolver(store: store).isEnabled)
        XCTAssertFalse(DebridStreamPresentation(store: store).isDebridEnabled)
        XCTAssertFalse(CloudLibraryService(store: store).isAvailable)
        for kind in DebridProviderKind.allCases {
            XCTAssertFalse(kind.hasResolver, kind.rawValue)
        }
    }

    func testLicenseTextsShipInTheApp() throws {
        let bundle = Bundle(for: AIOStreamsHost.self)
        for name in ["GPL-3.0", "LGPL-3.0", "LGPL-2.1", "Apache-2.0", "AetherEngine-LICENSE", "THIRD_PARTY_NOTICES"] {
            let url = try XCTUnwrap(
                bundle.url(forResource: name, withExtension: "txt") ?? Bundle.main.url(forResource: name, withExtension: "txt"),
                name
            )
            XCTAssertFalse(try String(contentsOf: url, encoding: .utf8).isEmpty, name)
        }
    }
}
