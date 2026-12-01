import Foundation

// Fork addition (Chav1a/NuvioTVOS): a Swift port of official NuvioTV's
// core/usenet/NewznabProtocol.kt and UsenetReleaseLabels.kt. Patterns and decisions are kept
// verbatim so results match Android TV's for the same indexers. See FORK.md.

struct UsenetSearchRequest: Hashable, Sendable {
    var imdbId: String? = nil
    var tmdbId: String? = nil
    var tvdbId: String? = nil
    var title: String? = nil
    /// Set when it differs from [title]: releases of foreign titles are often posted under it.
    var originalTitle: String? = nil
    /// A movie's other names, its alternative titles and translations; nil when unknown.
    var otherTitles: [String]? = nil
    var year: Int? = nil
    /// A series' searched season's first air year, and the year it last aired.
    var seasonYear: Int? = nil
    var lastYear: Int? = nil
    /// A series' origin countries (US, GB), which some release names give, as in The.Office.US.
    var countries: Set<String> = []
    /// Other series of its name; nil when unknown.
    var namesakes: [UsenetNamesake]? = nil
    /// A series' vote count, which a namesake's is weighed against.
    var votes: Int? = nil
    var season: Int? = nil
    var episode: Int? = nil
    var series = false
}

/// Another series of a series' name: its first air year, origin countries and vote count.
struct UsenetNamesake: Hashable, Sendable {
    var year: Int?
    var countries: Set<String> = []
    var votes: Int = 0
}

struct NewznabCapabilities: Codable, Hashable, Sendable {
    var movieParams: Set<String> = ["imdbid"]
    var tvParams: Set<String> = ["imdbid", "season", "ep"]
    var searchAvailable = true
    var limit = 100
}

/// One result of an indexer search. What filtering and sorting read is parsed once, here.
struct BuiltInUsenetRelease: Hashable, Sendable {
    let title: String
    let nzbUrl: String
    let size: Int64
    let publishedAt: Int64
    var indexerId: String
    var indexerName: String
    let passworded: Bool

    let resolution: Int
    let rankingFacts: StreamRankingFacts
    let labels: UsenetReleaseLabels
    let lowQuality: Bool
    /// The seasons of a whole-season release (S01, Season 2, S01-S03); empty for an episode or a movie.
    let packSeasons: [Int]
    /// A whole Blu-ray or DVD (disc folder or ISO).
    let fullDisc: Bool
    /// A whole Blu-ray's label on its result; nil for anything else, DVDs among them.
    let blurayLabel: String?

    private static let resolutionPattern = BuiltInRegex("(?i)(?<!\\d)(2160|1080|720|480|360)p?(?!\\d)")
    private static let fourK = BuiltInRegex("(?i)\\b4k\\b")
    private static let lowQualityPattern = BuiltInRegex("(?i)(?:^|[ ._-])(?:cam|hdcam|telesync|telecine|hdts|ts|tc|scr|dvdscr)(?:$|[ ._-])")
    private static let fullDiscPattern = BuiltInRegex("(?i)(?:^|[ ._(\\[-])(?:complete[ ._-]+(?:uhd[ ._-]+)?(?:blu-?ray|bd|dvd|mpeg)|bd(?:25|50|66|100)|bdmv|dvd[59]|iso)(?:$|[ ._)\\]-])")
    // Remuxes, encodes and rips of a disc are single videos, even when named after it.
    private static let dvdPattern = BuiltInRegex("(?i)(?:^|[ ._(\\[-])(?:dvd[59r]?|complete[ ._-]+dvd)(?:$|[ ._)\\]-])")
    private static let isoPattern = BuiltInRegex("(?i)(?:^|[ ._(\\[-])iso(?:$|[ ._)\\]-])")
    private static let uhdPattern = BuiltInRegex("(?i)(?:^|[ ._(\\[-])uhd(?:$|[ ._)\\]-])")
    private static let notDisc = BuiltInRegex("(?i)(?:^|[ ._-])(?:remux|[xh][ .]?26[45]|av1|re-?encode|[a-z]*rip|web-?dl)(?:$|[ ._-])")

    init(title: String, nzbUrl: String, size: Int64 = 0, publishedAt: Int64 = 0, indexerId: String = "",
         indexerName: String = "", passworded: Bool = false) {
        self.title = title
        self.nzbUrl = nzbUrl
        self.size = size
        self.publishedAt = publishedAt
        self.indexerId = indexerId
        self.indexerName = indexerName
        self.passworded = passworded
        let pixels = Self.resolutionPattern.first(title).flatMap { Int($0.group(1)) } ?? (Self.fourK.contains(title) ? 2160 : 0)
        resolution = pixels
        rankingFacts = StreamRankingFacts.parse(title)
        labels = UsenetReleaseLabels.parse(title)
        lowQuality = Self.lowQualityPattern.contains(title)
        packSeasons = NewznabProtocol.packSeasons(title)
        let disc = Self.fullDiscPattern.contains(title) && !Self.notDisc.contains(title)
        fullDisc = disc
        if !disc || Self.dvdPattern.contains(title) {
            blurayLabel = nil
        } else {
            let uhd = pixels >= 2160 || Self.uhdPattern.contains(title)
            blurayLabel = (uhd ? "UHD BLU-RAY" : "BLU-RAY") + (Self.isoPattern.contains(title) ? " ISO" : "")
        }
    }

    /// The size of one episode of a season pack, given each season's episode count; the release size
    /// otherwise, and when a season of the pack has no count.
    func episodeSize(_ seasonEpisodes: [Int: Int]?) -> Int64 {
        guard !packSeasons.isEmpty, let seasonEpisodes, size > 0 else { return size }
        var episodes = 0
        for season in packSeasons {
            guard let count = seasonEpisodes[season], count > 0 else { return size }
            episodes += count
        }
        return size / Int64(episodes)
    }

    func with(indexerId: String, indexerName: String) -> BuiltInUsenetRelease {
        var copy = self
        copy.indexerId = indexerId
        copy.indexerName = indexerName
        return copy
    }
}

/// [items] counts the page's items, usable or not; [total] is nil when the indexer reports none.
struct NewznabPage {
    var releases: [BuiltInUsenetRelease]
    var total: Int?
    var items: Int
}

