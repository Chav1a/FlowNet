import Foundation

// Fork addition (Chav1a/NuvioTVOS): the JSON API of official NuvioTV's phone page
// (core/server/UsenetSourcesConfigServer.kt, UsenetRankingPhone.kt), so the official page's script
// runs unchanged against it. Provider endpoints are left out: upstream NuvioTVOS manages the NNTP
// servers. Fork extensions: deleting an indexer and the global search options (`/api/settings`),
// which official NuvioTV keeps on the TV screen. API keys are never sent to the phone.

struct BuiltInUsenetPhoneBackend: Sendable {
    var load: @Sendable () -> BuiltInUsenetConfiguration
    var save: @Sendable (BuiltInUsenetConfiguration) throws -> Void
    var test: @Sendable (UsenetIndexer) async -> Bool

    /// Bound to [profileScope], captured when the phone page started: a profile switch on the TV while
    /// the page is open never sends the phone's changes to another profile (upstream's
    /// profile-binding rule). An indexer check sends that profile's User-Agent.
    static func live(profileScope: String) -> BuiltInUsenetPhoneBackend {
        BuiltInUsenetPhoneBackend(
            load: { BuiltInUsenetStore.configuration(profileScope: profileScope) },
            save: { try BuiltInUsenetStore.save($0, profileScope: profileScope) },
            test: { indexer in
                let agent = BuiltInUsenetStore.configuration(profileScope: profileScope).searchAgent
                return await NewznabClient.$agent.withValue(agent) { (try? await NewznabClient.shared.verify(indexer)) != nil }
            }
        )
    }
}

/// An indexer as the phone sees it: the API key is only ever sent from the phone, never to it.
struct PhoneIndexer: Codable, Equatable {
    var id: String? = nil
    var name = ""
    var apiUrl = ""
    var apiPath = ""
    var apiKey = ""
    var hasKey = false
    var priority = 1
    var enabled = true
    /// Shown in the list only: the URL with its API path.
    var endpoint = ""
    /// Missing preserves an existing choice; -1 selects the global default, zero means unlimited.
    var fetchResultsLimit: Int? = nil

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        apiUrl = try c.decodeIfPresent(String.self, forKey: .apiUrl) ?? ""
        apiPath = try c.decodeIfPresent(String.self, forKey: .apiPath) ?? ""
        apiKey = try c.decodeIfPresent(String.self, forKey: .apiKey) ?? ""
        hasKey = try c.decodeIfPresent(Bool.self, forKey: .hasKey) ?? false
        priority = try c.decodeIfPresent(Int.self, forKey: .priority) ?? 1
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        endpoint = try c.decodeIfPresent(String.self, forKey: .endpoint) ?? ""
        fetchResultsLimit = try c.decodeIfPresent(Int.self, forKey: .fetchResultsLimit)
    }

    init(of indexer: UsenetIndexer) {
        id = indexer.id
        name = indexer.name
        apiUrl = Self.withoutQuery(indexer.apiUrl)
        apiPath = indexer.apiPath
        hasKey = !indexer.apiKey.isEmpty
        priority = indexer.priority
        enabled = indexer.enabled
        endpoint = Self.withoutQuery(indexer.endpoint)
        fetchResultsLimit = indexer.fetchResultsLimit ?? -1
    }

    /// Edits [existing] when the phone edited a saved indexer. The phone gets the URL without its
    /// query, which can hold keys; the same URL coming back keeps the saved one. A blank API key
    /// keeps the saved one only for the same endpoint; nil when the endpoint changed and the key is
    /// needed again (official NuvioTV's PhoneIndexer.merge).
    func merge(_ existing: UsenetIndexer?) -> UsenetIndexer? {
        var url = apiUrl.trimmingCharacters(in: .whitespaces)
        if let existing, url == Self.withoutQuery(existing.apiUrl) { url = existing.apiUrl }
        var edited = existing ?? UsenetIndexer(apiPath: "")
        edited.name = name.trimmingCharacters(in: .whitespaces)
        edited.apiUrl = url
        edited.apiPath = apiPath.trimmingCharacters(in: .whitespaces)
        edited.apiKey = apiKey.trimmingCharacters(in: .whitespaces)
        edited.priority = priority
        edited.enabled = enabled
        switch fetchResultsLimit {
        case nil: edited.fetchResultsLimit = existing?.fetchResultsLimit
        case .some(-1): edited.fetchResultsLimit = nil
        case .some(let limit): edited.fetchResultsLimit = limit
        }
        guard edited.apiKey.isEmpty, let existing, !existing.apiKey.isEmpty else { return edited }
        guard edited.endpoint == existing.endpoint else { return nil }
        edited.apiKey = existing.apiKey
        return edited
    }

    static func withoutQuery(_ url: String) -> String {
        url.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? url
    }
}

