import Foundation

/// A Trakt review/comment shown on the details page (also AniList's and MAL's anime reviews,
/// `AnimeReviews`).
struct TraktCommentReview: Identifiable, Equatable {
    let id: Int64
    let author: String
    let comment: String
    let likes: Int
    let spoiler: Bool
    let rating: Int?
    let createdAt: String?
    /// An AniList review's one-line summary, shown on its card in place of the start of the text.
    var summary: String? = nil
    /// A review's own score as its site writes it ("84%", "8/10").
    var scoreText: String? = nil
    /// A MAL review's verdict ("Recommended", "Mixed Feelings", "Not Recommended").
    var tag: String? = nil

    var displayDate: String? {
        guard let createdAt else { return nil }
        // "2024-03-12T18:22:00.000Z" → short local date
        let prefix = String(createdAt.prefix(10))
        return NuvioDateDisplay.formattedDate(prefix) ?? prefix
    }
}

/// Trakt comments + related titles for the details page.
/// Calls Trakt directly with the API credentials entered in Settings.
enum TraktDetailsService {
    private static let pageLimit = 5

    static var isAuthenticated: Bool {
        TraktAuthStore.isAuthenticated
    }

    static var commentsEnabled: Bool {
        TraktSettingsStore.showMetaComments
    }

    /// Top liked comments (up to 5). Empty when Trakt is off / unlinked / unavailable.
    static func fetchTopComments(for meta: NuvioMeta) async -> [TraktCommentReview] {
        guard isAuthenticated, commentsEnabled else { return [] }
        guard let path = await resolvePath(for: meta) else { return [] }
        let route = "\(path.endpoint)/\(path.pathId)/comments/likes?page=1&limit=\(pageLimit)"
        guard let data = await traktGET(route: route) else { return [] }

        guard let dtos = try? JSONDecoder().decode([TraktCommentDTO].self, from: data) else {
            return []
        }
        return dtos.compactMap { $0.toReview() }.prefix(pageLimit).map { $0 }
    }

    /// Related titles from Trakt (when More Like This source is Trakt).
    static func fetchRelated(for meta: NuvioMeta, limit: Int = 16) async -> [RelatedTitle] {
        guard isAuthenticated else { return [] }
        guard TraktSettingsStore.moreLikeThisSource == .trakt else { return [] }
        guard let path = await resolvePath(for: meta) else { return [] }
        let route = "\(path.endpoint)/\(path.pathId)/related?extended=full,images"
        guard let data = await traktGET(route: route) else { return [] }

        guard let related = try? JSONDecoder().decode([TraktRelatedDTO].self, from: data) else { return [] }
        let type = path.endpoint == "shows" ? "series" : "movie"
        return related.compactMap { $0.toRelatedTitle(type: type) }.prefix(limit).map { $0 }
    }

    // MARK: - Path resolution

    private struct Path {
        let endpoint: String
        let pathId: String
    }

    private static func resolvePath(for meta: NuvioMeta) async -> Path? {
        let endpoint = isSeries(meta.type) ? "shows" : "movies"
        if let imdb = meta.imdbId ?? (meta.id.hasPrefix("tt")
            ? String(meta.id.split(separator: ":").first ?? Substring(meta.id))
            : nil),
           imdb.hasPrefix("tt") {
            return Path(endpoint: endpoint, pathId: imdb)
        }
        if let tmdbId = meta.tmdbId, tmdbId > 0 {
            // Fork (FlowNet TV): one search serves both lookups; the slug fallback used to
            // repeat the same request.
            let ids = await searchViaTrakt(tmdbId: tmdbId, type: isSeries(meta.type) ? "show" : "movie")
            if let imdb = imdbID(in: ids) {
                return Path(endpoint: endpoint, pathId: imdb)
            }
            // Trakt also accepts a title's slug in place of its IMDb id.
            if let slug = ids.lazy.compactMap(\.slug).first(where: { !$0.isEmpty }) {
                return Path(endpoint: endpoint, pathId: slug)
            }
        }
        return nil
    }

    private static func isSeries(_ type: String) -> Bool {
        ["series", "show", "tv", "tvshow"].contains(type.lowercased())
    }

    /// The ids of every `type` ("movie" or "show") result Trakt's TMDB id search returns.
    private static func searchViaTrakt(tmdbId: Int, type: String) async -> [TraktIdsDTO] {
        let route = "search/tmdb/\(tmdbId)?type=\(type)"
        guard let data = await traktGET(route: route, requireAuth: false),
              let results = try? JSONDecoder().decode([TraktSearchResultDTO].self, from: data) else {
            return []
        }
        return results.compactMap { (type == "movie" ? $0.movie : $0.show)?.ids }
    }

