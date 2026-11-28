import Foundation
import XCTest
@testable import NuvioTV

// Fork (Chav1a/NuvioTVOS): the phone page's API (official NuvioTV's UsenetSourcesConfigServer
// behaviour, UsenetSourcesConfigServerTest.kt as the reference) against an in-memory backend.
final class BuiltInUsenetPhoneAPITests: XCTestCase {
    private final class Memory: @unchecked Sendable {
        private let lock = NSLock()
        private var value: BuiltInUsenetConfiguration
        var tested: [UsenetIndexer] = []
        var testResult = true
        init(_ value: BuiltInUsenetConfiguration) { self.value = value }
        var config: BuiltInUsenetConfiguration { lock.lock(); defer { lock.unlock() }; return value }
        func set(_ config: BuiltInUsenetConfiguration) throws {
            try config.validate()
            lock.lock(); value = config.normalized(); lock.unlock()
        }
    }

    private var memory: Memory!

    override func setUp() {
        super.setUp()
        var config = BuiltInUsenetConfiguration()
        config.indexers = [UsenetIndexer(id: "a", name: "Geek", apiUrl: "https://geek.test/?site=1", apiKey: "secret-key-1", apiPath: "/api")]
        memory = Memory(config)
    }

    private var backend: BuiltInUsenetPhoneBackend {
        let memory = memory!
        return BuiltInUsenetPhoneBackend(load: { memory.config }, save: { try memory.set($0) }, test: { indexer in
            memory.tested.append(indexer)
            return memory.testResult
        })
    }

    private func call(_ method: String, _ path: String, _ body: Any? = nil) async throws -> (Int, [String: Any]) {
        let data = try body.map { try JSONSerialization.data(withJSONObject: $0) } ?? Data()
        let reply = await BuiltInUsenetPhoneAPI.handle(method: method, path: path, body: data, backend: backend)
        let object = (try? JSONSerialization.jsonObject(with: reply.body)) as? [String: Any] ?? [:]
        return (reply.status, object)
    }

    func testSourcesNeverSendAPIKeysOrQueries() async throws {
        let (status, body) = try await call("GET", "/api/sources")
        XCTAssertEqual(status, 200)
        let text = String(decoding: try JSONSerialization.data(withJSONObject: body), as: UTF8.self)
        XCTAssertFalse(text.contains("secret-key-1"))
        XCTAssertFalse(text.contains("site=1"))
        let indexer = try XCTUnwrap((body["indexers"] as? [[String: Any]])?.first)
        XCTAssertEqual(indexer["hasKey"] as? Bool, true)
        XCTAssertEqual(indexer["apiUrl"] as? String, "https://geek.test/")
        XCTAssertEqual(indexer["fetchResultsLimit"] as? Int, -1)
        XCTAssertEqual((body["providers"] as? [Any])?.count, 0)
        XCTAssertEqual((body["settings"] as? [String: Any])?["autoIndexerResults"] as? Int, 200)
    }

    func testABlankKeyKeepsTheSavedOneOnlyForTheSameEndpoint() async throws {
        var (status, _) = try await call("POST", "/api/indexers", ["id": "a", "name": "Geek 2", "apiUrl": "https://geek.test/",
                                                                     "apiPath": "/api", "apiKey": "", "priority": 2, "enabled": true])
        XCTAssertEqual(status, 200)
        XCTAssertEqual(memory.config.indexers[0].apiKey, "secret-key-1")
        XCTAssertEqual(memory.config.indexers[0].apiUrl, "https://geek.test/?site=1")
        XCTAssertEqual(memory.config.indexers[0].priority, 2)
        (status, _) = try await call("POST", "/api/indexers", ["id": "a", "name": "Geek", "apiUrl": "https://other.test/",
                                                                 "apiPath": "/api", "apiKey": "", "priority": 1])
        XCTAssertEqual(status, 400)
        XCTAssertEqual(memory.config.indexers[0].apiUrl, "https://geek.test/?site=1")
    }