/// The global search options as the phone page edits them (a fork extension).
struct PhoneSearchSettings: Codable, Equatable {
    var enabled: Bool
    var sort: UsenetSort
    var minResolution: Int
    var maxSizeGb: Int
    var maxAgeDays: Int
    var maxResults: Int
    var indexerResultsLimit: Int
    var excludeLowQuality: Bool
    var excludeFullDisc: Bool
    var indexerFallback: Bool
    var hideDuplicates: Bool
    var showReleaseNames: Bool
    var progressiveResults: Bool
    var searchUserAgent: String
    /// Shown only: what Auto fetches, and the default User-Agent.
    var autoIndexerResults: Int? = nil
    var defaultUserAgent: String? = nil

    init(of config: BuiltInUsenetConfiguration) {
        enabled = config.enabled
        sort = config.sort
        minResolution = config.minResolution
        maxSizeGb = config.maxSizeGb
        maxAgeDays = config.maxAgeDays
        maxResults = config.maxResults
        indexerResultsLimit = config.indexerResultsLimit
        excludeLowQuality = config.excludeLowQuality
        excludeFullDisc = config.excludeFullDisc
        indexerFallback = config.indexerFallback
        hideDuplicates = config.hideDuplicates
        showReleaseNames = config.showReleaseNames
        progressiveResults = config.progressiveResults
        searchUserAgent = config.searchUserAgent
        var auto = config
        auto.indexerResultsLimit = BuiltInUsenetConfiguration.autoIndexerResults
        autoIndexerResults = auto.indexerResults
        defaultUserAgent = BuiltInUsenetService.userAgent
    }

    func apply(to config: BuiltInUsenetConfiguration) -> BuiltInUsenetConfiguration {
        var copy = config
        copy.enabled = enabled
        copy.sort = sort
        copy.minResolution = minResolution
        copy.maxSizeGb = maxSizeGb
        copy.maxAgeDays = maxAgeDays
        copy.maxResults = maxResults
        copy.indexerResultsLimit = indexerResultsLimit
        copy.excludeLowQuality = excludeLowQuality
        copy.excludeFullDisc = excludeFullDisc
        copy.indexerFallback = indexerFallback
        copy.hideDuplicates = hideDuplicates
        copy.showReleaseNames = showReleaseNames
        copy.progressiveResults = progressiveResults
        copy.searchUserAgent = searchUserAgent.trimmingCharacters(in: .whitespaces)
        return copy
    }
}

enum BuiltInUsenetPhoneAPI {
    struct Reply: Equatable {
        var status: Int
        var body: Data
    }

    static let saved = "Saved on the TV."
    static let unavailable = "The TV could not save this. Keep its Usenet settings open, on the same profile, and try again."
    static let rankingInvalid = "The sorting profile is invalid. Check the fields and try again."
    static let indexerInvalid = "Enter a name, a valid HTTP or HTTPS URL and an API path such as /api."
    static let secretNeeded = "Enter the password or API key again: a saved one is only used for the server it was saved for."
    static let linkExpired = "This link is no longer valid. Scan the QR code on the TV again."
    static let testSuccess = "Indexer connection succeeded."
    static let testFailed = "Could not connect. Check the API URL, key and indexer limits."

