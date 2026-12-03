import Foundation
import OSLog

/// MDBList rating enrichment ported from the Android TV client. Each provider
/// is requested independently so one unavailable rating source does not hide
/// the others.
enum MdbListDetailsService {
    static let providerIMDb = "imdb"
    static let providerTMDB = "tmdb"
    static let providerTomatoes = "tomatoes"
    static let providerMetacritic = "metacritic"
    static let providerTrakt = "trakt"
    static let providerLetterboxd = "letterboxd"
    static let providerAudience = "audience"
    static let providerMyAnimeList = "myanimelist"
    static let providerTVDB = "tvdb"

    static let providerPriorityOrder = [
        providerIMDb,
        providerTMDB,
        providerTomatoes,
        providerMetacritic,
        providerTrakt,
        providerLetterboxd,
        providerAudience,
        providerMyAnimeList,
        providerTVDB
    ]

    static func apiProvider(for provider: String) -> String {
        switch provider {
        case providerMyAnimeList:
            return "mal"
        default:
            return provider
        }
    }

    private static let providerSettings: [String: String] = [
        providerIMDb: SettingsKey.mdbListUseImdb,
        providerTMDB: SettingsKey.mdbListUseTmdb,
        providerTomatoes: SettingsKey.mdbListUseTomatoes,
        providerMetacritic: SettingsKey.mdbListUseMetacritic,
        providerTrakt: SettingsKey.mdbListUseTrakt,
        providerLetterboxd: SettingsKey.mdbListUseLetterboxd,
        providerAudience: SettingsKey.mdbListUseAudience,
        providerMyAnimeList: SettingsKey.mdbListUseMyAnimeList,
        providerTVDB: SettingsKey.mdbListUseTvdb
    ]

    /// The title response: every provider's rating in one list.
    private struct TitleResponse: Decodable {
        let ratings: [TitleRating]?
        let error: String?

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            ratings = try? container.decodeIfPresent([TitleRating].self, forKey: .ratings)
            error = try? container.decodeIfPresent(String.self, forKey: .error)
        }