    private static func imdbID(in ids: [TraktIdsDTO]) -> String? {
        ids.lazy.compactMap(\.imdb).first { $0.hasPrefix("tt") }
    }

    static func resolveImdbID(tmdbId: Int, isSeries: Bool) async -> String? {
        imdbID(in: await searchViaTrakt(tmdbId: tmdbId, type: isSeries ? "show" : "movie"))
    }

    static func resolveImdbFromSlug(_ slug: String, isSeries: Bool) async -> String? {
        let endpoint = isSeries ? "shows" : "movies"
        guard let data = await traktGET(route: "\(endpoint)/\(slug)", requireAuth: false) else { return nil }
        guard let container = try? JSONDecoder().decode(TraktIdContainer.self, from: data) else { return nil }
        if let imdb = container.ids?.imdb, imdb.hasPrefix("tt") {
            return imdb
        }
        return nil
    }

    // MARK: - Trakt API

    private static func traktGET(route: String, requireAuth: Bool = true) async -> Data? {
        guard TraktConfig.isConfigured else { return nil }
        var token: String? = nil
        if requireAuth {
            let authService = TraktAuthService()
            guard await authService.refreshTokenIfNeeded(),
                  let t = TraktAuthStore.state.accessToken,
                  !t.isEmpty else { return nil }
            token = t
        } else {
            if let t = TraktAuthStore.state.accessToken, !t.isEmpty {
                token = t
            }
        }

        let base = TraktConfig.apiBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/\(route)") else { return nil }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(TraktConfig.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(TraktConfig.clientID, forHTTPHeaderField: "trakt-api-key")
        request.setValue("2", forHTTPHeaderField: "trakt-api-version")
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.timeoutInterval = 15

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            return data
        } catch {
            return nil
        }
    }
}

// MARK: - DTOs

private struct TraktCommentDTO: Decodable {
    let id: Int64?
    let comment: String?
    let spoiler: Bool?
    let likes: Int?
    let createdAt: String?
    let user: TraktCommentUserDTO?
    let userStats: TraktCommentUserStatsDTO?

    enum CodingKeys: String, CodingKey {
        case id, comment, spoiler, likes
        case createdAt = "created_at"
        case user
        case userStats = "user_stats"
    }

    func toReview() -> TraktCommentReview? {
        let text = comment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let id, !text.isEmpty else { return nil }
        let author = user?.name?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? user?.username?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? "Trakt user"
        return TraktCommentReview(
            id: id,
            author: author,
            comment: text,
            likes: likes ?? 0,
            spoiler: spoiler ?? false,
            rating: userStats?.rating,
            createdAt: createdAt
        )
    }
}

private struct TraktCommentUserDTO: Decodable {
    let username: String?
    let name: String?
}

private struct TraktCommentUserStatsDTO: Decodable {
    let rating: Int?
}

private struct TraktSearchResultDTO: Decodable {
    let movie: TraktIdContainer?
    let show: TraktIdContainer?
}

private struct TraktIdContainer: Decodable {
    let ids: TraktIdsDTO?
}

private struct TraktIdsDTO: Decodable {
    let imdb: String?
    let slug: String?
    let tmdb: Int?
}

/// A movie or show in a `related` list; both arrive in the same shape.
private struct TraktRelatedDTO: Decodable {
    let title: String?
    let year: Int?
    let overview: String?
    let ids: TraktIdsDTO?
    let images: TraktImagesDTO?

    /// `type` is the card's type: "movie" or "series".
    func toRelatedTitle(type: String) -> RelatedTitle? {
        let name = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty else { return nil }
        let id = ids?.imdb.flatMap { $0.hasPrefix("tt") ? $0 : nil }
            ?? ids?.tmdb.map { "tmdb:\($0)" }
            ?? ids?.slug.map { "trakt:\($0)" }
        guard let id else { return nil }
        return RelatedTitle(
            id: id,
            type: type,
            name: name,
            posterURL: (images?.poster?.first ?? images?.fanart?.first)?.normalizedTraktImageURL,
            year: year.map(String.init),
            rating: nil,
            overview: overview
        )
    }
}

private struct TraktImagesDTO: Decodable {
    let poster: [String]?
    let fanart: [String]?
}

private extension String {
    var nilIfEmpty: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// Trakt image fields may contain `walter.trakt.tv/...` or `//...` rather
    /// than an absolute URL. Android normalizes those paths before rendering;
    /// do the same on tvOS.
    var normalizedTraktImageURL: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if value.lowercased().hasPrefix("https://") { return value }
        if value.lowercased().hasPrefix("http://") {
            return "https://\(value.dropFirst("http://".count))"
        }
        if value.hasPrefix("//") { return "https:\(value)" }
        if value.lowercased().contains("trakt.tv/") { return "https://\(value)" }
        return value
    }
}