    static func handle(method: String, path: String, body: Data, backend: BuiltInUsenetPhoneBackend) async -> Reply {
        switch (method, path) {
        case ("GET", "/api/sources"): return sources(backend.load())
        case ("GET", "/api/ranking"): return ranking(backend.load())
        case ("POST", "/api/ranking"): return saveRanking(body, backend)
        case ("POST", "/api/ranking/preview"): return preview(body, backend.load())
        case ("POST", "/api/indexers"): return saveIndexer(body, backend)
        case ("POST", "/api/indexers/test"): return await testIndexer(body, backend)
        case ("POST", "/api/indexers/delete"): return deleteIndexer(body, backend)
        case ("POST", "/api/settings"): return saveSettings(body, backend)
        default: return Reply(status: 404, body: Data("Not found".utf8))
        }
    }

    // MARK: Sources

    private static func sources(_ config: BuiltInUsenetConfiguration) -> Reply {
        struct Sources: Encodable {
            let providers: [String] = []
            let indexers: [PhoneIndexer]
            let settings: PhoneSearchSettings
        }
        return ok(Sources(indexers: config.indexers.map(PhoneIndexer.init(of:)), settings: PhoneSearchSettings(of: config)))
    }

    private static func saveIndexer(_ body: Data, _ backend: BuiltInUsenetPhoneBackend) -> Reply {
        guard let input = decode(PhoneIndexer.self, body) else { return failure(400, indexerInvalid) }
        var config = backend.load()
        guard let indexer = input.merge(config.indexers.first { $0.id == input.id }) else { return failure(400, secretNeeded) }
        guard (try? indexer.validate()) != nil else { return failure(400, indexerInvalid) }
        if let index = config.indexers.firstIndex(where: { $0.id == indexer.id }) {
            config.indexers[index] = indexer
        } else {
            config.indexers.append(indexer)
        }
        return save(config, backend, id: indexer.id)
    }

    private static func testIndexer(_ body: Data, _ backend: BuiltInUsenetPhoneBackend) async -> Reply {
        guard let input = decode(PhoneIndexer.self, body) else { return failure(400, indexerInvalid) }
        guard let indexer = input.merge(backend.load().indexers.first { $0.id == input.id }) else { return failure(400, secretNeeded) }
        guard (try? indexer.validate()) != nil else { return failure(400, indexerInvalid) }
        struct Tested: Encodable { let ok: Bool; let message: String }
        let success = await backend.test(indexer)
        return ok(Tested(ok: success, message: success ? testSuccess : testFailed))
    }

    private static func deleteIndexer(_ body: Data, _ backend: BuiltInUsenetPhoneBackend) -> Reply {
        struct Delete: Decodable { let id: String }
        guard let input = decode(Delete.self, body) else { return failure(400, indexerInvalid) }
        var config = backend.load()
        config.indexers.removeAll { $0.id == input.id }
        return save(config, backend, id: input.id)
    }

    private static func saveSettings(_ body: Data, _ backend: BuiltInUsenetPhoneBackend) -> Reply {
        guard let input = decode(PhoneSearchSettings.self, body) else { return failure(400, unavailable) }
        let config = input.apply(to: backend.load())
        do { try config.validate() } catch { return failure(400, (error as? LocalizedError)?.errorDescription ?? unavailable) }
        return save(config, backend, id: "settings")
    }

    // MARK: Ranking

    struct PhonePreset: Encodable {
        let id: StreamRankingPreset
        let name: String
        let description: String
        let profile: StreamRankingProfile
    }

    private static let presetTexts: [(StreamRankingPreset, String, String)] = [
        (.ORIGINAL, "Current sorting", "Keep your existing sort order and search limits."),
        (.BALANCED, "Balanced", "Quality tiers and trusted release groups, with a preference for movies under 30 GB and episodes under 5 GB. Larger releases remain available."),
        (.BEST_QUALITY, "Best Quality", "Prioritize remuxes, high-quality encodes and trusted release groups. 1080p remuxes rank above 4K WEB-DL. No preferred size ceiling."),
        (.SMALLER_FILES, "Smaller Files", "Prefer 1080p WEB releases and efficient codecs, with movies under 12 GB and episodes under 2 GB. Keep larger alternatives below."),
        (.HD_SDR, "1080p / SDR", "Prefer 1080p and 720p releases without HDR or Dolby Vision labels, with a boost for AVC video and AAC or Dolby Digital Plus audio. Keep other formats as alternatives. Release labels cannot guarantee playback compatibility."),
    ]