/// The indexer reported its request or download quota as spent (Newznab 429/500/501).
struct NewznabQuotaError: Error {}
/// The indexer accepted the request but not its search parameters (Newznab 200-203).
struct NewznabUnsupportedSearchError: Error {}
/// The indexer rejected the API key or account (Newznab 100-102).
struct NewznabAuthError: Error {}
/// Any other unreadable answer. Never carries the response or the URL: both can hold the key.
struct NewznabResponseError: Error {}

/// Protocol functions never include credentials in errors.
enum NewznabProtocol {
    // MARK: URLs

    static func apiURL(_ indexer: UsenetIndexer, action: String) -> URLComponents? {
        guard let url = URL(string: indexer.endpoint), var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.setQuery("apikey", indexer.apiKey)
        components.setQuery("t", action)
        components.setQuery("o", "xml")
        return components
    }

    /// [wholeSeason] drops the episode from an ID search so one request covers a season.
    static func searchURL(_ indexer: UsenetIndexer, _ request: UsenetSearchRequest, _ caps: NewznabCapabilities,
                          offset: Int = 0, wholeSeason: Bool = false) -> URL? {
        let params = request.series ? caps.tvParams : caps.movieParams
        guard var builder = apiURL(indexer, action: request.series ? "tvsearch" : "movie") else { return nil }
        var idParam: (String, String)?
        if request.series && !(params.contains("season") && params.contains("ep")) {
            idParam = nil
        } else if let imdb = request.imdbId, params.contains("imdbid") {
            idParam = ("imdbid", imdb.hasPrefix("tt") ? String(imdb.dropFirst(2)) : imdb)
        } else if request.series, let tvdb = request.tvdbId, params.contains("tvdbid") {
            // TVDB is the TV identifier Newznab indexers support most widely.
            idParam = ("tvdbid", tvdb)
        } else if let tmdb = request.tmdbId, params.contains("tmdbid") {
            idParam = ("tmdbid", tmdb)
        }
        // Season-wide text searches are too broad to share between episodes.
        if wholeSeason && (!request.series || idParam == nil) { return nil }
        if let idParam {
            builder.setQuery(idParam.0, idParam.1)
        } else {
            // Query the way release names are spelled: "Amélie" and "Marvel's" are posted as Amelie and Marvels.
            guard let raw = request.title else { return nil }
            let title = nonWord.replacing(releaseSpelling(raw), with: " ").trimmingCharacters(in: .whitespaces)
            guard !title.isEmpty else { return nil }
            if !params.contains("q") {
                if !caps.searchAvailable { return nil }
                builder.setQuery("t", "search")
            }
            var query = title
            if request.series, let season = request.season, let episode = request.episode {
                query += String(format: " S%02dE%02d", season, episode)
            }
            builder.setQuery("q", query)
            if !request.series, let year = request.year, params.contains("year") {
                builder.setQuery("year", String(year))
            }
        }
        if request.series {
            // Never turn an episode lookup into an unbounded whole-series ID lookup.
            guard let season = request.season, let episode = request.episode else { return nil }
            if idParam != nil && !(params.contains("season") && params.contains("ep")) { return nil }
            if params.contains("season") { builder.setQuery("season", String(season)) }
            if params.contains("ep") && !wholeSeason { builder.setQuery("ep", String(episode)) }
        }
        builder.setQuery("cat", request.series ? "5000" : "2000")
        builder.setQuery("limit", String(min(max(caps.limit, 1), 100)))
        builder.setQuery("offset", String(offset))
        return builder.url
    }

    /// Whether [url] names the content by id rather than by title.
    static func isIdSearch(_ url: URL) -> Bool {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return items.contains { ["imdbid", "tvdbid", "tmdbid"].contains($0.name) && $0.value != nil }
    }

    // MARK: XML

