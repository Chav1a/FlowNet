import XCTest
@testable import NuvioTV

/// Fork (FlowNet TV): built-in Usenet finds streams on its own, with only catalog and subtitle add-ons
/// installed, in a Nuvio Account and a Local Account alike; and when it can't search, Settings and
/// the stream list say why, the same way, instead of blaming the add-ons.
///
/// Runs on a scratch settings suite and in-memory built-in Usenet storage (the test runner's
/// simulator can't write to Keychain), so it touches no setting another test reads.
final class FlowNetBuiltInUsenetDiscoveryTests: XCTestCase {
    private final class Box: @unchecked Sendable {
        let lock = NSLock()
        var items: [String: Data] = [:]
    }

    private var suiteName = ""
    private var store: UserDefaults!
    private var savedStorage: BuiltInUsenetStore.Storage!
    private var savedMode: String?
    private var box: Box!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "flownet.tests.usenetDiscovery.\(UUID().uuidString)"
        store = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        box = Box()
        let box = box!
        savedStorage = BuiltInUsenetStore.storage
        BuiltInUsenetStore.storage = BuiltInUsenetStore.Storage(
            read: { scope in box.lock.lock(); defer { box.lock.unlock() }; return box.items[scope] },
            write: { data, scope in box.lock.lock(); box.items[scope] = data; box.lock.unlock(); return true },
            delete: { scope in box.lock.lock(); box.items[scope] = nil; box.lock.unlock() })
        savedMode = UserDefaults.standard.string(forKey: FlowNetAccountMode.key)
    }

    override func tearDownWithError() throws {
        BuiltInUsenetStore.storage = savedStorage
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        if let savedMode {
            UserDefaults.standard.set(savedMode, forKey: FlowNetAccountMode.key)
        } else {
            UserDefaults.standard.removeObject(forKey: FlowNetAccountMode.key)
        }
        try super.tearDownWithError()
    }

    // MARK: - Searching without a stream add-on

    func testBuiltInUsenetSearchesWithoutAnyStreamAddonInANuvioAccount() throws {
        FlowNetAccountMode.current = .nuvio
        try assertSearchesWithoutStreamAddons()
    }

    func testBuiltInUsenetSearchesWithoutAnyStreamAddonInALocalAccount() throws {
        FlowNetAccountMode.current = .local
        try assertSearchesWithoutStreamAddons()
    }

    private func assertSearchesWithoutStreamAddons(file: StaticString = #filePath, line: UInt = #line) throws {
        let scope = "profile-\(UUID().uuidString)"
        try saveServers([server(enabled: true)])
        try saveConfiguration(enabled: true, indexers: [indexer()], scope: scope)

        for type in ["movie", "series"] {
            XCTAssertNotNil(BuiltInUsenetService.session(type: type, store: store, profileScope: scope),
                            "built-in Usenet searches \(type)s", file: file, line: line)
            XCTAssertNil(BuiltInUsenetService.notReadyReason(type: type, store: store, profileScope: scope),
                         file: file, line: line)
        }
        // Xperience (catalogs) and OpenSubtitles v3 (subtitles): no stream add-on, no plugin, no
        // AIOStreams. Built-in Usenet alone is a source, so discovery searches.
        XCTAssertNil(StreamsRepository.nothingToSearchReason(
            sources: 0, builtInUsenetReady: true, builtInUsenetNotReady: nil, otherwise: .noCompatibleAddons
        ), file: file, line: line)
        XCTAssertNil(StreamsRepository.nothingToSearchReason(
            sources: 0, builtInUsenetReady: true, builtInUsenetNotReady: nil, otherwise: .noAddonsConfigured
        ), file: file, line: line)
    }

    // MARK: - Not searching: the same reason everywhere

    func testTheSwitchOffIsReportedInsteadOfAnAddonMessage() throws {
        let scope = "profile-\(UUID().uuidString)"
        try saveServers([server(enabled: true)])
        try saveConfiguration(enabled: false, indexers: [indexer()], scope: scope)

        XCTAssertNil(BuiltInUsenetService.session(type: "movie", store: store, profileScope: scope))
        XCTAssertEqual(BuiltInUsenetService.notReadyReason(type: "movie", store: store, profileScope: scope), .off)
        XCTAssertEqual(StreamsRepository.nothingToSearchReason(
            sources: 0, builtInUsenetReady: false, builtInUsenetNotReady: .off, otherwise: .noCompatibleAddons
        ), .builtInUsenetNotReady(.off))
        // Settings no longer says Ready under a switch that is off.
        let config = BuiltInUsenetStore.configuration(profileScope: scope)
        XCTAssertEqual(config.readiness(hasProviders: true), .off)
        XCTAssertNotEqual(config.readiness(hasProviders: true).message, BuiltInUsenetReadiness.ready.message)
    }

    func testServersThatAreAllTurnedOffAreNotReady() throws {
        let scope = "profile-\(UUID().uuidString)"
        try saveServers([server(enabled: false)])
        try saveConfiguration(enabled: true, indexers: [indexer()], scope: scope)

        XCTAssertFalse(BuiltInUsenetService.hasEnabledProviders(store: store))
        XCTAssertNil(BuiltInUsenetService.session(type: "series", store: store, profileScope: scope))
        XCTAssertEqual(BuiltInUsenetService.notReadyReason(type: "series", store: store, profileScope: scope),
                       .needsProvider)
    }

    func testWithoutBuiltInUsenetSetUpTheAddonMessageStays() throws {
        let scope = "profile-\(UUID().uuidString)"
        try saveServers([server(enabled: true)])

        XCTAssertNil(BuiltInUsenetService.session(type: "movie", store: store, profileScope: scope))
        XCTAssertNil(BuiltInUsenetService.notReadyReason(type: "movie", store: store, profileScope: scope))
        XCTAssertEqual(StreamsRepository.nothingToSearchReason(
            sources: 0, builtInUsenetReady: false, builtInUsenetNotReady: nil, otherwise: .noCompatibleAddons
        ), .noCompatibleAddons)
        // A stream add-on that can answer is a source either way.
        XCTAssertNil(StreamsRepository.nothingToSearchReason(
            sources: 1, builtInUsenetReady: false, builtInUsenetNotReady: .off, otherwise: .noCompatibleAddons
        ))
    }

    func testTypesBuiltInUsenetDoesNotSearchNeverReportIt() throws {
        let scope = "profile-\(UUID().uuidString)"
        try saveServers([server(enabled: true)])
        try saveConfiguration(enabled: false, indexers: [indexer()], scope: scope)
        XCTAssertNil(BuiltInUsenetService.notReadyReason(type: "channel", store: store, profileScope: scope))
    }

    // MARK: - Helpers

    private func server(enabled: Bool) -> UsenetSavedServer {
        UsenetSavedServer(name: "Provider", host: "news.example.com", port: 563, useSSL: true,
                          username: "user", connections: 10, isEnabled: enabled)
    }

    private func indexer() -> UsenetIndexer {
        var indexer = UsenetIndexer()
        indexer.name = "Indexer"
        indexer.apiUrl = "https://indexer.example.com"
        indexer.apiKey = "test"
        return indexer
    }

    private func saveServers(_ servers: [UsenetSavedServer]) throws {
        store.set(try JSONEncoder().encode(servers), forKey: UsenetSettings.serversKey)
    }

    private func saveConfiguration(enabled: Bool, indexers: [UsenetIndexer], scope: String) throws {
        var config = BuiltInUsenetConfiguration()
        config.enabled = enabled
        config.indexers = indexers
        XCTAssertTrue(BuiltInUsenetStore.storage.write(try JSONEncoder().encode(config), scope))
    }
}