    func testFetchLimitsFollowTheOfficialEncoding() async throws {
        _ = try await call("POST", "/api/indexers", ["id": "a", "name": "Geek", "apiUrl": "https://geek.test/", "apiPath": "/api",
                                                      "priority": 1, "fetchResultsLimit": 500])
        XCTAssertEqual(memory.config.indexers[0].fetchResultsLimit, 500)
        _ = try await call("POST", "/api/indexers", ["id": "a", "name": "Geek", "apiUrl": "https://geek.test/", "apiPath": "/api", "priority": 1])
        XCTAssertEqual(memory.config.indexers[0].fetchResultsLimit, 500, "missing keeps the choice")
        _ = try await call("POST", "/api/indexers", ["id": "a", "name": "Geek", "apiUrl": "https://geek.test/", "apiPath": "/api",
                                                      "priority": 1, "fetchResultsLimit": -1])
        XCTAssertNil(memory.config.indexers[0].fetchResultsLimit, "-1 uses the global setting")
        _ = try await call("POST", "/api/indexers", ["id": "a", "name": "Geek", "apiUrl": "https://geek.test/", "apiPath": "/api",
                                                      "priority": 1, "fetchResultsLimit": 0])
        XCTAssertEqual(memory.config.indexers[0].fetchResultsLimit, 0, "0 reads every page")
        XCTAssertEqual(memory.config.indexerResults(memory.config.indexers[0]), 0)
    }

    func testAddingTestingDisablingAndDeletingIndexers() async throws {
        var (status, body) = try await call("POST", "/api/indexers", ["name": "Slug", "apiUrl": "https://slug.test", "apiPath": "/api",
                                                                       "apiKey": "k2", "priority": 3, "enabled": false])
        XCTAssertEqual(status, 200)
        let id = try XCTUnwrap(body["id"] as? String)
        XCTAssertEqual(memory.config.indexers.map(\.name), ["Geek", "Slug"])
        XCTAssertFalse(memory.config.indexers[1].enabled)
        memory.testResult = false
        (status, body) = try await call("POST", "/api/indexers/test", ["id": id, "name": "Slug", "apiUrl": "https://slug.test", "apiPath": "/api", "priority": 3])
        XCTAssertEqual(status, 200)
        XCTAssertEqual(body["ok"] as? Bool, false)
        XCTAssertEqual(memory.tested.last?.apiKey, "k2", "the saved key is used for the same endpoint")
        (status, _) = try await call("POST", "/api/indexers", ["name": "", "apiUrl": "not a url", "apiPath": "/api"])
        XCTAssertEqual(status, 400)
        (status, _) = try await call("POST", "/api/indexers/delete", ["id": id])
        XCTAssertEqual(status, 200)
        XCTAssertEqual(memory.config.indexers.map(\.name), ["Geek"])
    }