    static func capabilities(_ xml: String) throws -> NewznabCapabilities {
        let root = try document(xml)
        guard root.localName == "caps" else { throw NewznabResponseError() }
        func params(_ tag: String) -> Set<String> {
            guard let element = root.descendants(qualified: tag).first, element.attributes["available"] == "yes" else { return [] }
            return Set((element.attributes["supportedParams"] ?? "").split(separator: ",", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces).lowercased() })
        }
        let limits = root.descendants(qualified: "limits").first
        let search = root.descendants(qualified: "search").first
        let limit = limits?.attributes["max"].flatMap { Int($0) }.map { min(max($0, 1), 100) } ?? 100
        return NewznabCapabilities(movieParams: params("movie-search"), tvParams: params("tv-search"),
                                   searchAvailable: search?.attributes["available"] == "yes", limit: limit)
    }

    static func releases(_ xml: String, indexer: UsenetIndexer) throws -> NewznabPage {
        let root = try document(xml)
        guard root.localName == "rss" else { throw NewznabResponseError() }
        let items = root.descendants(qualified: "item")
        let base = URL(string: indexer.endpoint)
        let results: [BuiltInUsenetRelease] = items.compactMap { item in
            func text(_ tag: String) -> String {
                (item.descendants(qualified: tag).first?.textContent ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            }
            var attributes: [String: String] = [:]
            for attr in item.descendants(local: "attr") {
                let name = (attr.attributes["name"] ?? "").lowercased()
                attributes[name] = attr.attributes["value"] ?? ""
            }
            let enclosures = item.descendants(qualified: "enclosure")
            let enclosure = enclosures.first { ($0.attributes["type"] ?? "").range(of: "nzb", options: .caseInsensitive) != nil }
            var download = enclosure?.attributes["url"].flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
            if download == nil {
                let link = text("link")
                if !link.isEmpty && enclosures.isEmpty { download = link }
            }
            guard let download, let resolved = URL(string: download, relativeTo: base)?.absoluteURL,
                  let scheme = resolved.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
            let title = text("title")
            guard !title.isEmpty else { return nil }
            let published = [attributes["usenetdate"], text("pubDate")].compactMap { $0 }.lazy.compactMap(parseDate).first ?? 0
            let size = Int64(attributes["size"] ?? "") ?? enclosure?.attributes["length"].flatMap { Int64($0) } ?? 0
            let password = (attributes["password"] ?? "").lowercased()
            return BuiltInUsenetRelease(title: title, nzbUrl: resolved.absoluteString, size: max(0, size), publishedAt: published,
                                        indexerId: indexer.id, indexerName: indexer.name,
                                        passworded: ["1", "2", "true", "yes"].contains(password))
        }
        let response = root.descendants(local: "response").first
        return NewznabPage(releases: results, total: response?.attributes["total"].flatMap { Int($0) }, items: items.count)
    }

    private static let rfc1123: [DateFormatter] = ["EEE, dd MMM yyyy HH:mm:ss zzz", "EEE, d MMM yyyy HH:mm:ss Z",
                                                    "dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss Z"].map {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = $0
        return formatter
    }

    static func parseDate(_ value: String) -> Int64? {
        let text = value.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        for formatter in rfc1123 { if let date = formatter.date(from: text) { return Int64(date.timeIntervalSince1970 * 1000) } }
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: text) { return Int64(date.timeIntervalSince1970 * 1000) }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: text) { return Int64(date.timeIntervalSince1970 * 1000) }
        if let number = Int64(text), number > 0, number < Int64.max / 1000 {
            return number < 100_000_000_000 ? number * 1000 : number
        }
        return nil
    }

    /// Checks the answer to a key check's search. Results accept the key, and so does a search refused
    /// only for its parameters (Newznab 200-203). Anything else, such as a login page, fails.
    static func requireSearchAnswer(_ xml: String) throws {
        let root: NewznabXMLNode
        do { root = try document(xml) } catch is NewznabUnsupportedSearchError { return }
        guard root.localName == "rss" else { throw NewznabResponseError() }
    }

    /// Some indexers pair an HTTP error status with a Newznab quota or authentication error document.
    static func throwIfKnownError(_ xml: String) throws {
        do { _ = try document(xml) }
        catch let error as NewznabQuotaError { throw error }
        catch let error as NewznabAuthError { throw error }
        catch {}
    }

    private static func document(_ xml: String) throws -> NewznabXMLNode {
        guard xml.range(of: "<!DOCTYPE", options: .caseInsensitive) == nil,
              xml.range(of: "<!ENTITY", options: .caseInsensitive) == nil,
              let root = NewznabXMLNode.parse(Data(xml.utf8)) else { throw NewznabResponseError() }
        if root.localName == "error" {
            let code = root.attributes["code"] ?? ""
            if ["429", "500", "501"].contains(code) { throw NewznabQuotaError() }
            if ["100", "101", "102"].contains(code) { throw NewznabAuthError() }
            if ["200", "201", "202", "203"].contains(code) { throw NewznabUnsupportedSearchError() }
            throw NewznabResponseError()
        }
        return root
    }

    // MARK: Matching

    private static func contradictsYear(_ release: String, year: Int, titleWords: [String]) -> Bool {
        let years = releaseYear.all(release).map { $0.group(1) }
        return !years.contains { Int($0).map { (year - 1...year + 1).contains($0) } ?? false } && years.contains { !titleWords.contains($0) }
    }

    /// The request's titles as release names spell them, umlauts both ways.
    private static func titleVariants(_ request: UsenetSearchRequest) -> [[String]] {
        var seen = Set<String>()
        var result: [[String]] = []
        for name in [request.title, request.originalTitle].compactMap({ $0 }) {
            for variant in [words(name), words(name, umlauts: false)] where !variant.isEmpty && seen.insert(variant).inserted {
                result.append(variant.components(separatedBy: " "))
            }
        }
        return result
    }

    /// Aggregators may fall back to text search. Reject contradictory filename metadata.
    /// [requireNumbering] rejects unnumbered series releases, which only an episode search vouches for.
    static func matches(_ release: BuiltInUsenetRelease, _ request: UsenetSearchRequest, idSearch: Bool,
                        requireNumbering: Bool = false) -> Bool {
        let titles = titleVariants(request)
        if !idSearch {
            let name = words(release.title).components(separatedBy: " ")
            guard let title = titles.first(where: { isNamedAs(name, $0, series: request.series) }) else { return false }
            if !request.series, let year = request.year, contradictsYear(release.title, year: year, titleWords: title) { return false }
        } else if !request.series, let year = request.year,
                  // Indexers mis-tag IDs too: a 2011 sequel filed under the 2001 film. The name's year decides.
                  contradictsYear(release.title, year: year, titleWords: titles.flatMap { $0 }) {
            return false
        }
        if request.series {
            let episodes = episodePatterns.flatMap { $0.all(release.title) }
            if !episodes.isEmpty {
                guard let episode = request.episode else { return false }
                return episodes.contains { match in
                    Int(match.group(1)) == request.season && names(episode, match, release.title)
                }
            }
            // A pack's seasons, ranges spanned (S01-S10 holds S05).
            if !release.packSeasons.isEmpty { return request.season.map(release.packSeasons.contains) ?? false }
            // Obfuscated ID-matched releases rely on the engine's file selection.
            return idSearch && !requireNumbering
        }
        return true
    }

    /// The [releases] of a movie's ID search that are of [movie], by the year and the title their names give.
    static func idResultsOf(_ movie: UsenetSearchRequest, _ releases: [BuiltInUsenetRelease]) -> [BuiltInUsenetRelease] {
        let ofYear = releases.filter { matches($0, movie, idSearch: true) }
        guard let others = movie.otherTitles else { return ofYear }
        let own = nameWords([movie.title, movie.originalTitle].compactMap { $0 })
        guard !own.isEmpty else { return ofYear }
        var names = own
        for name in nameWords(others) where !names.contains(name) { names.append(name) }
        return ofYear.filter { release in
            let title = titleWords(release.title)
            return title.isEmpty
                || names.contains { name in title.filter(name.contains).count * 2 > name.count }
                || own.contains { name in title.filter(name.contains).count * 2 > title.count }
        }
    }

    /// The [releases] of a series' episode that its name does not give to another series of its name.
    static func seriesResultsOf(_ show: UsenetSearchRequest, _ releases: [BuiltInUsenetRelease]) -> [BuiltInUsenetRelease] {
        guard show.year != nil else { return releases }
        let titles = titleVariants(show)
        return releases.filter { seriesName($0, show, titles) != .another }
    }

    /// Drops bare names of an older, far better known series of the same name (see the Kotlin doc).
    static func withoutNamesakeReleases(_ show: UsenetSearchRequest, _ releases: [BuiltInUsenetRelease]) -> [BuiltInUsenetRelease] {
        guard let year = show.year, let votes = show.votes else { return releases }
        let newer = (show.namesakes ?? []).contains {
            guard let other = $0.year else { return false }
            return other < year && $0.votes >= minNamesakeVotes && Int64($0.votes) >= Int64(votes) * Int64(namesakeVoteRatio)
        }
        guard newer else { return releases }
        let titles = titleVariants(show)
        var names: [String: SeriesName] = [:]
        for release in releases { names[release.nzbUrl] = seriesName(release, show, titles) }
        guard names.values.contains(.own) else { return releases }
        return releases.filter { names[$0.nzbUrl] != .bare }
    }

    /// Whether [name] is [title] as release names spell both: Marvel's Daredevil is Marvels Daredevil.
    static func sameName(_ name: String?, _ title: String) -> Bool {
        guard let name else { return false }
        let spelled = words(name)
        return !spelled.isEmpty && spelled == words(title)
    }

    private enum SeriesName { case own, dated, bare, another, unknown }

    private static func seriesName(_ release: BuiltInUsenetRelease, _ show: UsenetSearchRequest, _ titles: [[String]]) -> SeriesName {
        let name = words(release.title).components(separatedBy: " ").filter { !$0.isEmpty }
        let own = Set(titles.flatMap { $0 })
        let marker = name.firstIndex { episodeNumber.matchesWhole($0) || $0 == "season" } ?? -1
        let head: [String] = marker >= 0 ? Array(name[0..<marker])
            : Array(name.prefix { !releaseTags.contains($0) && !resolutionWord.matchesWhole($0) })
        func yearAt(_ i: Int) -> Int? {
            guard i >= 0, i < name.count, yearPattern.matchesWhole(name[i]), !own.contains(name[i]) else { return nil }
            let next = i + 1 < name.count ? name[i + 1] : nil
            if let next, yearPattern.matchesWhole(next) { return nil }
            if i > 0 && yearPattern.matchesWhole(name[i - 1]) && !own.contains(name[i - 1]) { return nil }
            let date = next.map(dayOrMonth.matchesWhole) == true && (i + 2 < name.count && dayOrMonth.matchesWhole(name[i + 2]))
            return date ? nil : Int(name[i])
        }
        let titleYears = head.indices.compactMap(yearAt)
        var years = titleYears
        if marker >= 0 {
            var next = marker
            while next < name.count && episodeNumber.matchesWhole(name[next]) { next += 1 }
            if let year = yearAt(next) { years.append(year) }
        }
        let countries = head.filter { !own.contains($0) }.compactMap { countryTags[$0] }
        let first = show.year
        func fits(_ year: Int) -> Bool {
            guard let first else { return true }
            if let seasonYear = show.seasonYear { return [first, seasonYear].contains { abs(year - $0) <= 1 } }
            return year >= first - 1 && (show.lastYear.map { year <= max($0, first) + 1 } ?? true)
        }
        let countryOwn = countries.contains { show.countries.contains($0) }
        let anotherYear = !years.isEmpty && !years.contains(where: fits) && release.packSeasons.count <= 1
        let anotherCountry = !countries.isEmpty && !countryOwn && !show.countries.isEmpty && !(show.namesakes ?? []).isEmpty
        if anotherYear || anotherCountry { return .another }
        if !titles.contains(where: { isNamedAs(name, $0, series: true) }) { return .unknown }
        if titleYears.contains(where: fits) || countryOwn { return .own }
        if !years.isEmpty { return .dated }
        return .bare
    }

    /// The words of each of [names] as releases spell them, articles left out.
    private static func nameWords(_ names: [String]) -> [Set<String>] {
        var result: [Set<String>] = []
        for name in names {
            let latinOnly = String(String.UnicodeScalarView(name.unicodeScalars.filter { $0.value < 128 || !$0.properties.isAlphabetic }))
            for variant in [words(name), words(name, umlauts: false), words(latinOnly)] {
                let set = Set(variant.components(separatedBy: " ").filter { !$0.isEmpty && !articles.contains($0) })
                guard set.contains(where: { $0.contains(where: \.isLetter) }), !result.contains(set) else { continue }
                result.append(set)
            }
        }
        return result
    }

    /// The words of the title a release name gives before its year or first tag, articles left out.
    private static func titleWords(_ release: String) -> Set<String> {
        guard releaseYear.contains(release) else { return [] }
        let all = words(release).components(separatedBy: " ")
        return Set(all.prefix { !$0.isEmpty && !releaseTags.contains($0) && !releaseMarker.matchesWhole($0) }
            .filter { !articles.contains($0) })
    }

    /// Whether release [name] is named after [title] rather than after another title that contains it.
    private static func isNamedAs(_ name: [String], _ title: [String], series: Bool) -> Bool {
        guard name.count >= title.count else { return false }
        for i in 0...(name.count - title.count) {
            guard Array(name[i..<(i + title.count)]) == title else { continue }
            let before = name[0..<i]
            let leading = series
                ? !before.contains(where: episodeNumber.matchesWhole) && (title.count > 1 || before.isEmpty || before.contains { !articles.contains($0) })
                : before.allSatisfy(articles.contains)
            let after = Array(name[(i + title.count)...])
            let marker = after.firstIndex { releaseTags.contains($0) || releaseMarker.matchesWhole($0) } ?? -1
            let trailing = marker == 0 || after.isEmpty || (!series && marker > 0 && yearPattern.matchesWhole(after[marker]))
            if leading && trailing { return true }
        }
        return false
    }

    // MARK: Episodes and packs

    static let nonWord = BuiltInRegex("[^\\p{L}\\p{N}]+")
    private static let apostrophes = BuiltInRegex("['’‘`´ʼ]")
    private static let releaseYear = BuiltInRegex("(?<![\\p{L}\\p{N}])((?:19|20)\\d{2})(?![\\p{L}\\p{N}])")
    /// The episodes after the first: E02E03 lists them, -E03 or -03 spans a range.
    private static let moreEpisodesPattern = "((?:(?:[ ._]*E|[ ._]*-[ ._]*E?)\\d{1,3})+(?=$|[ ._-]))?"
    private static let episodePatterns = [
        BuiltInRegex("(?i)S(\\d{1,3})[ ._-]*E(\\d{1,3})(?!\\d)\(moreEpisodesPattern)"),
        BuiltInRegex("(?i)(?<!\\d)(\\d{1,2})x(\\d{1,3})(?!\\d)\(moreEpisodesPattern)"),
    ]
    private static let releaseTag = BuiltInRegex("(?i)(?:^|[ ._-])(?:(?:2160|1080|720|576|480)[pi]|4k|uhd|web-?dl|web-?rip|blu-?ray|bdrip|hdtv|remux|" +
        "[xh][ .]?26[45]|hevc|proper|repack)(?=$|[ ._-])")
    private static let nextEpisode = BuiltInRegex("(?i)([ ._]*-[ ._]*E?|[ ._]*E)(\\d{1,3})")
    /// An episode named by the time it shows, as in S01E04-10-00.A.M.
    private static let clockName = BuiltInRegex("(?i)^[ ._-]*\\d{1,2}[ ._:-]\\d{2}[ ._-]*[AP]\\.?M(?![A-Z])")
    // The separator after the number is not consumed, so S01-S03 names both seasons.
    private static let seasonPattern = BuiltInRegex("(?i)(?:^|[ ._-])(?:S|Season[ ._-]*)(\\d{1,3})(?=$|[ ._-])")
    /// A hyphen between two seasons spans the ones between, as in S01-S03, S01-03 or Season 1-3.
    private static let seasonRange = BuiltInRegex("(?i)(?:^|[ ._-])(?:S|Season[ ._-]*)(\\d{1,3})[ ._]*-[ ._]*(?:S|Season[ ._-]*)?(\\d{1,3})(?=$|[ ._-])")
    private static let maxSeasonSpan = 50

    /// A one-episode title with its episode left out, and that episode: an upload's other episodes share the first.
    static func episodeTemplate(_ title: String) -> (String, Int)? {
        let found = episodePatterns.flatMap { $0.all(title) }
        guard found.count == 1, let match = found.first, moreEpisodes(match, title).isEmpty else { return nil }
        // The episode's own name, between its number and the first technical tag, differs per episode.
        let rest = String(title[match.range.upperBound...])
        let tags = releaseTag.first(rest).map { String(rest[$0.range.lowerBound...]) } ?? rest
        guard let season = Int(match.group(1)), let episode = Int(match.group(2)) else { return nil }
        return (String(title[..<match.range.lowerBound]) + "S\(season)E?" + tags, episode)
    }

    /// The seasons a release title names without naming an episode: a season pack.
    static func packSeasons(_ title: String) -> [Int] {
        if episodePatterns.contains(where: { $0.contains(title) }) { return [] }
        var seasons: [Int] = []
        func add(_ value: Int) { if !seasons.contains(value) { seasons.append(value) } }
        for match in seasonRange.all(title) {
            guard let first = Int(match.group(1)), let last = Int(match.group(2)) else { continue }
            if last > first && last - first < maxSeasonSpan { (first...last).forEach(add) } else { add(first); add(last) }
        }
        for match in seasonPattern.all(title) { if let value = Int(match.group(1)) { add(value) } }
        return seasons
    }

    /// Whether a release numbered by [match] in [title] holds [episode]; only a hyphen spans a range.
    private static func names(_ episode: Int, _ match: BuiltInRegex.Match, _ title: String) -> Bool {
        guard var previous = Int(match.group(2)) else { return false }
        if episode == previous { return true }
        for (number, ranged) in moreEpisodes(match, title) {
            if episode == number || (ranged && (previous...number).contains(episode)) { return true }
            previous = number
        }
        return false
    }

    /// The episodes [match] numbers after its first, and whether a hyphen spans to each.
    private static func moreEpisodes(_ match: BuiltInRegex.Match, _ title: String) -> [(Int, Bool)] {
        let first = match.group(2)
        let more = match.group(3)
        if let end = match.groupRanges[2]?.upperBound, clockName.contains(String(title[end...])) { return [] }
        guard var previous = Int(first) else { return [] }
        var episodes: [(Int, Bool)] = []
        for next in nextEpisode.all(more) {
            let separator = next.group(1)
            guard let number = Int(next.group(2)) else { break }
            let marked = separator.range(of: "E", options: .caseInsensitive) != nil
            if number <= previous || (!marked && next.group(2).count < first.count) { break }
            episodes.append((number, separator.contains("-")))
            previous = number
        }
        return episodes
    }

    private static let articles: Set<String> = ["the", "a", "an"]
    private static let yearPattern = BuiltInRegex("(?:19|20)\\d{2}")
    /// A word of a release name that numbers its episode or season: S01E02, S01, E02, Ep02 or 1x02.
    private static let episodeNumber = BuiltInRegex("s\\d{1,3}(?:e\\d{1,4})*|e\\d{1,4}|ep\\d{1,4}|\\d{1,2}x\\d{1,3}")
    private static let resolutionWord = BuiltInRegex("\\d{3,4}[pi]|[48]k")
    private static let dayOrMonth = BuiltInRegex("\\d{1,2}")
    /// The country tags release names give a series, by its TMDB origin country.
    private static let countryTags = ["us": "US", "uk": "GB", "au": "AU", "ca": "CA", "nz": "NZ"]
    static let minNamesakeVotes = 10
    static let namesakeVoteRatio = 10
    private static let releaseMarker = BuiltInRegex("(?:19|20)\\d{2}|s\\d{1,3}(?:e\\d{1,4})*|e\\d{1,4}|\\d{1,2}x\\d{1,3}|" +
        "\\d{3,4}[pi]|[48]k|\\d{1,2}bit|season|complete")
    private static let releaseTags: Set<String> = ["german", "french", "truefrench", "vostfr", "ita", "italian", "spanish",
        "castellano", "latino", "multi", "dl", "dual", "dubbed", "subbed", "nordic", "dutch", "polish", "russian",
        "hindi", "korean", "japanese", "bluray", "bdrip", "brrip", "webrip", "web", "webdl", "hdtv", "hdrip",
        "dvdrip", "dvd", "remux", "uhd", "hdr", "hdr10", "dv", "dovi", "sdr", "x264", "x265", "h264", "h265",
        "hevc", "avc", "xvid", "av1", "imax", "extended", "unrated", "remastered", "proper", "repack", "internal",
        "limited", "directors", "uncut", "theatrical", "cam", "ts", "telesync", "hdcam", "dvdscr", "screener",
        "3d", "amzn", "nf", "dsnp", "hmax", "atvp", "us", "uk", "au", "ca", "nz"]

    // MARK: Spelling

    private static let umlautSpellings: [Character: String] = ["ä": "ae", "ö": "oe", "ü": "ue", "ø": "oe"]
    private static let letterSpellings: [Character: String] = ["ß": "ss", "æ": "ae", "œ": "oe", "ø": "o", "đ": "d", "ð": "d",
                                                               "ł": "l", "þ": "th", "ı": "i"]

    /// Spells [value] the way release names do: Latin letters without accents and no apostrophes.
    static func releaseSpelling(_ value: String, umlauts: Bool = true) -> String {
        var letters = ""
        for scalar in value.unicodeScalars {
            let character = Character(scalar)
            let lower = Character(String(character).lowercased())
            if let spelled = (umlauts ? umlautSpellings[lower] : nil) ?? letterSpellings[lower] {
                letters += scalar.properties.isUppercase ? spelled.prefix(1).uppercased() + spelled.dropFirst() : spelled
            } else {
                letters.unicodeScalars.append(scalar)
            }
        }
        // Only marks on Latin letters: in other scripts (kana voicing) they are part of the letter.
        let unaccented = withoutLatinMarks(letters.decomposedStringWithCanonicalMapping)
        return apostrophes.replacing(unaccented.precomposedStringWithCanonicalMapping, with: "")
    }

    private static func withoutLatinMarks(_ decomposed: String) -> String {
        var result = String.UnicodeScalarView()
        var afterLatin = false
        for scalar in decomposed.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .spacingMark, .enclosingMark:
                if !afterLatin { result.append(scalar) }
            default:
                afterLatin = isLatinLetter(scalar)
                result.append(scalar)
            }
        }
        return String(result)
    }

    /// Lowercase words of a title or release name, for comparing one with the other.
    static func words(_ value: String, umlauts: Bool = true) -> String {
        let spelled = releaseSpelling(value, umlauts: umlauts).lowercased().replacingOccurrences(of: "&", with: " and ")
        return nonWord.replacing(spelled, with: " ").trimmingCharacters(in: .whitespaces)
    }

    /// Whether [value] has a Latin letter, the script indexers search and name releases in.
    static func hasLatinLetter(_ value: String) -> Bool { value.unicodeScalars.contains(where: isLatinLetter) }

    /// Latin script by block (Swift has no script property): Basic Latin through Latin Extended-B,
    /// IPA, Latin Extended Additional, -C, -D, -E and fullwidth Latin.
    private static func isLatinLetter(_ scalar: Unicode.Scalar) -> Bool {
        guard scalar.properties.isAlphabetic else { return false }
        switch scalar.value {
        case 0x41...0x5A, 0x61...0x7A, 0xAA, 0xBA, 0xC0...0x24F, 0x250...0x2AF, 0x1D00...0x1D7F,
             0x1E00...0x1EFF, 0x2C60...0x2C7F, 0xA720...0xA7FF, 0xAB30...0xAB6F, 0xFF21...0xFF3A, 0xFF41...0xFF5A:
            return scalar.value != 0xD7 && scalar.value != 0xF7
        default: return false
        }
    }

    // MARK: Deduplication, filters and sorting

    /// Keeps one copy of a release found by several indexers: the one from the indexer listed first
    /// (highest priority, then the user's order) that passes the filters. Names ignore case and punctuation.
    static func withoutDuplicates(_ releases: [BuiltInUsenetRelease], _ config: BuiltInUsenetConfiguration,
                                  now: Int64 = BuiltInClock.nowMs(),
                                  seasonEpisodes: [Int: Int]? = nil) -> [BuiltInUsenetRelease] {
        let position = indexerPositions(config)
        var groups: [String: [BuiltInUsenetRelease]] = [:]
        var keys: [String] = []
        for release in releases {
            let name = nonWord.replacing(release.title.lowercased(), with: " ").trimmingCharacters(in: .whitespaces)
            if groups[name] == nil { keys.append(name) }
            groups[name, default: []].append(release)
        }
        return keys.compactMap { key in
            let copies = groups[key] ?? []
            // A preferred copy hidden by a filter (no size, passworded) must not hide the others.
            let passing = copies.filter { !filtered([$0], config, now: now, seasonEpisodes: seasonEpisodes).isEmpty }
            let pool = passing.isEmpty ? copies : passing
            return pool.min { (position[$0.indexerId] ?? Int.max) < (position[$1.indexerId] ?? Int.max) }
        }
    }

    /// Each indexer's position in the configuration's list. A saved configuration lists indexers by
    /// priority (1 first), then in the user's order within a priority (`normalized()`), so a lower
    /// position ranks first. An id listed twice keeps its first position.
    private static func indexerPositions(_ config: BuiltInUsenetConfiguration) -> [String: Int] {
        var positions: [String: Int] = [:]
        for (index, indexer) in config.indexers.enumerated() where positions[indexer.id] == nil {
            positions[indexer.id] = index
        }
        return positions
    }

    private static func filtered(_ releases: [BuiltInUsenetRelease], _ config: BuiltInUsenetConfiguration, now: Int64,
                                 seasonEpisodes: [Int: Int]?) -> [BuiltInUsenetRelease] {
        releases.filter {
            let size = $0.episodeSize(seasonEpisodes)
            return !$0.passworded && (!config.excludeLowQuality || !$0.lowQuality) && (!config.excludeFullDisc || !$0.fullDisc) &&
                (config.minResolution == 0 || $0.resolution >= config.minResolution) &&
                (config.maxSizeGb == 0 || (1...Int64(config.maxSizeGb) * 1024 * 1024 * 1024).contains(size)) &&
                (config.maxAgeDays == 0 || ($0.publishedAt > 0 && now - $0.publishedAt <= Int64(config.maxAgeDays) * 86_400_000))
        }
    }

    /// Filters, then sorts with the ranking profile, or the plain sort when there is none, and cuts
    /// to the result limit. [rank] orders first (0 before 1 before 2), so releases known to play are
    /// never the ones cut and unplayable ones are cut first.
    static func arrange(_ releases: [BuiltInUsenetRelease], _ config: BuiltInUsenetConfiguration,
                        now: Int64 = BuiltInClock.nowMs(), seasonEpisodes: [Int: Int]? = nil, series: Bool = false,
                        rank: (BuiltInUsenetRelease) -> Int = { _ in 0 }) -> [BuiltInUsenetRelease] {
        let position = indexerPositions(config)
        let passing = filtered(releases, config, now: now, seasonEpisodes: seasonEpisodes)
        if let profile = config.ranking.profile(), let engine = try? StreamRankingEngines.get(profile) {
            let useLanguages = !profile.preferredLanguages.isEmpty || profile.rules.contains { rule in
                rule.enabled && rule.conditions.contains { $0.field == .LANGUAGE }
            }
            var seen = Set<String>()
            let candidates: [StreamRankingCandidate<BuiltInUsenetRelease>] = passing.compactMap { release in
                guard seen.insert(release.nzbUrl).inserted else { return nil }
                let perEpisodeKnown = release.packSeasons.isEmpty || release.packSeasons.allSatisfy { (seasonEpisodes?[$0] ?? 0) > 0 }
                var facts = release.rankingFacts
                facts.knownLanguages = useLanguages ? release.rankingFacts.languages : nil
                let size = release.episodeSize(seasonEpisodes)
                facts.sizeBytes = size > 0 && perEpisodeKnown ? size : nil
                facts.publishedAt = release.publishedAt > 0 ? release.publishedAt : nil
                facts.indexer = release.indexerName
                facts.mediaType = series ? "series" : "movie"
                return StreamRankingCandidate(value: release, facts: facts, key: release.nzbUrl,
                                              reliability: rank(release), indexerOrder: position[release.indexerId] ?? Int.max)
            }
            return Array(engine.rank(candidates, now: now).prefix(config.resultLimit).map(\.candidate.value))
        }
        func order(_ release: BuiltInUsenetRelease) -> Int { position[release.indexerId] ?? Int.max }
        func smallest(_ release: BuiltInUsenetRelease) -> Int64 {
            let size = release.episodeSize(seasonEpisodes)
            return size > 0 ? size : Int64.max
        }
        let sorted = passing.sorted { a, b in
            let ra = rank(a), rb = rank(b)
            if ra != rb { return ra < rb }
            switch config.sort {
            case .QUALITY: if a.resolution != b.resolution { return a.resolution > b.resolution }
            case .LARGEST:
                let sa = a.episodeSize(seasonEpisodes), sb = b.episodeSize(seasonEpisodes)
                if sa != sb { return sa > sb }
            case .SMALLEST:
                let sa = smallest(a), sb = smallest(b)
                if sa != sb { return sa < sb }
            case .NEWEST: if a.publishedAt != b.publishedAt { return a.publishedAt > b.publishedAt }
            case .INDEXER: if order(a) != order(b) { return order(a) < order(b) }
            }
            if order(a) != order(b) { return order(a) < order(b) }
            if a.resolution != b.resolution { return a.resolution > b.resolution }
            let sa = a.episodeSize(seasonEpisodes), sb = b.episodeSize(seasonEpisodes)
            if sa != sb { return sa > sb }
            if a.title != b.title { return a.title < b.title }
            return a.nzbUrl < b.nzbUrl
        }
        var seen = Set<String>()
        return Array(sorted.filter { seen.insert($0.nzbUrl).inserted }.prefix(config.resultLimit))
    }
}

