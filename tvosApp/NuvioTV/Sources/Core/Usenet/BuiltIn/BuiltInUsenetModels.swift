import Foundation

// Fork addition (Chav1a/NuvioTVOS): built-in Usenet sources, ported from official NuvioTV
// (core/usenet/UsenetSources.kt). Providers are the NNTP servers already saved in
// Settings → Usenet (`UsenetSettings`), which the existing Swift engine streams from; this file
// adds the Newznab indexers and the search options. See FORK.md.

enum BuiltInUsenetError: LocalizedError, Equatable {
    case invalid(String)
    var errorDescription: String? {
        if case .invalid(let message) = self { return message }
        return nil
    }
}

private func require(_ condition: Bool, _ message: @autoclosure () -> String) throws {
    if !condition { throw BuiltInUsenetError.invalid(message()) }
}

/// 1 is the highest priority.
let builtInUsenetPriorities = 1...5

/// The usual Newznab API path, filled in for new indexers.
let builtInUsenetDefaultAPIPath = "/api"

struct UsenetIndexer: Codable, Identifiable, Hashable, Sendable {
    var id: String = UUID().uuidString
    var name: String = ""
    /// The indexer's URL; [apiPath] is appended to it.
    var apiUrl: String = ""
    var apiKey: String = ""
    var enabled: Bool = true
    /// Equal priorities are searched together; lower priorities only when higher ones find nothing
    /// (with "Search lower priorities only as fallback").
    var priority: Int = 1
    /// Path of the Newznab API under [apiUrl], usually /api.
    var apiPath: String = builtInUsenetDefaultAPIPath
    /// Nil uses the global fetch setting; zero reads all pages.
    var fetchResultsLimit: Int? = nil

    init(id: String = UUID().uuidString, name: String = "", apiUrl: String = "", apiKey: String = "",
         enabled: Bool = true, priority: Int = 1, apiPath: String = builtInUsenetDefaultAPIPath, fetchResultsLimit: Int? = nil) {
        self.id = id
        self.name = name
        self.apiUrl = apiUrl
        self.apiKey = apiKey
        self.enabled = enabled
        self.priority = priority
        self.apiPath = apiPath
        self.fetchResultsLimit = fetchResultsLimit
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        apiUrl = try c.decodeIfPresent(String.self, forKey: .apiUrl) ?? ""
        apiKey = try c.decodeIfPresent(String.self, forKey: .apiKey) ?? ""
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        priority = try c.decodeIfPresent(Int.self, forKey: .priority) ?? 1
        // As on Android, an indexer saved without the field has a complete endpoint as its URL.
        apiPath = try c.decodeIfPresent(String.self, forKey: .apiPath) ?? ""
        fetchResultsLimit = try c.decodeIfPresent(Int.self, forKey: .fetchResultsLimit)
    }

    /// [apiUrl] with [apiPath] appended, keeping the URL's query parameters. A URL that already ends
    /// with the path is used as is, so a pasted complete endpoint still works.
    func endpointURL() -> URL? {
        let trimmed = apiUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty else { return nil }
        let path = apiPath.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !path.isEmpty else { return components.url }
        let segments = path.split(separator: "/").map(String.init)
        let existing = components.path.split(separator: "/").map(String.init)
        if existing.suffix(segments.count) == ArraySlice(segments) { return components.url }
        let base = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = base + "/" + path
        return components.url
    }

    var endpoint: String {
        apiPath.trimmingCharacters(in: .whitespaces).isEmpty ? apiUrl : endpointURL()?.absoluteString ?? apiUrl
    }

    func validate() throws {
        let url = endpointURL()
        try require(!name.trimmingCharacters(in: .whitespaces).isEmpty && url != nil, "A name and valid HTTP(S) API URL are required")
        try require(builtInUsenetPriorities.contains(priority), "Invalid priority")
        try require(fetchResultsLimit == nil || (0...BuiltInUsenetConfiguration.maxIndexerResults).contains(fetchResultsLimit!),
                    "Invalid fetch limit")
        let badPath = apiPath.contains { "?#\\".contains($0) || $0.isWhitespace }
            || apiPath.split(separator: "/").contains { $0 == "." || $0 == ".." }
        try require(!badPath, "Enter an API path such as /api")
        let components = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
        try require(components?.user == nil && components?.password == nil && components?.fragment == nil,
                    "Use an API URL without user credentials or a fragment")
    }
}

