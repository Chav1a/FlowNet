import XCTest
@testable import NuvioTV

final class DebridStreamPresentationTests: XCTestCase {
    private var testStore: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        try await super.setUp()
        suiteName = "test.debrid.presentation.\(UUID().uuidString)"
        testStore = UserDefaults(suiteName: suiteName)!
        LocalDebridTestURLProtocol.handler = nil
        LocalDebridTestURLProtocol.firstBatchHashes = []
        await LocalDebridService.resetRealDebridAvailabilityCacheForTesting()
    }

    override func tearDown() async throws {
        testStore.removePersistentDomain(forName: suiteName)
        LocalDebridTestURLProtocol.handler = nil
        LocalDebridTestURLProtocol.firstBatchHashes = []
        await LocalDebridService.resetRealDebridAvailabilityCacheForTesting()
        try await super.tearDown()
    }

    func testProviderKindShortNames() {
        XCTAssertEqual(DebridProviderKind.torbox.shortName, "TB")
        XCTAssertEqual(DebridProviderKind.realDebrid.shortName, "RD")
        XCTAssertEqual(DebridProviderKind.premiumize.shortName, "PM")
        XCTAssertEqual(DebridProviderKind.allDebrid.shortName, "AD")
        XCTAssertEqual(DebridProviderKind.debridLink.shortName, "DL")
        XCTAssertEqual(DebridProviderKind.none.shortName, "")
    }

    func testPassesThroughWhenDebridDisabled() async {
        testStore.set(false, forKey: SettingsKey.debridEnabled)
        testStore.set(DebridProviderKind.torbox.rawValue, forKey: SettingsKey.debridProvider)
        testStore.set("test-token", forKey: SettingsKey.torboxAccessToken)

        let presentation = DebridStreamPresentation(store: testStore)
        XCTAssertFalse(presentation.isDebridEnabled)

        let rawStream = NuvioStream(
            url: nil,
            name: "Torrentio 1080p",
            description: "1080p | 2.5 GB",
            addonName: "Torrentio",
            infoHash: "0123456789abcdef0123456789abcdef01234567"
        )

        let results = await presentation.present(streams: [rawStream])
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.name, "Torrentio 1080p")
        XCTAssertFalse(results.first?.isCached == true)
    }

    func testPassesThroughWhenNoTokenConfigured() async {
        testStore.set(true, forKey: SettingsKey.debridEnabled)
        testStore.set(DebridProviderKind.torbox.rawValue, forKey: SettingsKey.debridProvider)
        testStore.set("", forKey: SettingsKey.torboxAccessToken)

        let presentation = DebridStreamPresentation(store: testStore)
        XCTAssertFalse(presentation.isDebridEnabled)

        let rawStream = NuvioStream(
            url: nil,
            name: "Torrentio 1080p",
            description: nil,
            addonName: "Torrentio",
            infoHash: "0123456789abcdef0123456789abcdef01234567"
        )

        let results = await presentation.present(streams: [rawStream])
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.name, "Torrentio 1080p")
    }

    func testDirectHTTPStreamsAreNeverFilteredOrModified() async {
        testStore.set(true, forKey: SettingsKey.debridEnabled)
        testStore.set(DebridProviderKind.torbox.rawValue, forKey: SettingsKey.debridProvider)
        testStore.set("test-token", forKey: SettingsKey.torboxAccessToken)

        let presentation = DebridStreamPresentation(store: testStore)

        let directStream = NuvioStream(
            url: "https://example.com/direct_stream.mkv",
            name: "Direct HTTP",
            description: nil,
            addonName: "HTTP Addon"
        )

        let results = await presentation.present(streams: [directStream])
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.url, "https://example.com/direct_stream.mkv")
        XCTAssertEqual(results.first?.name, "Direct HTTP")
    }

    // Fork (FlowNet TV): the Real-Debrid, TorBox and Premiumize integrations are removed (see
    // FORK.md). Upstream's tests of their cache checks, resolving and Cloud Library are replaced by
    // these, which prove that stored or synced credentials can't bring them back.

    func testStoredCredentialsNeverTriggerCacheChecksOrRequests() async throws {
        var requests = 0
        LocalDebridTestURLProtocol.handler = { request in
            requests += 1
            return try Self.response(for: request, status: 200, json: [String: Any]())
        }
        for (kind, key) in [(DebridProviderKind.realDebrid, SettingsKey.realDebridAccessToken),
                            (.torbox, SettingsKey.torboxAccessToken),
                            (.premiumize, SettingsKey.premiumizeAccessToken)] {
            testStore.set(true, forKey: SettingsKey.debridEnabled)
            testStore.set(kind.rawValue, forKey: SettingsKey.debridProvider)
            testStore.set("legacy-token", forKey: key)

            let presentation = DebridStreamPresentation(
                store: testStore,
                localDebridService: LocalDebridService(session: Self.mockSession())
            )
            XCTAssertFalse(presentation.isDebridEnabled, "\(kind.rawValue) must stay disconnected")
            let stream = NuvioStream(
                url: nil,
                name: "Torrentio 1080p",
                description: nil,
                addonName: "Torrentio",
                infoHash: Self.uniqueHash()
            )
            let results = await presentation.present(streams: [stream])
            XCTAssertEqual(results.map(\.name), ["Torrentio 1080p"])
            XCTAssertFalse(results[0].isCached == true)
        }
        XCTAssertEqual(requests, 0)
    }

    func testDebridResolverIsNeverEnabledAndResolvesNothing() async {
        for (kind, key) in [(DebridProviderKind.realDebrid, SettingsKey.realDebridAccessToken),
                            (.torbox, SettingsKey.torboxAccessToken),
                            (.premiumize, SettingsKey.premiumizeAccessToken)] {
            XCTAssertFalse(kind.hasResolver)
            testStore.set(true, forKey: SettingsKey.debridEnabled)
            testStore.set(kind.rawValue, forKey: SettingsKey.debridProvider)
            testStore.set("legacy-token", forKey: key)
            let resolver = DebridResolver(store: testStore)
            XCTAssertFalse(resolver.isEnabled)
            let stream = NuvioStream(url: nil, name: "T", description: nil, addonName: "A", infoHash: Self.uniqueHash())
            let result = await resolver.resolvedURL(for: stream, season: nil, episode: nil)
            XCTAssertNil(result)
        }
    }

    func testCloudLibraryIsNeverAvailable() async {
        testStore.set(true, forKey: SettingsKey.cloudLibraryEnabled)
        testStore.set(DebridProviderKind.torbox.rawValue, forKey: SettingsKey.debridProvider)
        testStore.set("legacy-token", forKey: SettingsKey.torboxAccessToken)
        testStore.set("legacy-token", forKey: SettingsKey.premiumizeAccessToken)

        let service = CloudLibraryService(store: testStore)
        XCTAssertFalse(service.isAvailable)
        XCTAssertTrue(service.connectedProviders.isEmpty)
        do {
            _ = try await service.loadItems()
            XCTFail("The removed Cloud Library must not load")
        } catch {}
    }

    private static func mockSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LocalDebridTestURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private static func response(for request: URLRequest, status: Int, json: [String: Any]) throws -> (HTTPURLResponse, Data) {
        let data = try JSONSerialization.data(withJSONObject: json)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (response, data)
    }

    private static func uniqueHash(seed: Int = Int.random(in: 1...Int.max)) -> String {
        let hex = String(UInt64.random(in: 1...UInt64.max) ^ UInt64(seed), radix: 16)
        return String(repeating: "0", count: 40 - hex.count) + hex
    }
}

private final class LocalDebridTestURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    static var firstBatchHashes: [String] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            let requestedHashes = request.url?.path.split(separator: "/").filter { $0.count == 40 }.map(String.init) ?? []
            if requestedHashes.count == 50 {
                Self.firstBatchHashes = requestedHashes
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