extension URLComponents {
    /// Replaces every value of [name] (okhttp's setQueryParameter).
    mutating func setQuery(_ name: String, _ value: String) {
        var items = (queryItems ?? []).filter { $0.name != name }
        items.append(URLQueryItem(name: name, value: value))
        queryItems = items
        // `+` would read as a space on the indexer's side.
        percentEncodedQuery = percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
    }
}

/// What a release's name says for its result's text, beyond its ranking facts
/// (official NuvioTV's UsenetReleaseLabels.kt).
struct UsenetReleaseLabels: Hashable, Sendable {
    let service: String?
    /// The best audio track it names, with its channels and Atmos: "TrueHD 7.1 Atmos".
    let audio: String?
    /// Language codes, upper case: EN, DE, MULTI.
    let languages: [String]
    let group: String?

    static func parse(_ title: String) -> UsenetReleaseLabels {
        let bounded = String(title.prefix(2048))
        let tagText = tags(bounded)
        // Case matters for iTunes: "iT" is its tag, "IT" or "ITA" Italian.
        let service = itunes.contains(tagText) ? "iTunes" : services.first { $0.1.contains(tagText) }?.0
        let languages = StreamRankingFacts.languagesOf(itunes.replacing(tagText, with: " "))
        let ordered = StreamRankingPresets.languages.filter(languages.contains) + languages.filter { !StreamRankingPresets.languages.contains($0) }.sorted()
        return UsenetReleaseLabels(service: service, audio: audio(tagText), languages: ordered.map { $0.uppercased() }, group: group(bounded))
    }