enum UsenetSort: String, Codable, CaseIterable, Sendable { case QUALITY, LARGEST, SMALLEST, NEWEST, INDEXER }

/// What official NuvioTV keeps as `UsenetSourceConfiguration`, without the providers (here, the
/// servers in Settings → Usenet) and without the Android-only addon placement. Per profile, in
/// Keychain (it holds the indexer API keys).
struct BuiltInUsenetConfiguration: Codable, Hashable, Sendable {
    static let unlimitedResults = 0
    static let maxListedResults = 500
    static let defaultIndexerResults = 200
    static let maxIndexerResults = 1000
    static let autoIndexerResults = 0
    /// The choices offered for [indexerResultsLimit]; indexers send at most 100 per page.
    static let indexerResultChoices = [100, 200, 500, maxIndexerResults]
    static let maxResultChoices = [25, 50, 100, 200, 500, unlimitedResults]

    var enabled = false
    var indexers: [UsenetIndexer] = []
    var sort: UsenetSort = .QUALITY
    var ranking = StreamRankingSettings()
    var minResolution = 0
    var maxSizeGb = 0
    var maxAgeDays = 0
    /// [unlimitedResults] lists every result.
    var maxResults = 50
    /// Default fetch allowance for indexers without an override; [autoIndexerResults] follows [maxResults].
    var indexerResultsLimit = BuiltInUsenetConfiguration.defaultIndexerResults
    var excludeLowQuality = true
    /// On: whole Blu-ray and DVD releases are hidden.
    var excludeFullDisc = false
    /// On: lower indexer priorities are only searched when higher ones find nothing.
    var indexerFallback = false
    /// On: a release found by several indexers is shown once, from the highest priority.
    var hideDuplicates = false
    /// On: each result shows its release name above its size, age and indexer.
    var showReleaseNames = true
    /// On: results show as each indexer answers. Off: once all answered, or after a short wait.
    var progressiveResults = false
    /// Blank means the default ("Nuvio/<version>"); sent by indexer searches, caps and key checks.
    var searchUserAgent = ""

    /// The User-Agent of indexer requests.
    var searchAgent: String {
        let value = searchUserAgent.trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? BuiltInUsenetService.userAgent : value
    }

    /// An HTTP header value: printable ASCII on one line, as official NuvioTV accepts.
    static func isValidUserAgent(_ value: String) -> Bool {
        value.count <= 256 && value.unicodeScalars.allSatisfy { (0x20...0x7E).contains($0.value) }
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = BuiltInUsenetConfiguration()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        indexers = try c.decodeIfPresent([UsenetIndexer].self, forKey: .indexers) ?? d.indexers
        sort = try c.decodeIfPresent(UsenetSort.self, forKey: .sort) ?? d.sort
        ranking = try c.decodeIfPresent(StreamRankingSettings.self, forKey: .ranking) ?? d.ranking
        minResolution = try c.decodeIfPresent(Int.self, forKey: .minResolution) ?? d.minResolution
        maxSizeGb = try c.decodeIfPresent(Int.self, forKey: .maxSizeGb) ?? d.maxSizeGb
        maxAgeDays = try c.decodeIfPresent(Int.self, forKey: .maxAgeDays) ?? d.maxAgeDays
        maxResults = try c.decodeIfPresent(Int.self, forKey: .maxResults) ?? d.maxResults
        indexerResultsLimit = try c.decodeIfPresent(Int.self, forKey: .indexerResultsLimit) ?? d.indexerResultsLimit
        excludeLowQuality = try c.decodeIfPresent(Bool.self, forKey: .excludeLowQuality) ?? d.excludeLowQuality
        excludeFullDisc = try c.decodeIfPresent(Bool.self, forKey: .excludeFullDisc) ?? d.excludeFullDisc
        indexerFallback = try c.decodeIfPresent(Bool.self, forKey: .indexerFallback) ?? d.indexerFallback
        hideDuplicates = try c.decodeIfPresent(Bool.self, forKey: .hideDuplicates) ?? d.hideDuplicates
        showReleaseNames = try c.decodeIfPresent(Bool.self, forKey: .showReleaseNames) ?? d.showReleaseNames
        progressiveResults = try c.decodeIfPresent(Bool.self, forKey: .progressiveResults) ?? d.progressiveResults
        searchUserAgent = try c.decodeIfPresent(String.self, forKey: .searchUserAgent) ?? d.searchUserAgent
    }