    func testSearchSettingsSaveAndValidate() async throws {
        var settings = PhoneSearchSettings(of: memory.config)
        settings.enabled = true
        settings.maxSizeGb = 60
        settings.maxResults = 100
        settings.hideDuplicates = true
        settings.indexerFallback = true
        settings.searchUserAgent = "MyAgent/1.0"
        let body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings))
        var (status, _) = try await call("POST", "/api/settings", body)
        XCTAssertEqual(status, 200)
        XCTAssertTrue(memory.config.enabled)
        XCTAssertEqual(memory.config.maxSizeGb, 60)
        XCTAssertEqual(memory.config.indexerResults, 200)
        XCTAssertEqual(memory.config.searchAgent, "MyAgent/1.0")
        settings.searchUserAgent = "bad\nagent"
        (status, _) = try await call("POST", "/api/settings", try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)))
        XCTAssertEqual(status, 400)
        XCTAssertEqual(memory.config.searchUserAgent, "MyAgent/1.0")
    }

    func testRankingListsTheOfficialPresetsAndSavesValidSettings() async throws {
        var (status, body) = try await call("GET", "/api/ranking")
        XCTAssertEqual(status, 200)
        let presets = try XCTUnwrap(body["presets"] as? [[String: Any]])
        XCTAssertEqual(presets.map { $0["id"] as? String }, ["ORIGINAL", "BALANCED", "BEST_QUALITY", "SMALLER_FILES", "HD_SDR"])
        XCTAssertEqual((body["profile"] as? [String: Any])?["name"] as? String, "Current sorting")
        XCTAssertEqual((body["languages"] as? [[String: Any]])?.first?["code"] as? String, "")
        (status, _) = try await call("POST", "/api/ranking", ["preset": "CUSTOM"])
        XCTAssertEqual(status, 400, "a custom preset needs its profile")
        (status, _) = try await call("POST", "/api/ranking", ["preset": "BEST_QUALITY", "preferredLanguage": "nl"])
        XCTAssertEqual(status, 200)
        XCTAssertEqual(memory.config.ranking.preset, .BEST_QUALITY)
        XCTAssertEqual(memory.config.ranking.profile()?.preferredLanguages, ["nl"])
    }

    func testPreviewRanksSamplesWithTheTVsEngine() async throws {
        let (status, body) = try await call("POST", "/api/ranking/preview", [
            "settings": ["preset": "BEST_QUALITY"], "mediaType": "movie",
            "samples": [["title": "Movie.2025.2160p.WEB-DL.DDP.HDR-FLUX", "sizeGb": 16, "ageDays": 20],
                        ["title": "Movie.2025.1080p.BluRay.REMUX-CiNEPHiLES", "sizeGb": 18, "ageDays": 90],
                        ["title": "Movie.2025.2160p.UHD.BluRay.REMUX.HDR.TrueHD.Atmos-FraMeSToR", "sizeGb": 65, "ageDays": 120, "indexer": "Geek"]]])
        XCTAssertEqual(status, 200)
        let results = try XCTUnwrap(body["results"] as? [[String: Any]])
        XCTAssertEqual(results.map { $0["title"] as? String }, ["Movie.2025.2160p.UHD.BluRay.REMUX.HDR.TrueHD.Atmos-FraMeSToR",
                                                               "Movie.2025.1080p.BluRay.REMUX-CiNEPHiLES", "Movie.2025.2160p.WEB-DL.DDP.HDR-FLUX"])
        XCTAssertEqual(results[0]["tier"] as? String, "4K remux")
        XCTAssertTrue((results[0]["matches"] as? [String])?.contains("Remux • leading groups") == true)
        XCTAssertEqual((body["excluded"] as? [Any])?.count, 0)
        let bad = try await call("POST", "/api/ranking/preview", ["settings": ["preset": "BALANCED"], "samples": []])
        XCTAssertEqual(bad.0, 400)
    }

    /// The official page imports a file by previewing it as a custom profile: the TV fills in what
    /// Android's export left out (kotlinx omits defaults) and returns the normalized profile.
    func testImportingAnAndroidProfileNormalizesItThroughPreview() async throws {
        let profile: [String: Any] = ["name": "Living room", "tiers": [["name": "4K remux", "resolutions": [2160], "qualities": ["REMUX"]]],
                                      "rules": [["name": "FLUX", "score": 250, "conditions": [["field": "GROUP", "operator": "IS", "value": "FLUX"]]]]]
        let (status, body) = try await call("POST", "/api/ranking/preview", ["settings": ["preset": "CUSTOM", "custom": profile],
                                                                             "samples": [["title": "Validation sample"]]])
        XCTAssertEqual(status, 200)
        let normalized = try XCTUnwrap(body["profile"] as? [String: Any])
        XCTAssertEqual(normalized["topPerBucket"] as? Int, 3)
        XCTAssertEqual((normalized["sort"] as? [[String: Any]])?.count, 5)
        XCTAssertEqual(((normalized["rules"] as? [[String: Any]])?.first)?["enabled"] as? Bool, true)
        let saved = try await call("POST", "/api/ranking", ["preset": "CUSTOM", "custom": normalized])
        XCTAssertEqual(saved.0, 200)
        XCTAssertEqual(memory.config.ranking.custom?.name, "Living room")
    }

    func testOriginalProfileMirrorsThePlainSort() {
        XCTAssertEqual(BuiltInUsenetPhoneAPI.original(.SMALLEST).sort.map(\.key), [.SIZE, .INDEXER, .RESOLUTION])
        XCTAssertEqual(BuiltInUsenetPhoneAPI.original(.SMALLEST).sort.first?.descending, false)
        XCTAssertEqual(BuiltInUsenetPhoneAPI.original(.QUALITY).topPerBucket, 0)
    }

    func testRequestsAreParsedAndKeysComparedExactly() throws {
        let raw = "POST /api/sources?x=1 HTTP/1.1\r\nHost: tv\r\nX-Setup-Token: abc\r\nContent-Length: 2\r\n\r\n{}"
        let request = try XCTUnwrap(BuiltInUsenetPhonePage.parse(Data(raw.utf8)))
        XCTAssertEqual(request.path, "/api/sources")
        XCTAssertEqual(request.headers["x-setup-token"], "abc")
        XCTAssertEqual(request.body, Data("{}".utf8))
        XCTAssertNil(BuiltInUsenetPhonePage.parse(Data("GET / HTTP/1.1\r\nContent-Length: 5\r\n\r\nab".utf8)), "waits for the body")
        XCTAssertTrue(BuiltInUsenetPhonePage.constantTimeEqual("k3y", "k3y"))
        XCTAssertFalse(BuiltInUsenetPhonePage.constantTimeEqual("k3y", "k3z"))
        XCTAssertFalse(BuiltInUsenetPhonePage.constantTimeEqual("k3y", "k3yy"))
    }

    func testThePageIsTheOfficialOneWithoutProviders() {
        let page = BuiltInUsenetPhonePageHTML.page
        XCTAssertTrue(page.contains("x-setup-token"))
        XCTAssertTrue(page.contains("id=\"panel-ranking\""))
        XCTAssertTrue(page.contains("/api/ranking/preview"))
        XCTAssertFalse(page.contains("providerForm"))
        XCTAssertFalse(page.contains("/api/providers"))
    }

    func testOlderSavedConfigurationsStillDecode() throws {
        let json = #"{"enabled":true,"indexers":[{"id":"x","name":"Old","apiUrl":"https://old.test/api","apiKey":"k"}],"maxResults":100}"#
        let config = try JSONDecoder().decode(BuiltInUsenetConfiguration.self, from: Data(json.utf8))
        XCTAssertEqual(config.searchUserAgent, "")
        XCTAssertEqual(config.searchAgent, BuiltInUsenetService.userAgent)
        XCTAssertEqual(config.indexers[0].endpoint, "https://old.test/api")
        XCTAssertEqual(config.maxResults, 100)
        XCTAssertTrue(config.excludeLowQuality)
    }

    func testEachProfileKeepsItsOwnConfiguration() throws {
        // The test runner's simulator can't write to Keychain; the store's per-profile scoping is
        // tested against memory instead (the app keeps Storage.keychain).
        final class Box: @unchecked Sendable { var items: [String: Data] = [:] }
        let box = Box()
        let saved = BuiltInUsenetStore.storage
        BuiltInUsenetStore.storage = BuiltInUsenetStore.Storage(read: { box.items[$0] }, write: { box.items[$1] = $0; return true },
                                                                delete: { box.items[$0] = nil })
        defer { BuiltInUsenetStore.storage = saved }
        let first = "test-\(UUID().uuidString)", second = "test-\(UUID().uuidString)"
        var a = BuiltInUsenetConfiguration()
        a.maxSizeGb = 40
        var b = BuiltInUsenetConfiguration()
        b.maxSizeGb = 8
        try BuiltInUsenetStore.save(a, profileScope: first)
        try BuiltInUsenetStore.save(b, profileScope: second)
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: first).maxSizeGb, 40)
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: second).maxSizeGb, 8)
        XCTAssertEqual(box.items.count, 2, "one item per profile")
        BuiltInUsenetStore.removeProfile(first)
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: first).maxSizeGb, 0, "a removed profile starts fresh")
        XCTAssertEqual(BuiltInUsenetStore.configuration(profileScope: second).maxSizeGb, 8)
    }
}