    /// ROEN for Movie.2024.BDRip.x264-ROEN-xpost; nil when the name ends in no group.
    static func group(_ title: String) -> String? {
        var name = trimEnd(extensionPattern.replacing(title.trimmingCharacters(in: .whitespaces), with: ""))
        while true {
            let shorter = trimEnd(repost.replacing(name, with: ""))
            if shorter == name { break }
            name = shorter
        }
        // A name ending in WEB-DL has no group.
        if name.lowercased().hasSuffix("web-dl") { return nil }
        return groupPattern.first(name)?.group(1)
    }

    private static func trimEnd(_ value: String) -> String {
        var copy = value
        while let last = copy.last, last == "-" || last == " " { copy.removeLast() }
        return copy
    }

    /// The name from its year, episode or resolution on; the whole name when it has none of them.
    static func tags(_ title: String) -> String {
        let starts = [
            yearTag.all(title).first { $0.range.lowerBound > title.startIndex }?.range.lowerBound,
            episodeTag.first(title)?.range.lowerBound,
            resolutionTag.first(title)?.range.lowerBound,
        ].compactMap { $0 }
        guard let start = starts.min() else { return title }
        return String(title[start...])
    }

    static func quality(_ quality: StreamReleaseQuality) -> String? {
        switch quality {
        case .REMUX: return "Remux"
        case .BLURAY: return "BluRay"
        case .WEB_DL: return "WEB-DL"
        case .WEBRIP: return "WEBRip"
        case .HDTV: return "HDTV"
        case .DVD: return "DVD"
        case .CAM: return "CAM"
        case .UNKNOWN: return nil
        }
    }

