import Foundation

// Fork addition (Chav1a/NuvioTVOS): the TMDB facts official NuvioTV's BuiltInUsenetService reads
// for a search (`metadata`, `namesakes`, the seasons' episode counts). They need the TMDB API key
// of Settings → TMDB; without one, searches run by IMDb id alone and results go unchecked against
// the title's names, as on Android when TMDB does not answer.

struct BuiltInUsenetMetadata: Sendable {
    /// The search request with the title's ids, names, years and countries filled in.
    var request: UsenetSearchRequest
    /// A series' episode count per season, for a season pack's size per episode.
    var seasonEpisodes: [Int: Int]?

    private static let base = URL(string: "https://api.themoviedb.org/3")!

    /// [apiKey] is the TMDB key of the profile the search belongs to, captured when it started.
    static func lookup(_ request: UsenetSearchRequest, apiKey: String?) async -> BuiltInUsenetMetadata? {
        guard let key = apiKey, !key.isEmpty else { return nil }
        let session = URLSession(configuration: .ephemeral)
        // A session lives until it is invalidated; one is made for every search.
        defer { session.finishTasksAndInvalidate() }
        func get(_ path: String, _ query: [String: String] = [:]) async -> [String: Any]? {
            var components = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
            components.queryItems = [URLQueryItem(name: "api_key", value: key)] + query.map { URLQueryItem(name: $0.key, value: $0.value) }
            guard let url = components.url,
                  let (data, response) = try? await session.data(from: url),
                  (response as? HTTPURLResponse).map({ (200...299).contains($0.statusCode) }) == true else { return nil }
            return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        }
        var tmdbId = request.tmdbId.flatMap { Int($0) }
        if tmdbId == nil, let imdb = request.imdbId,
           let found = await get("find/\(imdb)", ["external_source": "imdb_id"]) {
            let list = (found[request.series ? "tv_results" : "movie_results"] as? [[String: Any]]) ?? []
            tmdbId = list.first?["id"] as? Int
        }
        guard let id = tmdbId else { return nil }
        func year(_ value: Any?) -> Int? { (value as? String).flatMap { Int($0.prefix(4)) } }
        var facts = request
        facts.tmdbId = String(id)
        if request.series {
            guard let details = await get("tv/\(id)", ["append_to_response": "external_ids"]) else { return nil }
            let title = details["name"] as? String
            facts.title = title
            if let original = details["original_name"] as? String, !original.isEmpty,
               original.caseInsensitiveCompare(title ?? "") != .orderedSame { facts.originalTitle = original }
            facts.year = year(details["first_air_date"])
            facts.lastYear = year(details["last_air_date"])
            facts.countries = Set((details["origin_country"] as? [String]) ?? [])
            facts.votes = details["vote_count"] as? Int
            let external = details["external_ids"] as? [String: Any]
            if facts.imdbId == nil { facts.imdbId = external?["imdb_id"] as? String }
            if let tvdb = external?["tvdb_id"] as? Int { facts.tvdbId = String(tvdb) }
            let seasons = (details["seasons"] as? [[String: Any]]) ?? []
            facts.seasonYear = year(seasons.first { ($0["season_number"] as? Int) == request.season }?["air_date"])
            var counts: [Int: Int] = [:]
            for season in seasons {
                if let number = season["season_number"] as? Int, let count = season["episode_count"] as? Int, count > 0 {
                    counts[number] = count
                }
            }
            if let title, let search = await get("search/tv", ["query": title]) {
                facts.namesakes = ((search["results"] as? [[String: Any]]) ?? []).compactMap { other in
                    guard (other["id"] as? Int) != id,
                          NewznabProtocol.sameName(other["name"] as? String, title)
                            || NewznabProtocol.sameName(other["original_name"] as? String, title) else { return nil }
                    return UsenetNamesake(year: year(other["first_air_date"]), countries: Set((other["origin_country"] as? [String]) ?? []),
                                          votes: other["vote_count"] as? Int ?? 0)
                }
            }
            return BuiltInUsenetMetadata(request: facts, seasonEpisodes: counts.isEmpty ? nil : counts)
        }
        guard let movie = await get("movie/\(id)", ["append_to_response": "alternative_titles,translations"]) else { return nil }
        let title = movie["title"] as? String
        facts.title = title
        if let original = movie["original_title"] as? String, !original.isEmpty,
           original.caseInsensitiveCompare(title ?? "") != .orderedSame { facts.originalTitle = original }
        facts.year = year(movie["release_date"])
        if facts.imdbId == nil { facts.imdbId = movie["imdb_id"] as? String }
        // Unknown unless both lists came: the movie's own titles alone would turn away its foreign releases.
        if let alternative = (movie["alternative_titles"] as? [String: Any])?["titles"] as? [[String: Any]],
           let translations = (movie["translations"] as? [String: Any])?["translations"] as? [[String: Any]] {
            var names: [String] = []
            for name in alternative.compactMap({ $0["title"] as? String }) + translations.compactMap({ ($0["data"] as? [String: Any])?["title"] as? String })
                where !name.trimmingCharacters(in: .whitespaces).isEmpty && !names.contains(name) {
                names.append(name)
            }
            facts.otherTitles = names
        }
        return BuiltInUsenetMetadata(request: facts, seasonEpisodes: nil)
    }
}