    /// Switched on with an indexer and a provider (a server in Settings → Usenet).
    func ready(hasProviders: Bool) -> Bool { readiness(hasProviders: hasProviders) == .ready }

    /// Fork (FlowNet): why search does or doesn't run, the one answer Settings and stream discovery both
    /// use. [hasProviders]: at least one enabled server under Settings → Usenet.
    func readiness(hasProviders: Bool) -> BuiltInUsenetReadiness {
        if !hasProviders { return .needsProvider }
        if !indexers.contains(where: { $0.enabled }) { return .needsIndexer }
        return enabled ? .ready : .off
    }

    /// Something of built-in Usenet is set up here: an indexer.
    var isSetUp: Bool { !indexers.isEmpty }

    /// How many results are listed.
    var resultLimit: Int { maxResults == Self.unlimitedResults ? Int.max : maxResults }

    /// The global fetch allowance: auto asks for at least 200, more with a higher display limit.
    var indexerResults: Int {
        if (1...Self.maxIndexerResults).contains(indexerResultsLimit) { return indexerResultsLimit }
        if maxResults == Self.unlimitedResults { return Self.maxIndexerResults }
        return max(Self.defaultIndexerResults, maxResults)
    }

    /// Zero means unlimited fetching, independently of how many results are listed.
    func indexerResults(_ indexer: UsenetIndexer) -> Int { indexer.fetchResultsLimit ?? indexerResults }

    /// List order is the hierarchy: by priority, then by the user's order within a priority.
    func normalized() -> BuiltInUsenetConfiguration {
        var copy = self
        copy.indexers = BuiltInSort.stable(indexers) { $0.priority < $1.priority }
        return copy
    }

    func validate() throws {
        try ranking.validate()
        try require(Self.isValidUserAgent(searchUserAgent), "Use plain text on one line, up to 256 characters.")
        try require(indexers.count <= 20, "Too many indexers")
        try require(Set(indexers.map(\.id)).count == indexers.count, "Duplicate indexer")
        for indexer in indexers { try indexer.validate() }
        try require([0, 480, 720, 1080, 2160].contains(minResolution), "Invalid minimum resolution")
        try require((0...1000).contains(maxSizeGb) && (0...10000).contains(maxAgeDays) &&
                        (maxResults == Self.unlimitedResults || (1...Self.maxListedResults).contains(maxResults)) &&
                        (Self.autoIndexerResults...Self.maxIndexerResults).contains(indexerResultsLimit),
                    "Invalid search limits")
    }
}

/// Fork (FlowNet): whether built-in Usenet searches, and if not, what is missing. Settings shows it
/// under the Built-in Usenet switch and the stream list shows it when no source can search, so the
/// two never disagree.
enum BuiltInUsenetReadiness: Equatable, Sendable {
    case ready
    /// Set up, but the Built-in Usenet switch is off.
    case off
    /// No enabled server under Settings → Usenet.
    case needsProvider
    /// No enabled indexer.
    case needsIndexer

    var message: String {
        switch self {
        case .ready:
            return L10n.string("fork_usenet_ready", fallback: "Ready")
        case .off:
            return L10n.string("fork_usenet_off", fallback: "Off. Turn on Built-in Usenet to search your indexers.")
        case .needsProvider:
            return L10n.string("fork_usenet_needs_enabled_server",
                               fallback: "Add a server under Settings → Usenet, or turn one on.")
        case .needsIndexer:
            return L10n.string("fork_usenet_needs_indexer", fallback: "Add an indexer below.")
        }
    }

    /// The same answer on the stream list, which points to where it is fixed.
    var streamListMessage: String {
        switch self {
        case .ready:
            return L10n.string("fork_usenet_ready", fallback: "Ready")
        case .off:
            return L10n.string("flownet_details_usenet_off",
                               fallback: "Turn on Built-in Usenet in Settings → Integrations → Usenet.")
        case .needsProvider:
            return L10n.string("flownet_details_usenet_needs_server",
                               fallback: "Add a server under Settings → Usenet, or turn one on.")
        case .needsIndexer:
            return L10n.string("flownet_details_usenet_needs_indexer",
                               fallback: "Turn on an indexer in Settings → Integrations → Usenet.")
        }
    }
}