    /// Dolby Vision and the best HDR format named: "DV HDR10+".
    static func visual(_ visual: Set<String>) -> String? {
        let parts = [visual.contains("DV") ? "DV" : nil,
                     visual.contains("HDR10_PLUS") ? "HDR10+" : (visual.contains("HDR") ? "HDR" : nil)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    static func codec(_ codec: String) -> String? { codec == "UNKNOWN" ? nil : codec }

    /// The language codes joined, at most two: "EN+DE", or "EN+JA +5".
    static func languages(_ codes: [String]) -> String? {
        if codes.isEmpty { return nil }
        if codes.count <= 2 { return codes.joined(separator: "+") }
        return codes.prefix(2).joined(separator: "+") + " +\(codes.count - 2)"
    }

    private static func audio(_ tags: String) -> String? {
        var found: (String, BuiltInRegex.Match)?
        for (name, pattern) in codecs { if let match = pattern.first(tags) { found = (name, match); break } }
        var channels: String?
        if let match = found?.1, !match.group(1).isEmpty { channels = "\(match.group(1)).\(match.group(2))" }
        if channels == nil {
            channels = channelPattern.all(tags).map { "\($0.group(1)).\($0.group(2))" }.first(where: knownChannels.contains)
        }
        if channels == nil, let count = channelCount.first(tags) { channels = speakers[count.group(1)] }
        let parts = [found?.0, channels, atmos.contains(tags) ? "Atmos" : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    private static func token(_ value: String) -> BuiltInRegex { BuiltInRegex("(?i)(?<![a-z0-9])(?:\(value))(?![a-z0-9])") }
    private static let yearTag = BuiltInRegex("(?<![0-9a-zA-Z])(?:19|20)[0-9]{2}(?![0-9a-zA-Z])")
    private static let episodeTag = BuiltInRegex("(?i)(?<![a-z0-9])s[0-9]{1,3}(?:[ ._-]?e[0-9]{1,4})?(?![a-z0-9])")
    private static let resolutionTag = BuiltInRegex("(?i)(?<![0-9a-z])(?:2160|1440|1080|720|576|480|360)[pi](?![a-z0-9])|(?<![a-z0-9])(?:4k|uhd)(?![a-z0-9])")
    private static let itunes = BuiltInRegex("(?<![A-Za-z0-9])iT(?![A-Za-z0-9])")
    private static let extensionPattern = BuiltInRegex("(?i)\\.(?:mkv|mp4|m2ts|ts|nzb)$")
    private static let repost = BuiltInRegex("(?i)(?:-(?:xpost|repost|postbot|xsp|obfuscated|scrambled|asrequested|" +
        "alternativetorequested|rakuv[a-z0-9]*|buymore|4p|4planet|chamele0n|whiterev)|\\[[^\\]]{1,20}\\])$")
    private static let groupPattern = BuiltInRegex("(?i)-((?:D-Z0N3)|[a-z0-9][a-z0-9._]{1,31})$")
    private static let services: [(String, BuiltInRegex)] = [
        ("Prime", token("amzn")), ("Netflix", token("nf")), ("Apple TV+", token("atvp")),
        ("Disney+", token("dsnp")), ("Max", token("hmax|max")), ("Hulu", token("hulu")),
        ("Peacock", token("pcok")), ("Paramount+", token("pmtp")), ("Crunchyroll", token("cr")),
        ("Stan", token("stan")),
    ]
    private static func audioCodec(_ value: String) -> BuiltInRegex {
        BuiltInRegex("(?i)(?<![a-z0-9])(?:\(value))(?:[ ._-]?([1-8])[ ._]([0-2]))?(?![a-z0-9])")
    }
    private static let codecs: [(String, BuiltInRegex)] = [
        ("TrueHD", audioCodec("true[ ._-]?hd")),
        ("DTS:X", audioCodec("dts[ ._:-]?x")),
        ("DTS-HD MA", audioCodec("dts[ ._-]?hd[ ._-]?ma|dts[ ._-]?ma")),
        ("DTS-HD", audioCodec("dts[ ._-]?hd(?:[ ._-]?hra)?")),
        ("DD+", audioCodec("ddp|dd\\+|e[ ._-]?ac[ ._-]?3")),
        ("DD", audioCodec("dd|ac[ ._-]?3")),
        ("DTS", audioCodec("dts")),
        ("FLAC", audioCodec("flac")),
        ("LPCM", audioCodec("l?pcm")),
        ("AAC", audioCodec("aac")),
        ("Opus", audioCodec("opus")),
    ]
    private static let channelPattern = BuiltInRegex("(?<![0-9])(?<![0-9][ ._])([1-8])[ ._]([0-2])(?![0-9])(?![ ._][0-9])")
    private static let knownChannels: Set<String> = ["1.0", "2.0", "2.1", "5.1", "6.1", "7.1"]
    private static let channelCount = token("([2678])ch")
    private static let speakers = ["2": "2.0", "6": "5.1", "7": "6.1", "8": "7.1"]
    private static let atmos = token("atmos")
}

/// A small DOM for Newznab answers. Entities beyond XML's five are never expanded (DOCTYPE is refused).
final class NewznabXMLNode {
    let localName: String
    let qualifiedName: String
    var attributes: [String: String]
    var children: [NewznabXMLNode] = []
    var text = ""

    init(localName: String, qualifiedName: String, attributes: [String: String]) {
        self.localName = localName
        self.qualifiedName = qualifiedName
        self.attributes = attributes
    }

    var textContent: String { text + children.map(\.textContent).joined() }

    /// Descendants in document order, by qualified name (DOM getElementsByTagName).
    func descendants(qualified name: String) -> [NewznabXMLNode] { collect { $0.qualifiedName == name } }

    /// Descendants in document order, by local name in any namespace (getElementsByTagNameNS("*", …)).
    func descendants(local name: String) -> [NewznabXMLNode] { collect { $0.localName == name } }

    private func collect(_ test: (NewznabXMLNode) -> Bool) -> [NewznabXMLNode] {
        var result: [NewznabXMLNode] = []
        var stack = children.reversed() as [NewznabXMLNode]
        while let node = stack.popLast() {
            if test(node) { result.append(node) }
            stack.append(contentsOf: node.children.reversed())
        }
        return result
    }

    static func parse(_ data: Data) -> NewznabXMLNode? {
        let delegate = Builder()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldReportNamespacePrefixes = false
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else { return nil }
        return delegate.root
    }

    private final class Builder: NSObject, XMLParserDelegate {
        var root: NewznabXMLNode?
        var stack: [NewznabXMLNode] = []

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            let node = NewznabXMLNode(localName: elementName, qualifiedName: qName ?? elementName, attributes: attributeDict)
            if let parent = stack.last { parent.children.append(node) } else if root == nil { root = node }
            stack.append(node)
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            _ = stack.popLast()
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            stack.last?.text += string
        }

        func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
            if let string = String(data: CDATABlock, encoding: .utf8) { stack.last?.text += string }
        }
    }
}
