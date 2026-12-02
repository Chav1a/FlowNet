import Foundation

// Fork (FlowNet TV): moved unchanged out of the removed Nuvio sync service (NuvioSyncService.swift);
// Continue Watching uses it to fill in episode titles and stills from TMDB.

/// Optional episode-level enrichment. This uses the same TMDB integration the
/// Details screen already exposes, and is deliberately a no-op until the user
/// has enabled it and supplied their own key.
enum EpisodeMetadataEnrichment {
    struct Episode {
        let title: String?
        let overview: String?
        let thumbnail: String?
        let released: String?
    }

    static func fetch(meta: NuvioMeta, season: Int?, episode: Int?) async -> Episode? {
        guard meta.isSeries,
              let season,
              let episode,
              TmdbDetailsService.useEpisodes,
              ProfileSettings.current.bool(forKey: SettingsKey.tmdbEnabled) else {
            return nil
        }

        let tmdbId: Int
        if let id = meta.tmdbId, id > 0 {
            tmdbId = id
        } else if let resolved = await TmdbDetailsService.resolveTmdbId(for: meta) {
            tmdbId = resolved.id
        } else {
            return nil
        }

        let apiKey = ProviderCredentialStore.string(forKey: SettingsKey.tmdbApiKey, in: ProfileSettings.current)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !apiKey.isEmpty else { return nil }

        let preferredLang = TmdbDetailsService.preferredLanguage
        var components = URLComponents(
            string: "https://api.themoviedb.org/3/tv/\(tmdbId)/season/\(season)/episode/\(episode)"
        )
        components?.queryItems = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "language", value: preferredLang),
            URLQueryItem(name: "append_to_response", value: "translations")
        ]
        guard let url = components?.url else { return nil }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
                return nil
            }
            let decoded = try JSONDecoder().decode(TmdbEpisodeResponse.self, from: data)
            let requestedCode = preferredLang.split(separator: "-").first.map(String.init) ?? "en"

            let matchingTrans = decoded.translations?.translations?.first(where: {
                $0.iso6391?.caseInsensitiveCompare(requestedCode) == .orderedSame
                    && (!($0.data?.name?.isEmpty ?? true) || !($0.data?.overview?.isEmpty ?? true))
            })

            let title = nonEmpty(matchingTrans?.data?.name) ?? nonEmpty(decoded.name)
            let overview = nonEmpty(matchingTrans?.data?.overview) ?? nonEmpty(decoded.overview)

            return Episode(
                title: title,
                overview: overview,
                thumbnail: decoded.stillPath.map { "https://image.tmdb.org/t/p/w780\($0)" },
                released: nonEmpty(decoded.airDate)
            )
        } catch {
            return nil
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value
    }
}

private struct TmdbEpisodeResponse: Decodable {
    let name: String?
    let overview: String?
    let stillPath: String?
    let airDate: String?
    let translations: TmdbEpisodeTranslationsContainer?

    enum CodingKeys: String, CodingKey {
        case name, overview, translations
        case stillPath = "still_path"
        case airDate = "air_date"
    }
}

private struct TmdbEpisodeTranslationsContainer: Decodable {
    let translations: [TmdbEpisodeTranslationItemDTO]?
}

private struct TmdbEpisodeTranslationItemDTO: Decodable {
    let iso6391: String?
    let iso31661: String?
    let data: TmdbEpisodeTranslationDataDTO?

    enum CodingKeys: String, CodingKey {
        case iso6391 = "iso_639_1"
        case iso31661 = "iso_3166_1"
        case data
    }
}

private struct TmdbEpisodeTranslationDataDTO: Decodable {
    let name: String?
    let overview: String?
}
