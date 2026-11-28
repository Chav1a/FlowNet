import CryptoKit
import Foundation

// Fork addition (Chav1a/NuvioTVOS): the Newznab client of official NuvioTV's
// BuiltInUsenetService.kt (`NewznabClient`) and NewznabIndexerState.kt. Capabilities and limit
// cooldowns persist per indexer, keyed by a hash of the endpoint and key, so no secret is stored.

/// Requests to an indexer are paused until [until] because it reported a limit.
struct IndexerCooldownError: Error { let until: Int64 }
/// The indexer answered with an HTTP error status and no Newznab error that says more.
struct IndexerHTTPError: Error { let code: Int }
/// The indexer could not be reached. Never carries the URL: it holds the key.
struct IndexerUnreachableError: Error {}

/// True when the indexer refused the search itself (Newznab 200-203, or an HTTP 4xx).
func isSearchRejection(_ error: Error) -> Bool {
    if error is NewznabUnsupportedSearchError { return true }
    if let http = error as? IndexerHTTPError { return (400...499).contains(http.code) && ![401, 403, 408, 429].contains(http.code) }
    return false
}

/// Why the last request to an indexer failed. Categories only: raw errors could echo keys.
enum IndexerProblem: String, Codable, Sendable { case AUTH, UNREACHABLE, RESPONSE }

/// What settings show for an indexer.
struct IndexerStatus: Equatable, Sendable {
    var pausedUntil: Int64 = 0
    var problem: IndexerProblem? = nil
    var apiHitsLeft: Int? = nil
    var grabsLeft: Int? = nil
    var leftAt: Int64 = 0
}

struct NewznabIndexerState: Codable, Sendable {
    var caps: NewznabCapabilities? = nil
    var capsFetchedAt: Int64 = 0
    var blockedUntil: Int64 = 0
    var touchedAt: Int64 = 0
    var problem: IndexerProblem? = nil
    var apiHitsLeft: Int? = nil
    var grabsLeft: Int? = nil
    var leftAt: Int64 = 0
}