        private enum CodingKeys: String, CodingKey { case ratings, error }
    }

    private struct TitleRating: Decodable {
        let source: String?
        let value: Double?
        let score: Double?

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            source = try? container.decodeIfPresent(String.self, forKey: .source)
            value = try? container.decodeIfPresent(Double.self, forKey: .value)
            score = try? container.decodeIfPresent(Double.self, forKey: .score)
        }

        private enum CodingKeys: String, CodingKey { case source, value, score }
    }

    /// Our provider for a source name in MDBList's title response.
    static func provider(forSource source: String) -> String? {
        switch source.lowercased() {
        case "imdb": return providerIMDb
        case "tmdb": return providerTMDB
        case "tomatoes": return providerTomatoes
        case "popcorn", "audience", "tomatoesaudience": return providerAudience
        case "metacritic": return providerMetacritic
        case "trakt": return providerTrakt
        case "letterboxd": return providerLetterboxd
        case "myanimelist", "mal": return providerMyAnimeList
        case "tvdb": return providerTVDB
        default: return nil
        }
    }

    /// The scale each provider's badge expects: IMDb and MAL out of 10,
    /// Letterboxd out of 5, the rest out of 100 (as NuvioTV on Android).
    static func maximumValue(for provider: String) -> Double {
        switch provider {
        case providerIMDb, providerMyAnimeList: return 10
        case providerLetterboxd: return 5
        default: return 100
        }
    }

    private struct BatchRequest: Encodable {
        let ids: [String]
    }

    private struct BatchItemIDs: Decodable {
        let imdb: String?

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            imdb = try? container.decodeIfPresent(String.self, forKey: .imdb)
        }

        private enum CodingKeys: String, CodingKey { case imdb }
    }

    private struct BatchItemResponse: Decodable {
        let ratings: [TitleRating]?
        let error: String?
        let imdbIdSnake: String?
        let imdbIdFlat: String?
        let ids: BatchItemIDs?

        var resolvedImdbID: String? {
            for candidate in [imdbIdSnake, imdbIdFlat, ids?.imdb] {
                if let match = MdbListDetailsService.extractImdbID(fromRaw: candidate) {
                    return match
                }
            }
            return nil
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            ratings = try? container.decodeIfPresent([TitleRating].self, forKey: .ratings)
            error = try? container.decodeIfPresent(String.self, forKey: .error)
            imdbIdSnake = try? container.decodeIfPresent(String.self, forKey: .imdbIdSnake)
            imdbIdFlat = try? container.decodeIfPresent(String.self, forKey: .imdbIdFlat)
            ids = try? container.decodeIfPresent(BatchItemIDs.self, forKey: .ids)
        }

        private enum CodingKeys: String, CodingKey {
            case ratings, error, ids
            case imdbIdSnake = "imdb_id"
            case imdbIdFlat = "imdbid"
        }
    }

    /// What one title request came back with.
    enum TitleResult: Equatable, Sendable {
        /// Every rating MDBList has for the title, by provider.
        case ratings([String: Double])
        /// MDBList doesn't know the title.
        case notFound
        /// The API key's daily request limit is used up.
        case limitReached
        /// A network or server error: try again later.
        case failed
    }

    /// What a batch POST request (`/{provider}/{mediaType}/`) came back with.
    enum BatchResult: Equatable, Sendable {
        /// Ratings keyed by canonical `tt...` IMDb ID.
        case items([String: [String: Double]])
        /// The API key's daily request limit is used up.
        case limitReached
        /// A network or server error: try again later.
        case failed
    }

    private static func mappedRatings(from rawRatings: [TitleRating]) -> [String: Double] {
        var values: [String: Double] = [:]
        for rating in rawRatings {
            guard let source = rating.source, let mapped = Self.provider(forSource: source),
                  values[mapped] == nil else { continue }
            var candidate = rating.value
            if mapped == providerLetterboxd, let score = rating.score { candidate = score / 20 }
            guard let value = candidate, value.isFinite, value > 0,
                  value <= maximumValue(for: mapped) else { continue }
            values[mapped] = value
        }
        return values
    }

    private static func bodyIndicatesRateLimit(status: Int, data: Data, errorMessage: String?) -> Bool {
        if status == 429 || errorMessage?.lowercased().contains("limit") == true {
            return true
        }
        guard status != 200 else { return false }
        let body = String(data: data.prefix(512), encoding: .utf8)?.lowercased() ?? ""
        return body.contains("limit")
    }

    /// Reads a title response. Unknown sources, missing values and values
    /// off their provider's scale are left out; zero means "no rating".
    static func titleResult(status: Int, data: Data) -> TitleResult {
        let response = try? JSONDecoder().decode(TitleResponse.self, from: data)
        let error = response?.error?.lowercased()
        if bodyIndicatesRateLimit(status: status, data: data, errorMessage: error) {
            return .limitReached
        }
        guard status == 200 else {
            return status == 404 ? .notFound : .failed
        }
        guard let response else { return .failed }
        if let error { return error.contains("not found") ? .notFound : .failed }
        return .ratings(mappedRatings(from: response.ratings ?? []))
    }

    /// Reads a batch POST response (`POST /imdb/{mediaType}/?apikey=...`).
    static func batchResult(status: Int, data: Data) -> BatchResult {
        if status == 429 { return .limitReached }
        if status != 200 {
            let error = (try? JSONDecoder().decode(TitleResponse.self, from: data))?.error
            return bodyIndicatesRateLimit(status: status, data: data, errorMessage: error) ? .limitReached : .failed
        }
        guard let decodedItems = try? JSONDecoder().decode([BatchItemResponse].self, from: data) else {
            let error = (try? JSONDecoder().decode(TitleResponse.self, from: data))?.error
            if error?.lowercased().contains("limit") == true { return .limitReached }
            return .failed
        }
        var mapped: [String: [String: Double]] = [:]
        mapped.reserveCapacity(decodedItems.count)
        for item in decodedItems {
            if let error = item.error?.lowercased() {
                if error.contains("limit") { return .limitReached }
                if error.contains("not found") { continue }
                return .failed
            }
            guard let imdbID = item.resolvedImdbID else { continue }
            mapped[imdbID] = mappedRatings(from: item.ratings ?? [])
        }
        return .items(mapped)
    }

    /// One request for every rating of a title (the per-provider endpoint
    /// cost up to nine requests per title against the daily limit).
    /// An empty `apiKey` asks with the connected MDBList account instead, as
    /// the desktop app does: a key overrides the account when both exist.
    static func requestTitleRatings(
        imdbID: String, mediaType: String, apiKey: String, auth: MdbListAuthService? = nil
    ) async -> TitleResult {
        guard !apiKey.isEmpty else {
            guard let service = auth, service.hasOAuthAuthorization(),
                  let response = try? await service.authorizedRequest(
                    path: "/imdb/\(mediaType)/\(imdbID)",
                    method: .get
                  ) else {
                return .failed
            }
            return titleResult(status: response.statusCode, data: response.data)
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.mdblist.com"
        components.path = "/imdb/\(mediaType)/\(imdbID)"
        components.queryItems = [URLQueryItem(name: "apikey", value: apiKey)]
        guard let url = components.url else { return .failed }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            return titleResult(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
        } catch {
            return .failed
        }
    }

    /// Batch POST request (`POST /imdb/{mediaType}/`) fetching up to 200 titles
    /// in a single HTTP request (matching Android TV's MdbListRatingsClient).
    static func requestBatchRatings(imdbIDs: [String], mediaType: String, apiKey: String) async -> BatchResult {
        guard !imdbIDs.isEmpty else { return .items([:]) }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.mdblist.com"
        components.path = "/imdb/\(mediaType)/"
        components.queryItems = [URLQueryItem(name: "apikey", value: apiKey)]
        guard let url = components.url,
              let body = try? JSONEncoder().encode(BatchRequest(ids: imdbIDs)) else { return .failed }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = body
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            return batchResult(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
        } catch {
            return .failed
        }
    }

    /// Prefetches MDBList ratings for multiple catalog items via batch POST requests
    /// without calling per-title Stremio rating add-ons.
    static func prefetchBatchRatings(for metas: [NuvioMeta], defaults: UserDefaults = ProfileSettings.current) async {
        guard defaults.bool(forKey: SettingsKey.mdbListEnabled),
              let apiKey = ProviderCredentialStore.string(forKey: SettingsKey.mdbListApiKey, in: defaults)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !apiKey.isEmpty else {
            return
        }
        let hasEnabledProvider = providerPriorityOrder.contains { provider in
            guard let key = providerSettings[provider] else { return false }
            return defaults.object(forKey: key) == nil || defaults.bool(forKey: key)
        }
        guard hasEnabledProvider else { return }

        var seen = Set<String>()
        var targets: [(imdbID: String, mediaType: String)] = []
        targets.reserveCapacity(metas.count)
        for meta in metas {
            guard let imdbID = extractImdbID(from: meta) else { continue }
            let mediaType = meta.isSeries ? "show" : "movie"
            let dedupeKey = "\(mediaType):\(imdbID)"
            if seen.insert(dedupeKey).inserted {
                targets.append((imdbID, mediaType))
            }
        }
        guard !targets.isEmpty else { return }
        await MdbListRatingsStore.shared.prefetchBatch(titles: targets, apiKey: apiKey)
    }

    /// MDBList's ratings; with MyAnimeList on, the MAL score straight from MAL instead of
    /// MDBList's copy (MDBList's stays when MAL has none to give).
    static func fetchRatings(for meta: NuvioMeta) async -> [NuvioExternalRating] {
        let defaults = ProfileSettings.current
        let profileScope = ProfileSettings.knownCredentialScope(for: defaults)
        let malKey = providerSettings[providerMyAnimeList] ?? ""
        let showsMAL = defaults.object(forKey: malKey) == nil || defaults.bool(forKey: malKey)
        async let ownMAL = ownMALScore(for: meta, shows: showsMAL)
        var ratings = await mdbListRatings(for: meta, defaults: defaults, profileScope: profileScope)
        guard let mal = await ownMAL else { return ratings }
        ratings.removeAll { $0.source == providerMyAnimeList }
        ratings.append(mal)
        return ratings.sorted {
            (providerPriorityOrder.firstIndex(of: $0.source) ?? Int.max) < (providerPriorityOrder.firstIndex(of: $1.source) ?? Int.max)
        }
    }

    private static func ownMALScore(for meta: NuvioMeta, shows: Bool) async -> NuvioExternalRating? {
        guard shows else { return nil }
        return await MALCatalogs.seriesScore(for: meta)
    }

    private static func mdbListRatings(
        for meta: NuvioMeta, defaults: UserDefaults, profileScope: String?
    ) async -> [NuvioExternalRating] {
        guard let profileScope else { return [] }
        let apiKey = ProviderCredentialStore.string(forKey: SettingsKey.mdbListApiKey, in: defaults)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard defaults.bool(forKey: SettingsKey.mdbListEnabled),
              !apiKey.isEmpty || MdbListRuntimeSession.isAuthenticated(in: defaults, profileScope: profileScope) else {
            return []
        }

        let providers = providerPriorityOrder.filter { provider in
            guard let key = providerSettings[provider] else { return false }
            return defaults.object(forKey: key) == nil || defaults.bool(forKey: key)
        }
        guard !providers.isEmpty, let imdbID = extractImdbID(from: meta) else {
            return []
        }

        let mediaType = meta.isSeries ? "show" : "movie"
        // Rating badges are optional enrichment: a failed request leaves the
        // rest of the page usable and simply shows fewer badges.
        let all: [String: Double]?
        if apiKey.isEmpty {
            let settingsProfileID = defaults === UserDefaults.standard ? nil : profileScope
            all = await MdbListRatingsStore.shared.ratings(
                imdbID: imdbID, mediaType: mediaType, apiKey: "", oauthScope: profileScope
            ) {
                guard !ProfileRetirement.isRetired(profileScope) else { return .failed }
                let store = ProfileSettings.store(for: settingsProfileID)
                let auth = MdbListAuthService(store: store, profileScope: profileScope)
                return await requestTitleRatings(imdbID: imdbID, mediaType: mediaType, apiKey: "", auth: auth)
            }
        } else {
            all = await MdbListRatingsStore.shared.ratings(imdbID: imdbID, mediaType: mediaType, apiKey: apiKey)
        }
        guard let all else { return [] }
        return providerPriorityOrder.compactMap { provider in
            guard providers.contains(provider), let value = all[provider] else { return nil }
            return NuvioExternalRating(source: provider, value: value)
        }
    }

    /// `fetchRatings(for:)`, or nothing without a title to ask about.
    static func fetchRatings(forOptional meta: NuvioMeta?) async -> [NuvioExternalRating] {
        guard let meta else { return [] }
        return await fetchRatings(for: meta)
    }

    private static func extractImdbID(fromRaw candidate: String?) -> String? {
        guard let candidate,
              let range = candidate.range(of: #"tt\d+"#, options: .regularExpression) else { return nil }
        return String(candidate[range])
    }

    private static func extractImdbID(from meta: NuvioMeta) -> String? {
        for candidate in [meta.imdbId, meta.id] {
            if let match = extractImdbID(fromRaw: candidate) {
                return match
            }
        }
        return nil
    }
}

private let mdbListLog = Logger(subsystem: "chav1a.flownet", category: "mdblist")

/// MDBList ratings by title, shared by the hero and Details:
/// - coalesces nearby lookups into one batch POST request (`POST /imdb/{mediaType}/`)
///   for up to 200 titles at a time, falling back to a single GET for 1 title;
/// - kept on disk for a day (a title MDBList doesn't know for six hours),
///   so browsing the same rows again costs nothing;
/// - one request at a time per title;
/// - after the API reports its daily limit, no requests for an hour; older
///   ratings still on disk are shown meanwhile.
actor MdbListRatingsStore {
    static let shared = MdbListRatingsStore()

    static let lifetime: TimeInterval = 24 * 60 * 60
    static let notFoundLifetime: TimeInterval = 6 * 60 * 60
    static let limitPause: TimeInterval = 60 * 60
    static let maxEntries = 4_000
    static let maxBatchSize = 200
    static let batchWindowNanoseconds: UInt64 = 50_000_000

    struct Entry: Codable, Equatable, Sendable {
        let storedAt: Date
        let ratings: [String: Double]
    }

    private struct BatchGroupKey: Hashable, Sendable {
        let mediaType: String
        let apiKey: String
    }

    private let fileURL: URL?
    private let batchWindowNanoseconds: UInt64
    private let customSingleRequest: (@Sendable (String, String, String) async -> MdbListDetailsService.TitleResult)?
    private let customBatchRequest: (@Sendable ([String], String, String) async -> MdbListDetailsService.BatchResult)?
    private var entries: [String: Entry]?
    private var inflight: [String: Task<MdbListDetailsService.TitleResult, Never>] = [:]
    private var pendingCoalesceIDs: [BatchGroupKey: [String]] = [:]
    private var pendingCoalesceTasks: [BatchGroupKey: Task<[String: MdbListDetailsService.TitleResult], Never>] = [:]
    private var pausedUntil: Date?
    private var saveTask: Task<Void, Never>?

    init(
        fileURL: URL? = MdbListRatingsStore.defaultFileURL,
        batchWindowNanoseconds: UInt64 = MdbListRatingsStore.batchWindowNanoseconds,
        singleRequest: (@Sendable (String, String, String) async -> MdbListDetailsService.TitleResult)? = nil,
        batchRequest: (@Sendable ([String], String, String) async -> MdbListDetailsService.BatchResult)? = nil
    ) {
        self.fileURL = fileURL
        self.batchWindowNanoseconds = batchWindowNanoseconds
        self.customSingleRequest = singleRequest
        self.customBatchRequest = batchRequest
    }

    static var defaultFileURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("mdblist-ratings-v1.json")
    }

    /// Whether a stored entry is still fresh enough to skip the request.
    static func isFresh(_ entry: Entry, now: Date) -> Bool {
        let age = now.timeIntervalSince(entry.storedAt)
        return age >= 0 && age < (entry.ratings.isEmpty ? notFoundLifetime : lifetime)
    }

    /// Every rating MDBList has for the title, by provider, or nil when they
    /// can't be had right now.
    func ratings(imdbID: String, mediaType: String, apiKey: String, oauthScope: String? = nil,
                 request: (@Sendable () async -> MdbListDetailsService.TitleResult)? = nil) async -> [String: Double]? {
        let cacheKey = "\(mediaType):\(imdbID)"
        let inflightKey = oauthScope.map { "\(cacheKey):oauth:\($0)" } ?? "\(cacheKey):key:\(apiKey)"
        loadIfNeeded()
        let now = Date()
        let stored = entries?[cacheKey]
        if let stored, Self.isFresh(stored, now: now) { return stored.ratings }
        if let pausedUntil, pausedUntil > now { return stored?.ratings }

        let task: Task<MdbListDetailsService.TitleResult, Never>
        if let running = inflight[inflightKey] {
            task = running
        } else if let request {
            task = Task { await request() }
            inflight[inflightKey] = task
        } else {
            task = enqueueCoalescedTask(imdbID: imdbID, mediaType: mediaType, apiKey: apiKey, inflightKey: inflightKey)
        }
        let result = await task.value
        if inflight[inflightKey] == task { inflight[inflightKey] = nil }
        return applyTitleResult(result, for: cacheKey, fallbackStored: stored?.ratings)
    }

    /// Batch-prefetches uncached MDBList titles grouped by media type (up to 200
    /// IDs per HTTP POST) and shares in-flight tasks with `ratings(...)`.
    func prefetchBatch(
        titles: [(imdbID: String, mediaType: String)],
        apiKey: String
    ) async {
        loadIfNeeded()
        let now = Date()
        guard pausedUntil.map({ $0 <= now }) ?? true else { return }

        var byMediaType: [String: [String]] = [:]
        var seenKeys = Set<String>()
        for (imdbID, mediaType) in titles {
            let cacheKey = "\(mediaType):\(imdbID)"
            let inflightKey = "\(cacheKey):key:\(apiKey)"
            guard seenKeys.insert(cacheKey).inserted else { continue }
            if let stored = entries?[cacheKey], Self.isFresh(stored, now: now) { continue }
            if inflight[inflightKey] != nil { continue }
            let groupKey = BatchGroupKey(mediaType: mediaType, apiKey: apiKey)
            if pendingCoalesceIDs[groupKey]?.contains(imdbID) == true { continue }
            byMediaType[mediaType, default: []].append(imdbID)
        }
        guard !byMediaType.isEmpty else { return }

        let singleFetcher = resolvedSingleRequest
        let batchFetcher = resolvedBatchRequest

        for mediaType in byMediaType.keys.sorted() {
            guard let ids = byMediaType[mediaType], !ids.isEmpty else { continue }
            for start in stride(from: 0, to: ids.count, by: Self.maxBatchSize) {
                guard !Task.isCancelled else { return }
                if let pausedUntil, pausedUntil > Date() { return }
                let end = min(ids.count, start + Self.maxBatchSize)
                let chunk = Array(ids[start..<end])
                let chunkTask = Task<[String: MdbListDetailsService.TitleResult], Never> {
                    await Self.executeGroupRequest(
                        ids: chunk,
                        mediaType: mediaType,
                        apiKey: apiKey,
                        singleRequest: singleFetcher,
                        batchRequest: batchFetcher
                    )
                }
                var registeredTasks: [(imdbID: String, cacheKey: String, inflightKey: String, task: Task<MdbListDetailsService.TitleResult, Never>)] = []
                registeredTasks.reserveCapacity(chunk.count)
                for imdbID in chunk {
                    let cacheKey = "\(mediaType):\(imdbID)"
                    let inflightKey = "\(cacheKey):key:\(apiKey)"
                    let perKeyTask = Task<MdbListDetailsService.TitleResult, Never> {
                        let map = await chunkTask.value
                        return map[imdbID] ?? .failed
                    }
                    inflight[inflightKey] = perKeyTask
                    registeredTasks.append((imdbID, cacheKey, inflightKey, perKeyTask))
                }
                let results = await chunkTask.value
                for (imdbID, cacheKey, inflightKey, perKeyTask) in registeredTasks {
                    if inflight[inflightKey] == perKeyTask { inflight[inflightKey] = nil }
                    _ = applyTitleResult(
                        results[imdbID] ?? .failed,
                        for: cacheKey,
                        fallbackStored: entries?[cacheKey]?.ratings
                    )
                }
            }
        }
    }

    private func enqueueCoalescedTask(
        imdbID: String,
        mediaType: String,
        apiKey: String,
        inflightKey: String
    ) -> Task<MdbListDetailsService.TitleResult, Never> {
        let groupKey = BatchGroupKey(mediaType: mediaType, apiKey: apiKey)
        var ids = pendingCoalesceIDs[groupKey] ?? []
        if !ids.contains(imdbID) {
            ids.append(imdbID)
            pendingCoalesceIDs[groupKey] = ids
        }

        let groupTask: Task<[String: MdbListDetailsService.TitleResult], Never>
        if let existing = pendingCoalesceTasks[groupKey] {
            groupTask = existing
        } else {
            let delayNanoseconds = batchWindowNanoseconds
            let task = Task<[String: MdbListDetailsService.TitleResult], Never> { [self] in
                if delayNanoseconds > 0 {
                    try? await Task.sleep(nanoseconds: delayNanoseconds)
                } else {
                    await Task.yield()
                }
                return await self.flushCoalesceGroup(groupKey)
            }
            pendingCoalesceTasks[groupKey] = task
            groupTask = task
        }

        let perKeyTask = Task<MdbListDetailsService.TitleResult, Never> {
            let map = await groupTask.value
            return map[imdbID] ?? .failed
        }
        inflight[inflightKey] = perKeyTask
        return perKeyTask
    }

    private var resolvedSingleRequest: @Sendable (String, String, String) async -> MdbListDetailsService.TitleResult {
        customSingleRequest ?? { imdbID, mediaType, apiKey in
            await MdbListDetailsService.requestTitleRatings(imdbID: imdbID, mediaType: mediaType, apiKey: apiKey)
        }
    }

    private var resolvedBatchRequest: @Sendable ([String], String, String) async -> MdbListDetailsService.BatchResult {
        customBatchRequest ?? { imdbIDs, mediaType, apiKey in
            await MdbListDetailsService.requestBatchRatings(imdbIDs: imdbIDs, mediaType: mediaType, apiKey: apiKey)
        }
    }

    private func flushCoalesceGroup(_ groupKey: BatchGroupKey) async -> [String: MdbListDetailsService.TitleResult] {
        let ids = pendingCoalesceIDs.removeValue(forKey: groupKey) ?? []
        pendingCoalesceTasks[groupKey] = nil
        guard !ids.isEmpty else { return [:] }
        return await Self.executeGroupRequest(
            ids: ids,
            mediaType: groupKey.mediaType,
            apiKey: groupKey.apiKey,
            singleRequest: resolvedSingleRequest,
            batchRequest: resolvedBatchRequest
        )
    }

    private nonisolated static func executeGroupRequest(
        ids: [String],
        mediaType: String,
        apiKey: String,
        singleRequest: @Sendable (String, String, String) async -> MdbListDetailsService.TitleResult,
        batchRequest: @Sendable ([String], String, String) async -> MdbListDetailsService.BatchResult
    ) async -> [String: MdbListDetailsService.TitleResult] {
        guard !ids.isEmpty else { return [:] }
        if ids.count == 1 {
            let id = ids[0]
            return [id: await singleRequest(id, mediaType, apiKey)]
        }
        var combined: [String: MdbListDetailsService.TitleResult] = [:]
        combined.reserveCapacity(ids.count)
        for start in stride(from: 0, to: ids.count, by: maxBatchSize) {
            let end = min(ids.count, start + maxBatchSize)
            let chunk = Array(ids[start..<end])
            let result = await batchRequest(chunk, mediaType, apiKey)
            switch result {
            case .items(let map):
                for id in chunk {
                    combined[id] = map[id].map { .ratings($0) } ?? .notFound
                }
            case .limitReached:
                for id in chunk { combined[id] = .limitReached }
            case .failed:
                for id in chunk { combined[id] = .failed }
            }
        }
        return combined
    }

    private func applyTitleResult(
        _ result: MdbListDetailsService.TitleResult,
        for key: String,
        fallbackStored: [String: Double]?
    ) -> [String: Double]? {
        switch result {
        case .ratings(let ratings):
            store(Entry(storedAt: Date(), ratings: ratings), for: key)
            return ratings
        case .notFound:
            store(Entry(storedAt: Date(), ratings: [:]), for: key)
            return [:]
        case .limitReached:
            if pausedUntil.map({ $0 <= Date() }) ?? true {
                mdbListLog.notice("MDBList daily request limit reached; ratings paused for an hour")
            }
            pausedUntil = Date().addingTimeInterval(Self.limitPause)
            return fallbackStored
        case .failed:
            return fallbackStored
        }
    }

    /// Stored ratings, for tests.
    func entry(for imdbID: String, mediaType: String) -> Entry? {
        loadIfNeeded()
        return entries?["\(mediaType):\(imdbID)"]
    }

    // MARK: - Disk

    private func loadIfNeeded() {
        guard entries == nil else { return }
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([String: Entry].self, from: data) else {
            entries = [:]
            return
        }
        let now = Date()
        entries = decoded.filter { now.timeIntervalSince($0.value.storedAt) < Self.lifetime }
    }

    private func store(_ entry: Entry, for key: String) {
        loadIfNeeded()
        entries?[key] = entry
        if let count = entries?.count, count > Self.maxEntries, let current = entries {
            let keep = current.sorted { $0.value.storedAt > $1.value.storedAt }.prefix(Self.maxEntries)
            entries = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        scheduleSave()
    }

    private func scheduleSave() {
        guard fileURL != nil, saveTask == nil else { return }
        saveTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self.save()
        }
    }

    /// Writes pending changes now instead of two seconds later.
    func flushToDisk() {
        saveTask?.cancel()
        save()
    }

    private func save() {
        saveTask = nil
        guard let fileURL, let entries, let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
