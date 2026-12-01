import Foundation
import XCTest
@testable import NuvioTV

// Fork (Chav1a/NuvioTVOS): upstream's profile-binding rule (docs/engineering/maintenance-notes.md,
// "bind async work to its profile") for built-in Usenet. Work captures its profile when it starts and keeps it through
// every await, whatever profile is active or saved meanwhile.
final class BuiltInUsenetProfileBindingTests: XCTestCase {
    final class Box: @unchecked Sendable {
        let lock = NSLock()
        var items: [String: Data] = [:]
        var agents: [String] = []
    }

    private var box: Box!
    private var savedStorage: BuiltInUsenetStore.Storage!

    override func setUp() {
        super.setUp()
        box = Box()
        let box = box!
        savedStorage = BuiltInUsenetStore.storage
        // The test runner's simulator can't write to Keychain; memory stands in for it.
        BuiltInUsenetStore.storage = BuiltInUsenetStore.Storage(
            read: { scope in box.lock.lock(); defer { box.lock.unlock() }; return box.items[scope] },
            write: { data, scope in box.lock.lock(); box.items[scope] = data; box.lock.unlock(); return true },
            delete: { scope in box.lock.lock(); box.items[scope] = nil; box.lock.unlock() })
        StubProtocol.box = box
    }

    override func tearDown() {
        BuiltInUsenetStore.storage = savedStorage
        StubProtocol.box = nil
        super.tearDown()
    }

    private func configuration(agent: String, maxSize: Int = 0) -> BuiltInUsenetConfiguration {
        var config = BuiltInUsenetConfiguration()
        config.searchUserAgent = agent
        config.maxSizeGb = maxSize
        config.indexers = [UsenetIndexer(id: "i", name: "Indexer", apiUrl: "https://indexer.test", apiKey: "k", apiPath: "/api")]
        return config
    }

    func testThePhonePageStaysOnTheProfileItStartedFor() async throws {
        let first = "binding-\(UUID().uuidString)", second = "binding-\(UUID().uuidString)"
        try BuiltInUsenetStore.save(configuration(agent: "A/1", maxSize: 10), profileScope: first)
        try BuiltInUsenetStore.save(configuration(agent: "B/1", maxSize: 20), profileScope: second)
        let page = BuiltInUsenetPhoneBackend.live(profileScope: first)

        // Another profile changes while the page is open (as when the TV switches to it).
        try BuiltInUsenetStore.save(configuration(agent: "B/2", maxSize: 30), profileScope: second)
        var settings = PhoneSearchSettings(of: page.load())
        settings.maxSizeGb = 15
        let reply = await BuiltInUsenetPhoneAPI.handle(method: "POST", path: "/api/settings",
                                                       body: try JSONEncoder().encode(settings), backend: page)
        XCTAssertEqual(reply.status, 200)
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: first).maxSizeGb, 15)
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: second).maxSizeGb, 30)
        XCTAssertEqual(page.load().searchUserAgent, "A/1")
    }

    func testASearchSessionKeepsTheConfigurationItStartedWith() throws {
        let scope = "binding-\(UUID().uuidString)"
        try BuiltInUsenetStore.save(configuration(agent: "A/1", maxSize: 10), profileScope: scope)
        let config = BuiltInUsenetStore.configuration(profileScope: scope)
        try BuiltInUsenetStore.save(configuration(agent: "A/2", maxSize: 99), profileScope: scope)
        XCTAssertEqual(config.searchAgent, "A/1")
        XCTAssertEqual(config.maxSizeGb, 10)
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: scope).maxSizeGb, 99)
    }

    func testConcurrentRequestsSendTheirOwnProfilesUserAgent() async throws {
        let client = makeClient()
        let indexer = configuration(agent: "").indexers[0]
        async let a: Void = NewznabClient.$agent.withValue("ProfileA/1") { _ = try? await client.capabilities(indexer, live: true) }
        async let b: Void = NewznabClient.$agent.withValue("ProfileB/1") { _ = try? await client.capabilities(indexer, live: true) }
        _ = await (a, b)
        XCTAssertEqual(Set(agents()), ["ProfileA/1", "ProfileB/1"])
    }

    func testAWholeSearchSendsItsSessionsUserAgent() async throws {
        let client = makeClient()
        let config = configuration(agent: "Session/1")
        await BuiltInUsenetService.search(config: config, type: "movie", videoId: "tt0133093", client: client) { _ in }
        XCTAssertFalse(agents().isEmpty)
        XCTAssertEqual(Set(agents()), ["Session/1"], "caps and searches, child tasks included")
    }

    /// A search with nothing to look for (an episode without usable season and episode numbers, or
    /// a title without an IMDb or TMDB id) finishes empty at once, without an indexer request.
    /// Season 0 (specials) with episode 1 is the smallest episode that is searched.
    func testASearchWithNothingToLookForFinishesWithoutARequest() async throws {
        let config = configuration(agent: "Session/1")
        let unsearchable = [("series", "tt0133093"), ("series", "tt0133093:-1:1"), ("series", "tt0133093:1:0"),
                            ("series", "tt0133093:x:1"), ("series", "tmdb:603:1"), ("movie", "kitsu:1"), ("movie", "tmdb:abc")]
        for (type, videoId) in unsearchable {
            let updates = UpdateLog()
            await BuiltInUsenetService.search(config: config, type: type, videoId: videoId, client: makeClient()) { await updates.add($0) }
            let received = await updates.all
            XCTAssertEqual(received.count, 1, videoId)
            XCTAssertEqual(received.first?.finished, true, videoId)
            XCTAssertEqual(received.first?.streams.isEmpty, true, videoId)
            XCTAssertEqual(received.first?.failures.isEmpty, true, videoId)
        }
        XCTAssertTrue(agents().isEmpty, "no request for any of them")

        await BuiltInUsenetService.search(config: config, type: "series", videoId: "tt0133093:0:1", client: makeClient()) { _ in }
        XCTAssertFalse(agents().isEmpty, "season 0, episode 1 is searched")
    }

    private actor UpdateLog {
        private(set) var all: [BuiltInUsenetUpdate] = []
        func add(_ update: BuiltInUsenetUpdate) { all.append(update) }
    }

    // MARK: Network stub

    private func agents() -> [String] {
        box.lock.lock()
        defer { box.lock.unlock() }
        return box.agents
    }

    private func makeClient() -> NewznabClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        let defaults = UserDefaults(suiteName: "binding-\(UUID().uuidString)")!
        return NewznabClient(defaults: defaults, session: URLSession(configuration: configuration))
    }

    final class StubProtocol: URLProtocol {
        nonisolated(unsafe) static var box: Box?

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            if let box = Self.box {
                box.lock.lock()
                box.agents.append(request.value(forHTTPHeaderField: "User-Agent") ?? "")
                box.lock.unlock()
            }
            let caps = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?
                .contains { $0.name == "t" && $0.value == "caps" } == true
            let body = caps
                ? #"<caps><limits max="100"/><searching><movie-search available="yes" supportedParams="q,imdbid"/><tv-search available="yes" supportedParams="q,imdbid,season,ep"/><search available="yes"/></searching></caps>"#
                : #"<rss><channel><item><title>The.Matrix.1999.1080p.BluRay.x264-GRP</title><enclosure type="application/x-nzb" url="https://indexer.test/get/1"/></item></channel></rss>"#
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }

        override func stopLoading() {}
    }
}