    /// A native equivalent of the plain sort, for editing and previewing an existing setup
    /// (official UsenetRankingPhone.original).
    static func original(_ sort: UsenetSort) -> StreamRankingProfile {
        let primary: StreamRankingSort
        switch sort {
        case .QUALITY: primary = StreamRankingSort(.RESOLUTION)
        case .LARGEST: primary = StreamRankingSort(.SIZE)
        case .SMALLEST: primary = StreamRankingSort(.SIZE, descending: false)
        case .NEWEST: primary = StreamRankingSort(.AGE)
        case .INDEXER: primary = StreamRankingSort(.INDEXER)
        }
        var keys = Set<StreamRankingKey>()
        let order = [primary, StreamRankingSort(.INDEXER), StreamRankingSort(.RESOLUTION), StreamRankingSort(.SIZE)]
            .filter { keys.insert($0.key).inserted }
        return StreamRankingProfile(name: "Current sorting", sort: order, topPerBucket: 0)
    }

    private static func ranking(_ config: BuiltInUsenetConfiguration) -> Reply {
        struct Language: Encodable { let code: String; let name: String }
        struct Ranking: Encodable {
            let settings: StreamRankingSettings
            let profile: StreamRankingProfile
            let presets: [PhonePreset]
            let languages: [Language]
        }
        let presets = presetTexts.map { id, name, description in
            PhonePreset(id: id, name: name, description: description,
                        profile: id == .ORIGINAL ? original(config.sort) : StreamRankingPresets.profile(id))
        }
        let languages = [Language(code: "", name: "No language preference")] + StreamRankingPresets.languages.map { code in
            switch code {
            case "multi": return Language(code: code, name: "Multiple audio languages")
            case "dual": return Language(code: code, name: "Dual audio")
            default: return Language(code: code, name: Locale.current.localizedString(forLanguageCode: code) ?? code)
            }
        }
        return ok(Ranking(settings: config.ranking, profile: config.ranking.profile() ?? original(config.sort),
                          presets: presets, languages: languages))
    }

    private static func saveRanking(_ body: Data, _ backend: BuiltInUsenetPhoneBackend) -> Reply {
        guard let input = decode(StreamRankingSettings.self, body) else { return failure(400, rankingInvalid) }
        do { try input.validate() } catch { return failure(400, (error as? LocalizedError)?.errorDescription ?? rankingInvalid) }
        var config = backend.load()
        config.ranking = input
        return save(config, backend, id: "ranking")
    }