extension UsenetIndexer {
    /// A hash of its endpoint and key, so no secret is stored and an edited indexer starts fresh.
    var stateKey: String {
        SHA256.hash(data: Data("\(endpoint)\n\(apiKey)".utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

actor NewznabClient {
    static let shared = NewznabClient()

    /// The User-Agent of this search's requests, from the configuration its caller captured when it
    /// started (upstream's rule: never re-read the active profile after an `await`). Child tasks
    /// inherit it.
    @TaskLocal static var agent: String = BuiltInUsenetService.userAgent

    private static let maxXMLBytes = 4 * 1024 * 1024
    private static let capsTTL: Int64 = 7 * 24 * 3600 * 1000
    private static let throttleMs: Int64 = 60_000
    private static let maxThrottleMs: Int64 = 15 * 60_000
    private static let quotaMs: Int64 = 30 * 60_000
    private static let exhaustedMs: Int64 = 15 * 60_000
    private static let seasonTTL: Int64 = 2 * 3600_000
    private static let maxSeasons = 50
    private static let leftTTL: Int64 = 24 * 3600_000
    private static let retention: Int64 = 30 * 24 * 3600 * 1000
    private static let maxEntries = 100
    private static let apiLeftHeaders = ["X-RateLimit-Daily-Remaining", "x-api-remaining"]
    private static let grabsLeftHeaders = ["X-DNZBLimit-Daily-Remaining", "x-grab-remaining"]
    static let stateDefaultsKey = "nuvio.tv.fork.builtinUsenet.indexerState"

    private let defaults: UserDefaults
    private let session: URLSession
    private let now: @Sendable () -> Int64
    private var states: [String: NewznabIndexerState]
    /// Memory only: release URLs carry the API key.
    private var seasons: [String: (at: Int64, releases: [BuiltInUsenetRelease])] = [:]
    private var seasonOrder: [String] = []

    init(defaults: UserDefaults = .standard, session: URLSession? = nil, now: @escaping @Sendable () -> Int64 = BuiltInClock.nowMs) {
        self.defaults = defaults
        self.now = now
        if let session {
            self.session = session
        } else {
            // API keys are in query strings: no URL cache, cookies or shared logging.
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 20
            configuration.timeoutIntervalForResource = 25
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            configuration.urlCache = nil
            configuration.httpCookieStorage = nil
            self.session = URLSession(configuration: configuration)
        }
        states = (defaults.data(forKey: Self.stateDefaultsKey))
            .flatMap { try? JSONDecoder().decode([String: NewznabIndexerState].self, from: $0) } ?? [:]
    }

    // MARK: State

    private func state(_ indexer: UsenetIndexer) -> NewznabIndexerState? { states[indexer.stateKey] }

    private func update(_ indexer: UsenetIndexer, _ change: (inout NewznabIndexerState) -> Void) {
        let key = indexer.stateKey
        var value = states[key] ?? NewznabIndexerState()
        change(&value)
        value.touchedAt = now()
        states[key] = value
        let current = now()
        // Deleted or edited indexers stop being touched; forget them and bound the size.
        states = states.filter { current - $0.value.touchedAt <= Self.retention }
        while states.count > Self.maxEntries, let oldest = states.min(by: { $0.value.touchedAt < $1.value.touchedAt })?.key {
            states.removeValue(forKey: oldest)
        }
        defaults.set(try? JSONEncoder().encode(states), forKey: Self.stateDefaultsKey)
    }

    func status(_ indexer: UsenetIndexer) -> IndexerStatus {
        let state = self.state(indexer)
        let fresh = state.map { now() - $0.leftAt < Self.leftTTL } ?? false
        return IndexerStatus(pausedUntil: state?.blockedUntil ?? 0, problem: state?.problem,
                             apiHitsLeft: fresh ? state?.apiHitsLeft : nil, grabsLeft: fresh ? state?.grabsLeft : nil,
                             leftAt: fresh ? state?.leftAt ?? 0 : 0)
    }

    /// Lifts a limit pause by hand (Settings).
    func resume(_ indexer: UsenetIndexer) {
        update(indexer) { $0.blockedUntil = 0 }
    }

    // MARK: Requests

    /// Caps cost an API hit on most indexers and rarely change; [live] skips the cache and any cooldown.
    func capabilities(_ indexer: UsenetIndexer, live: Bool = false) async throws -> NewznabCapabilities {
        let cached = state(indexer).flatMap { state in state.caps.map { (caps: $0, at: state.capsFetchedAt) } }
        if !live, let cached, now() - cached.at < Self.capsTTL { return cached.caps }
        guard let url = NewznabProtocol.apiURL(indexer, action: "caps")?.url else { throw NewznabResponseError() }
        let caps: NewznabCapabilities
        do {
            caps = try await request(indexer, url, ignoreCooldown: live, parse: NewznabProtocol.capabilities)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // An expired copy still describes the indexer better than failing the search.
            if !live, let cached { return cached.caps }
            throw error
        }
        update(indexer) {
            $0.caps = caps
            $0.capsFetchedAt = now()
        }
        return caps
    }

    /// Checks the endpoint and the API key with live requests.
    func verify(_ indexer: UsenetIndexer) async throws {
        _ = try await capabilities(indexer, live: true)
        guard var latest = NewznabProtocol.apiURL(indexer, action: "search") else { throw NewznabResponseError() }
        latest.setQuery("limit", "1")
        guard let url = latest.url else { throw NewznabResponseError() }
        try await request(indexer, url, ignoreCooldown: true, parse: NewznabProtocol.requireSearchAnswer)
    }

    /// Reads up to [results] items of each search, or every page when zero. An episode is searched
    /// on its own; the season search, alongside it, adds the season packs.
    func search(_ indexer: UsenetIndexer, _ request: UsenetSearchRequest, _ caps: NewznabCapabilities,
                results: Int = BuiltInUsenetConfiguration.defaultIndexerResults) async throws -> [BuiltInUsenetRelease] {
        async let seasonResult = seasonSearch(indexer, request, caps, results)
        guard let url = NewznabProtocol.searchURL(indexer, request, caps) else { return try await seasonResult.get() }
        let episode: [BuiltInUsenetRelease]
        do {
            let idSearch = NewznabProtocol.isIdSearch(url)
            episode = try await pages(indexer, url, request, caps, results).filter { NewznabProtocol.matches($0, request, idSearch: idSearch) }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // When the season answered, a failed or paused episode search still shows its releases.
            if case .success(let season) = await seasonResult, !season.isEmpty { return season }
            throw error
        }
        let season = (try? await seasonResult.get()) ?? []
        var seen = Set<String>()
        return (episode + season).filter { seen.insert($0.nzbUrl).inserted }
    }

    private func seasonSearch(_ indexer: UsenetIndexer, _ request: UsenetSearchRequest, _ caps: NewznabCapabilities,
                              _ results: Int) async -> Result<[BuiltInUsenetRelease], Error> {
        do {
            let found = try await seasonReleases(indexer, request, caps, results) ?? []
            return .success(found.filter { NewznabProtocol.matches($0, request, idSearch: true, requireNumbering: true) })
        } catch {
            return .failure(error)
        }
    }

    private func seasonReleases(_ indexer: UsenetIndexer, _ request: UsenetSearchRequest, _ caps: NewznabCapabilities,
                                _ results: Int) async throws -> [BuiltInUsenetRelease]? {
        guard let url = NewznabProtocol.searchURL(indexer, request, caps, wholeSeason: true) else { return nil }
        let key = "\(url.absoluteString)#\(results)"
        if let cached = seasons[key], now() - cached.at < Self.seasonTTL {
            return cached.releases.map { $0.with(indexerId: indexer.id, indexerName: indexer.name) }
        }
        let releases: [BuiltInUsenetRelease]
        do {
            releases = try await pages(indexer, url, request, caps, results, wholeSeason: true)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // Some indexers reject season-only searches; remember it so each episode does not retry.
            guard isSearchRejection(error) else { throw error }
            releases = []
        }
        seasons[key] = (now(), releases)
        seasonOrder.removeAll { $0 == key }
        seasonOrder.append(key)
        while seasonOrder.count > Self.maxSeasons { seasons.removeValue(forKey: seasonOrder.removeFirst()) }
        return releases
    }

    /// Bounds fetching to [results] items, or reads every page when zero; never downloads NZBs.
    private func pages(_ indexer: UsenetIndexer, _ url: URL, _ request: UsenetSearchRequest, _ caps: NewznabCapabilities,
                       _ results: Int, wholeSeason: Bool = false) async throws -> [BuiltInUsenetRelease] {
        let limit = min(max(caps.limit, 1), 100)
        var releases: [BuiltInUsenetRelease] = []
        var seenUrls = Set<String>()
        var seenPages = Set<String>()
        var offset = 0
        while results == 0 || offset < results {
            try Task.checkCancellation()
            let pageSize = results == 0 ? limit : min(limit, results - offset)
            let base = offset == 0 ? url : NewznabProtocol.searchURL(indexer, request, caps, offset: offset, wholeSeason: wholeSeason)
            guard let base, var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { break }
            components.setQuery("limit", String(pageSize))
            guard let next = components.url else { break }
            let answer: (NewznabPage, String)
            do {
                answer = try await self.request(indexer, next) { xml in
                    (try NewznabProtocol.releases(xml, indexer: indexer),
                     SHA256.hash(data: Data(xml.utf8)).map { String(format: "%02x", $0) }.joined())
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // A failed first page is still an error; later failures retain the pages already read.
                if offset == 0 { throw error } else { break }
            }
            let (page, fingerprint) = answer
            if page.items == 0 || !seenPages.insert(fingerprint).inserted { break }
            let fresh = page.releases.filter { seenUrls.insert($0.nzbUrl).inserted }
            // Some indexers ignore offsets or cycle through the same pages with changing metadata.
            if !page.releases.isEmpty && fresh.isEmpty { break }
            releases += results == 0 ? fresh : Array(fresh.prefix(pageSize))
            if offset > Int.max - pageSize { break }
            offset += pageSize
            if let total = page.total { if offset >= total { break } } else if page.items < pageSize { break }
        }
        return releases
    }

    /// Skips indexers in a cooldown without a request, and opens one when an indexer throttles us or
    /// reports a spent quota, so later searches do not spend requests that can only fail.
    @discardableResult
    private func request<T>(_ indexer: UsenetIndexer, _ url: URL, ignoreCooldown: Bool = false,
                            parse: (String) throws -> T) async throws -> T {
        let blockedUntil = state(indexer)?.blockedUntil ?? 0
        if !ignoreCooldown && blockedUntil > now() { throw IndexerCooldownError(until: blockedUntil) }
        var request = URLRequest(url: url)
        request.setValue(Self.agent, forHTTPHeaderField: "User-Agent")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        let data: Data
        let http: HTTPURLResponse
        do {
            let (body, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else { throw NewznabResponseError() }
            guard body.count <= Self.maxXMLBytes else { throw NewznabResponseError() }
            data = body
            http = response
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is NewznabResponseError {
            note(indexer, .RESPONSE)
            throw NewznabResponseError()
        } catch {
            note(indexer, .UNREACHABLE)
            throw IndexerUnreachableError()
        }
        let retryAfter = Self.retryAfterMs(http.value(forHTTPHeaderField: "Retry-After"), now: now())
        if http.statusCode == 429 {
            throw cooldown(indexer, min(retryAfter ?? Self.throttleMs, Self.maxThrottleMs))
        }
        let body = String(decoding: data, as: UTF8.self)
        do {
            if !(200...299).contains(http.statusCode) {
                try NewznabProtocol.throwIfKnownError(body)
                if http.statusCode == 401 || http.statusCode == 403 { throw NewznabAuthError() }
                throw IndexerHTTPError(code: http.statusCode)
            }
            let value = try parse(body)
            let apiHitsLeft = Self.left(http, Self.apiLeftHeaders)
            let grabsLeft = Self.left(http, Self.grabsLeftHeaders)
            // Indexers announce a spent daily quota before they start refusing requests.
            if apiHitsLeft == 0 || grabsLeft == 0 { _ = cooldown(indexer, Self.exhaustedMs) }
            if apiHitsLeft != nil || grabsLeft != nil {
                update(indexer) {
                    $0.problem = nil
                    $0.apiHitsLeft = apiHitsLeft
                    $0.grabsLeft = grabsLeft
                    $0.leftAt = now()
                }
            } else {
                note(indexer, nil)
            }
            return value
        } catch is NewznabQuotaError {
            throw cooldown(indexer, retryAfter ?? Self.quotaMs)
        } catch let error as NewznabAuthError {
            note(indexer, .AUTH)
            throw error
        } catch let error as NewznabUnsupportedSearchError {
            note(indexer, .RESPONSE)
            throw error
        } catch let error as IndexerHTTPError {
            note(indexer, .RESPONSE)
            throw error
        } catch {
            note(indexer, .RESPONSE)
            throw NewznabResponseError()
        }
    }

    /// Most requests succeed: only a changed outcome is written.
    private func note(_ indexer: UsenetIndexer, _ problem: IndexerProblem?) {
        if state(indexer)?.problem != problem { update(indexer) { $0.problem = problem } }
    }

    /// Extends, never shortens, the cooldown: concurrent refusals must not undercut each other.
    private func cooldown(_ indexer: UsenetIndexer, _ duration: Int64) -> IndexerCooldownError {
        let until = now() + duration
        update(indexer) { $0.blockedUntil = max($0.blockedUntil, until) }
        return IndexerCooldownError(until: state(indexer)?.blockedUntil ?? until)
    }

    private static func left(_ response: HTTPURLResponse, _ names: [String]) -> Int? {
        for name in names {
            if let value = response.value(forHTTPHeaderField: name)?.trimmingCharacters(in: .whitespaces), let number = Int(value) {
                return max(0, number)
            }
        }
        return nil
    }

    static func retryAfterMs(_ value: String?, now: Int64) -> Int64? {
        guard let text = value?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        if let seconds = Int64(text) { return seconds > 0 ? seconds * 1000 : nil }
        guard let date = NewznabProtocol.parseDate(text) else { return nil }
        let delta = date - now
        return delta > 0 ? delta : nil
    }
}