    struct PreviewSample: Codable {
        var title: String
        var sizeGb: Double? = nil
        var ageDays: Double? = nil
        var indexer = ""

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = try c.decode(String.self, forKey: .title)
            sizeGb = try c.decodeIfPresent(Double.self, forKey: .sizeGb)
            ageDays = try c.decodeIfPresent(Double.self, forKey: .ageDays)
            indexer = try c.decodeIfPresent(String.self, forKey: .indexer) ?? ""
        }
    }

    struct PreviewRequest: Decodable {
        var settings: StreamRankingSettings
        var samples: [PreviewSample]
        var mediaType = "movie"

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            settings = try c.decode(StreamRankingSettings.self, forKey: .settings)
            samples = try c.decode([PreviewSample].self, forKey: .samples)
            mediaType = try c.decodeIfPresent(String.self, forKey: .mediaType) ?? "movie"
        }

        private enum CodingKeys: String, CodingKey { case settings, samples, mediaType }

        func validate() throws {
            try settings.validate()
            guard ["movie", "series"].contains(mediaType) else { throw StreamRankingError.invalid("Choose movies or episodes") }
            guard (1...50).contains(samples.count) else { throw StreamRankingError.invalid("Preview between 1 and 50 releases") }
            for sample in samples {
                guard !sample.title.trimmingCharacters(in: .whitespaces).isEmpty, sample.title.count <= 2048, sample.indexer.count <= 80 else {
                    throw StreamRankingError.invalid("A sample title is missing or too long")
                }
                if let size = sample.sizeGb, !(size.isFinite && (0...10000).contains(size)) {
                    throw StreamRankingError.invalid("Sample sizes must be between 0 and 10000 GB")
                }
                if let age = sample.ageDays, !(age.isFinite && (0...100000).contains(age)) {
                    throw StreamRankingError.invalid("Sample ages must be between 0 and 100000 days")
                }
            }
        }
    }

    struct PreviewRow: Encodable, Equatable {
        let title: String
        let score: Int
        let tier: String?
        let matches: [String]
        let overflow: Bool
    }

    struct Preview: Encodable {
        let results: [PreviewRow]
        let excluded: [String]
        let profile: StreamRankingProfile
    }

    /// The TV's own ranking of the phone's sample releases (official UsenetRankingPhone.preview).
    static func preview(_ request: PreviewRequest, config: BuiltInUsenetConfiguration, now: Int64 = BuiltInClock.nowMs()) throws -> Preview {
        try request.validate()
        var order: [String: Int] = [:]
        for (index, indexer) in config.indexers.enumerated() where order[indexer.name.lowercased()] == nil {
            order[indexer.name.lowercased()] = index
        }
        let candidates: [StreamRankingCandidate<Int>] = request.samples.enumerated().map { index, sample in
            var facts = StreamRankingFacts.parse(sample.title)
            facts.sizeBytes = sample.sizeGb.flatMap { $0 > 0 ? Int64($0 * StreamRankingEngine.gib) : nil }
            facts.publishedAt = sample.ageDays.map { now - Int64($0 * 86_400_000) }
            facts.indexer = sample.indexer
            facts.mediaType = request.mediaType
            return StreamRankingCandidate(value: index, facts: facts, key: String(index),
                                          indexerOrder: order[sample.indexer.lowercased()] ?? Int.max)
        }
        let profile = request.settings.profile() ?? original(config.sort)
        let results = try StreamRankingEngines.get(profile).rank(candidates, now: now)
        let kept = Set(results.map(\.candidate.value))
        return Preview(
            results: results.map { PreviewRow(title: $0.candidate.facts.title, score: $0.score, tier: $0.tier, matches: $0.matches, overflow: $0.overflow) },
            excluded: request.samples.enumerated().compactMap { kept.contains($0.offset) ? nil : $0.element.title },
            profile: profile)
    }

    private static func preview(_ body: Data, _ config: BuiltInUsenetConfiguration) -> Reply {
        guard let request = decode(PreviewRequest.self, body) else { return failure(400, rankingInvalid) }
        do { return ok(try preview(request, config: config)) }
        catch { return failure(400, (error as? LocalizedError)?.errorDescription ?? rankingInvalid) }
    }

    // MARK: Helpers

    private static func save(_ config: BuiltInUsenetConfiguration, _ backend: BuiltInUsenetPhoneBackend, id: String) -> Reply {
        do { try backend.save(config) } catch {
            if let message = (error as? LocalizedError)?.errorDescription, error is BuiltInUsenetError || error is StreamRankingError {
                return failure(400, message)
            }
            return failure(409, unavailable)
        }
        struct Saved: Encodable { let id: String; let message: String }
        return ok(Saved(id: id, message: saved))
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ body: Data) -> T? { try? JSONDecoder().decode(type, from: body) }

    private static func ok<T: Encodable>(_ value: T) -> Reply {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return Reply(status: 200, body: (try? encoder.encode(value)) ?? Data("{}".utf8))
    }

    static func failure(_ status: Int, _ message: String) -> Reply {
        Reply(status: status, body: (try? JSONEncoder().encode(["error": message])) ?? Data("{}".utf8))
    }
}
