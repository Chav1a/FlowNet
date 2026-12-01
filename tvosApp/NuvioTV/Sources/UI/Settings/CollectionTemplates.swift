import SwiftUI

/// Starts from a curated collection, then hands the draft to the normal editor
/// so every service, source, logo, and Home option remains user-editable.
struct CollectionTemplatesFlowSheet: View {
    let accentColor: Color
    let onSave: ([String: Any]) -> Void

    private enum Template {
        case streamingServices
        case studiosAndFranchises
        case discoverByGenre
        case asianFilmAndSeries
    }

    @Environment(\.dismiss) private var dismiss
    @State private var selectedTemplate: Template?
    @State private var logoURLs = StreamingServicesCollectionTemplate.fallbackLogoURLs

    var body: some View {
        Group {
            if let selectedTemplate {
                CollectionEditorSheet(
                    accentColor: accentColor,
                    existing: payload(for: selectedTemplate),
                    createsNew: true,
                    onSave: onSave
                )
            } else {
                ZStack {
                    Color.black.opacity(0.62)
                        .ignoresSafeArea()

                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L10n.string("collection_templates_title", fallback: "Collection Templates"))
                                .font(.system(size: 38, weight: .bold))
                                .foregroundColor(.white)
                            Text(L10n.string("collection_templates_subtitle", fallback: "Choose a ready-made collection, customize it if you want, then add it to Home."))
                                .font(.system(size: 21, weight: .medium))
                                .foregroundColor(.white.opacity(0.6))
                        }

                        StreamingServicesTemplateCard(logoURLs: logoURLs) {
                            selectedTemplate = .streamingServices
                        }

                        CollectionTemplateSummaryCard(
                            title: L10n.string("collection_template_studios_title", fallback: "Studios & Franchises"),
                            subtitle: L10n.string("collection_template_studios_subtitle", fallback: "Production houses and cinematic universes"),
                            systemImage: "building.2.fill",
                            previews: ["A24", "HBO", "Pixar", "Warner", "Universal", "Marvel", "DC"]
                        ) {
                            selectedTemplate = .studiosAndFranchises
                        }

                        CollectionTemplateSummaryCard(
                            title: L10n.string("collection_template_genres_title", fallback: "Discover by Genre"),
                            subtitle: L10n.string("collection_template_genres_subtitle", fallback: "Browse popular movies and series by genre"),
                            systemImage: "square.grid.2x2.fill",
                            previews: ["Action", "Comedy", "Drama", "Horror", "Sci-Fi", "Animation", "Crime", "More"]
                        ) {
                            selectedTemplate = .discoverByGenre
                        }

                        CollectionTemplateSummaryCard(
                            title: L10n.string("collection_template_asian_title", fallback: "Asian Film & Series"),
                            subtitle: L10n.string("collection_template_asian_subtitle", fallback: "Korean, Chinese & Japanese dramas, Asian cinema, KissKH & MKV"),
                            systemImage: "globe.asia.australia.fill",
                            previews: ["KissKH", "MKV Asian", "Asian OTT", "K-Drama", "C-Drama", "Anime & J-Drama", "Asian Cinema"]
                        ) {
                            selectedTemplate = .asianFilmAndSeries
                        }

                        HStack {
                            Spacer()
                            CollectionsGlassButton(
                                title: L10n.string("action_cancel", fallback: "Cancel"),
                                action: { dismiss() }
                            )
                        }
                    }
                    .frame(width: 1040)
                    .padding(.horizontal, 56)
                    .padding(.vertical, 40)
                    .loginGlassPanel()
                }
                .onExitCommand { dismiss() }
            }
        }
        .task {
            logoURLs = await StreamingServicesCollectionTemplate.resolveLogoURLs()
        }
    }

    private func payload(for template: Template) -> [String: Any] {
        switch template {
        case .streamingServices:
            return StreamingServicesCollectionTemplate.payload(logoURLs: logoURLs)
        case .studiosAndFranchises:
            return StudiosFranchisesCollectionTemplate.payload()
        case .discoverByGenre:
            return DiscoverGenresCollectionTemplate.payload()
        case .asianFilmAndSeries:
            return AsianFilmAndSeriesCollectionTemplate.payload()
        }
    }
}

private struct StreamingServicesTemplateCard: View {
    let logoURLs: [Int: String]
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .center, spacing: 18) {
                    Image(systemName: "play.rectangle.on.rectangle.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundColor(isFocused ? .black : .white)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(L10n.string("collection_streaming_services", fallback: "Streaming Services"))
                            .font(.system(size: 30, weight: .bold))
                            .foregroundColor(isFocused ? .black : .white)
                        Text("Netflix, Prime Video, Disney+, Max, Apple TV+, Hulu, Paramount+, Peacock and Crunchyroll")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(isFocused ? .black.opacity(0.62) : .white.opacity(0.58))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 20)

                    Text(L10n.string("action_customize", fallback: "Customize"))
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundColor(isFocused ? .black : .white.opacity(0.88))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(isFocused ? .black : .white.opacity(0.72))
                }

                HStack(spacing: 12) {
                    ForEach(StreamingServicesCollectionTemplate.services) { service in
                        StreamingServiceLogoTile(
                            serviceName: service.name,
                            logoURL: logoURLs[service.providerID]
                        )
                    }
                }
            }
            .padding(26)
            .background(
                isFocused ? Color.white : Color.white.opacity(0.075),
                in: RoundedRectangle(cornerRadius: 28, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(
                        isFocused ? AppFocusOutline.color : Color.white.opacity(0.16),
                        lineWidth: isFocused ? AppFocusOutline.width : 1
                    )
            )
            .scaleEffect(isFocused ? 1.015 : 1)
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }
}

private struct StreamingServiceLogoTile: View {
    let serviceName: String
    let logoURL: String?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.78))

            if let logoURL, let url = URL(string: logoURL) {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .scaledToFit()
                            .padding(12)
                    } else {
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 76)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var fallback: some View {
        Text(serviceName)
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.65)
            .padding(8)
    }
}

private struct CollectionTemplateSummaryCard: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let previews: [String]
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 18) {
                    Image(systemName: systemImage)
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundColor(isFocused ? .black : .white)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(title)
                            .font(.system(size: 30, weight: .bold))
                            .foregroundColor(isFocused ? .black : .white)
                        Text(subtitle)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(isFocused ? .black.opacity(0.62) : .white.opacity(0.58))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 20)

                    Text(L10n.string("action_customize", fallback: "Customize"))
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundColor(isFocused ? .black : .white.opacity(0.88))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(isFocused ? .black : .white.opacity(0.72))
                }

                HStack(spacing: 10) {
                    ForEach(previews, id: \.self) { preview in
                        Text(preview)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(isFocused ? .black.opacity(0.78) : .white.opacity(0.82))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(
                                isFocused ? Color.black.opacity(0.08) : Color.white.opacity(0.07),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }
                }
            }
            .padding(24)
            .background(
                isFocused ? Color.white : Color.white.opacity(0.075),
                in: RoundedRectangle(cornerRadius: 28, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(
                        isFocused ? AppFocusOutline.color : Color.white.opacity(0.16),
                        lineWidth: isFocused ? AppFocusOutline.width : 1
                    )
            )
            .scaleEffect(isFocused ? 1.015 : 1)
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }
}

private enum StreamingServicesCollectionTemplate {
    struct Service: Identifiable, Sendable {
        let name: String
        let providerID: Int
        let networkID: Int
        let fallbackLogoPath: String
        let backdropPath: String

        var id: Int { providerID }
    }

    static let services: [Service] = [
        Service(name: "Netflix", providerID: 8, networkID: 213, fallbackLogoPath: "/pbpMk2JmcoNnQwx5JGpXngfoWtp.jpg", backdropPath: "/aVvRQJ2Ckhlym4uh0YGc166CUoP.jpg"),
        Service(name: "Prime Video", providerID: 9, networkID: 1024, fallbackLogoPath: "/pvske1MyAoymrs5bguRfVqYiM9a.jpg", backdropPath: "/JYgqp8g2kI3SEus9XBDSHukfBN.jpg"),
        Service(name: "Disney+", providerID: 337, networkID: 2739, fallbackLogoPath: "/97yvRBw1GzX7fXprcF80er19ot.jpg", backdropPath: "/14QbnygCuTO0vl7CAFmPf1fgZfV.jpg"),
        Service(name: "Max", providerID: 1899, networkID: 3186, fallbackLogoPath: "/jbe4gVSfRlbPTdESXhEKpornsfu.jpg", backdropPath: "/577eXC8wFQT0eUrJcgznSiFPRmk.jpg"),
        Service(name: "Apple TV+", providerID: 350, networkID: 2552, fallbackLogoPath: "/2E03IAZsX4ZaUqM7tXlctEPMGWS.jpg", backdropPath: "/uTWhbLc7Bj4qNSdW3ZvZKL8cOHv.jpg"),
        Service(name: "Hulu", providerID: 15, networkID: 453, fallbackLogoPath: "/bxBlRPEPpMVDc4jMhSrTf2339DW.jpg", backdropPath: "/q3pCsNvJ7CmdJUz2sJEEUY3pOPC.jpg"),
        Service(name: "Paramount+", providerID: 531, networkID: 4330, fallbackLogoPath: "/h5DcR0J2EESLitnhR8xLG1QymTE.jpg", backdropPath: "/zQCOimbHIq5BrLHThidw2bThZem.jpg"),
        Service(name: "Peacock", providerID: 386, networkID: 3353, fallbackLogoPath: "/2aGrp1xw3qhwCYvNGAJZPdjfeeX.jpg", backdropPath: "/obtdxPgmfykYwVnvuYXC5f2xKlQ.jpg"),
        Service(name: "Crunchyroll", providerID: 283, networkID: 1112, fallbackLogoPath: "https://upload.wikimedia.org/wikipedia/commons/0/08/Crunchyroll_Logo.png", backdropPath: "/1RgPyOhN4DRs225BGTlHJqCudII.jpg")
    ]

    static var fallbackLogoURLs: [Int: String] {
        Dictionary(uniqueKeysWithValues: services.map {
            ($0.providerID, tmdbImageURL(path: $0.fallbackLogoPath))
        })
    }

    static func payload(logoURLs: [Int: String]) -> [String: Any] {
        let folders: [[String: Any]] = services.map { service in
            let logoURL = logoURLs[service.providerID]
                ?? tmdbImageURL(path: service.fallbackLogoPath)
            let filters: [String: Any] = [
                "withWatchProviders": String(service.providerID),
                "watchRegion": "US"
            ]
            return [
                "id": UUID().uuidString,
                "title": service.name,
                "coverImageUrl": logoURL,
                "titleLogoUrl": logoURL,
                "heroBackdropUrl": tmdbBackdropURL(path: service.backdropPath),
                "presentationStyle": "STREAMING_SERVICE",
                "tileShape": "LANDSCAPE",
                "hideTitle": true,
                "focusGifEnabled": false,
                "sources": [
                    [
                        "provider": "tmdb",
                        "tmdbSourceType": "DISCOVER",
                        "title": "Movies • Popular",
                        "mediaType": "movie",
                        "sortBy": "popularity.desc",
                        "filters": filters
                    ],
                    [
                        "provider": "tmdb",
                        "tmdbSourceType": "DISCOVER",
                        "title": "Series • Popular",
                        "mediaType": "tv",
                        "sortBy": "popularity.desc",
                        "filters": filters
                    ],
                    [
                        "provider": "tmdb",
                        "tmdbSourceType": "DISCOVER",
                        "title": "Recent Movies",
                        "mediaType": "movie",
                        "sortBy": "primary_release_date.desc",
                        "filters": filters
                    ],
                    [
                        "provider": "tmdb",
                        "tmdbSourceType": "DISCOVER",
                        "title": "Recent Shows",
                        "mediaType": "tv",
                        "sortBy": "first_air_date.desc",
                        "filters": filters
                    ]
                ]
            ]
        }

        return [
            "templateID": "streaming-services",
            "templateVersion": 6,
            "title": "Streaming Services",
            "pinToTop": false,
            "focusGlowEnabled": true,
            "viewMode": "ROWS",
            "showAllTab": false,
            "folders": folders
        ]
    }

    static func resolveLogoURLs() async -> [Int: String] {
        var resolved = fallbackLogoURLs
        let key = ProviderCredentialStore.string(forKey: SettingsKey.tmdbApiKey, in: ProfileSettings.current)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !key.isEmpty else { return resolved }

        if let providers = await fetchWatchProviders(apiKey: key) {
            for provider in providers {
                guard let path = provider.logoPath,
                      services.contains(where: { $0.providerID == provider.providerID }) else { continue }
                resolved[provider.providerID] = tmdbImageURL(path: path)
            }
        }

        await withTaskGroup(of: (Int, String?).self) { group in
            for service in services {
                group.addTask {
                    let logo = await fetchNetworkLogo(networkID: service.networkID, apiKey: key)
                    return (service.providerID, logo)
                }
            }
            for await (providerID, logoURL) in group {
                if let logoURL { resolved[providerID] = logoURL }
            }
        }
        if let crunchyroll = services.first(where: { $0.providerID == 283 }) {
            resolved[crunchyroll.providerID] = tmdbImageURL(path: crunchyroll.fallbackLogoPath)
        }
        return resolved
    }

    private static func fetchWatchProviders(apiKey: String) async -> [WatchProvider]? {
        var components = URLComponents(string: "https://api.themoviedb.org/3/watch/providers/movie")!
        components.queryItems = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "language", value: TmdbDetailsService.preferredLanguage)
        ]
        guard let url = components.url,
              let (data, response) = try? await URLSession.shared.data(from: url),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(WatchProviderResponse.self, from: data) else {
            return nil
        }
        return decoded.results
    }

    private static func fetchNetworkLogo(networkID: Int, apiKey: String) async -> String? {
        var components = URLComponents(string: "https://api.themoviedb.org/3/network/\(networkID)")!
        components.queryItems = [URLQueryItem(name: "api_key", value: apiKey)]
        guard let url = components.url,
              let (data, response) = try? await URLSession.shared.data(from: url),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(NetworkLogoResponse.self, from: data),
              let path = decoded.logoPath else {
            return nil
        }
        return tmdbImageURL(path: path)
    }

    private static func tmdbImageURL(path: String) -> String {
        if path.hasPrefix("https://") { return path }
        return "https://image.tmdb.org/t/p/w500\(path)"
    }

    private static func tmdbBackdropURL(path: String) -> String {
        "https://image.tmdb.org/t/p/w1280\(path)"
    }

    private struct WatchProviderResponse: Decodable {
        let results: [WatchProvider]
    }

    private struct WatchProvider: Decodable {
        let providerID: Int
        let logoPath: String?

        enum CodingKeys: String, CodingKey {
            case providerID = "provider_id"
            case logoPath = "logo_path"
        }
    }

    private struct NetworkLogoResponse: Decodable {
        let logoPath: String?

        enum CodingKeys: String, CodingKey {
            case logoPath = "logo_path"
        }
    }
}

private enum StudiosFranchisesCollectionTemplate {
    static func payload() -> [String: Any] {
        let folders: [[String: Any]] = [
            companyFolder(
                title: "A24",
                companyID: 41077,
                logoPath: "/1ZXsGaFPgrgS6ZZGS37AqD5uU12.png",
                backdropPath: "/wjwMC7u3xWKkrronolBqsIy4L0L.jpg"
            ),
            brandFolder(
                title: "HBO",
                logoPath: "/tuomPhY2UtuPTqqFnKMVHvSb724.png",
                backdropPath: "/577eXC8wFQT0eUrJcgznSiFPRmk.jpg",
                sources: fourCatalogSources(
                    movieSourceType: "COMPANY",
                    movieID: 3268,
                    seriesSourceType: "NETWORK",
                    seriesID: 49
                )
            ),
            companyFolder(
                title: "Pixar",
                companyID: 3,
                logoPath: "/1TjvGVDMYsj6JBxOAkUHpPEwLf7.png",
                backdropPath: "/8sSKdEmlmqF4kJUd28SqthXC4yZ.jpg"
            ),
            companyFolder(
                title: "Warner Bros.",
                companyID: 174,
                logoPath: "/zhD3hhtKB5qyv7ZeL4uLpNxgMVU.png",
                backdropPath: "/cu3lhUReOdqFAo5K1jesoftwiBj.jpg"
            ),
            companyFolder(
                title: "Universal",
                companyID: 33,
                logoPath: "/8lvHyhjr8oUKOOy2dKXoALWKdp0.png",
                backdropPath: "/sSIzzVhhLfgLKVBcAUv0X6cLYz9.jpg"
            ),
            companyFolder(
                title: "Marvel",
                companyID: 420,
                logoPath: "/hUzeosd33nzE5MCNsZxCGEKTXaQ.png",
                backdropPath: "/qeQJx07rK2xm8SD2sJxFKhE7gs0.jpg"
            ),
            companyFolder(
                title: "DC",
                companyID: 9993,
                logoPath: "/2Tc1P3Ac8M479naPp1kYT3izLS5.png",
                backdropPath: "/rWYtghaUJSDvQm4jmXiCPXBHUdQ.jpg"
            )
        ]

        return [
            "templateID": "studios-franchises",
            "templateVersion": 3,
            "title": "Studios & Franchises",
            "pinToTop": false,
            "focusGlowEnabled": true,
            "viewMode": "ROWS",
            "showAllTab": false,
            "folders": folders
        ]
    }

    private static func companyFolder(
        title: String,
        companyID: Int,
        logoPath: String,
        backdropPath: String
    ) -> [String: Any] {
        brandFolder(
            title: title,
            logoPath: logoPath,
            backdropPath: backdropPath,
            sources: fourCatalogSources(
                movieSourceType: "COMPANY",
                movieID: companyID,
                seriesSourceType: "COMPANY",
                seriesID: companyID
            )
        )
    }

    private static func brandFolder(
        title: String,
        logoPath: String,
        backdropPath: String,
        sources: [[String: Any]]
    ) -> [String: Any] {
        let logoURL = tmdbImageURL(path: logoPath)
        return [
            "id": UUID().uuidString,
            "title": title,
            "coverImageUrl": logoURL,
            "titleLogoUrl": logoURL,
            "heroBackdropUrl": tmdbBackdropURL(path: backdropPath),
            "presentationStyle": "STUDIO_FRANCHISE",
            "tileShape": "LANDSCAPE",
            "hideTitle": true,
            "focusGifEnabled": false,
            "sources": sources
        ]
    }

    private static func fourCatalogSources(
        movieSourceType: String,
        movieID: Int?,
        seriesSourceType: String,
        seriesID: Int?,
        filters: [String: Any]? = nil
    ) -> [[String: Any]] {
        [
            tmdbSource(
                title: "Movies • Popular",
                sourceType: movieSourceType,
                id: movieID,
                mediaType: "movie",
                sortBy: "popularity.desc",
                filters: filters
            ),
            tmdbSource(
                title: "Series • Popular",
                sourceType: seriesSourceType,
                id: seriesID,
                mediaType: "tv",
                sortBy: "popularity.desc",
                filters: filters
            ),
            tmdbSource(
                title: "Recent Movies",
                sourceType: movieSourceType,
                id: movieID,
                mediaType: "movie",
                sortBy: "primary_release_date.desc",
                filters: filters
            ),
            tmdbSource(
                title: "Recent Shows",
                sourceType: seriesSourceType,
                id: seriesID,
                mediaType: "tv",
                sortBy: "first_air_date.desc",
                filters: filters
            )
        ]
    }

    private static func tmdbSource(
        title: String,
        sourceType: String,
        id: Int?,
        mediaType: String,
        sortBy: String,
        filters: [String: Any]?
    ) -> [String: Any] {
        var source: [String: Any] = [
            "provider": "tmdb",
            "tmdbSourceType": sourceType,
            "title": title,
            "mediaType": mediaType,
            "sortBy": sortBy
        ]
        if let id { source["tmdbId"] = id }
        if let filters { source["filters"] = filters }
        return source
    }

    private static func tmdbImageURL(path: String) -> String {
        "https://image.tmdb.org/t/p/w500\(path)"
    }

    private static func tmdbBackdropURL(path: String) -> String {
        "https://image.tmdb.org/t/p/w1280\(path)"
    }
}

private enum DiscoverGenresCollectionTemplate {
    private struct GenreGroup {
        let title: String
        let emoji: String
        let movieGenres: String?
        let seriesGenres: String?
        let seriesKeywords: String?
        let backdropPath: String

        init(
            title: String,
            emoji: String,
            movieGenres: String?,
            seriesGenres: String?,
            seriesKeywords: String? = nil,
            backdropPath: String
        ) {
            self.title = title
            self.emoji = emoji
            self.movieGenres = movieGenres
            self.seriesGenres = seriesGenres
            self.seriesKeywords = seriesKeywords
            self.backdropPath = backdropPath
        }
    }

    private static let groups: [GenreGroup] = [
        GenreGroup(title: "Action & Adventure", emoji: "💥", movieGenres: "28|12", seriesGenres: "10759", backdropPath: "/sSIzzVhhLfgLKVBcAUv0X6cLYz9.jpg"),
        GenreGroup(title: "Animation", emoji: "🎨", movieGenres: "16", seriesGenres: "16", backdropPath: "/1RgPyOhN4DRs225BGTlHJqCudII.jpg"),
        GenreGroup(title: "Comedy", emoji: "😂", movieGenres: "35", seriesGenres: "35", backdropPath: "/xWBiXclrRmTggQHMRsIn84YHavs.jpg"),
        GenreGroup(title: "Crime", emoji: "🕵️", movieGenres: "80", seriesGenres: "80", backdropPath: "/qO55CD8tgVL1T4WKn6zYFFiD6lL.jpg"),
        GenreGroup(title: "Documentary", emoji: "🎥", movieGenres: "99", seriesGenres: "99", backdropPath: "/eCP3PAiu442zkJWczdLdvALePNK.jpg"),
        GenreGroup(title: "Drama", emoji: "🎭", movieGenres: "18", seriesGenres: "18", backdropPath: "/Af907x5h9W1wVis8XrSd7ynTWuy.jpg"),
        GenreGroup(title: "Family", emoji: "👨‍👩‍👧‍👦", movieGenres: "10751", seriesGenres: "10751", backdropPath: "/kxQiIJ4gVcD3K6o14MJ72p5yRcE.jpg"),
        GenreGroup(title: "Horror", emoji: "👻", movieGenres: "27", seriesGenres: nil, seriesKeywords: "315058", backdropPath: "/rZfmzpixLKLR3Hg2u0WgC7XLFl8.jpg"),
        GenreGroup(title: "Mystery & Thriller", emoji: "🔎", movieGenres: "9648|53", seriesGenres: "9648", backdropPath: "/flxau5Iu7bChQHsESqvGZ3FQRaI.jpg"),
        GenreGroup(title: "Romance", emoji: "❤️", movieGenres: "10749", seriesGenres: nil, seriesKeywords: "9840", backdropPath: "/1oKLEA9JOhvaBwLpqjROisvWMy7.jpg"),
        GenreGroup(title: "Sci-Fi & Fantasy", emoji: "🚀", movieGenres: "878|14", seriesGenres: "10765", backdropPath: "/qeQJx07rK2xm8SD2sJxFKhE7gs0.jpg"),
        GenreGroup(title: "War & History", emoji: "⚔️", movieGenres: "10752|36", seriesGenres: "10768", backdropPath: "/cu3lhUReOdqFAo5K1jesoftwiBj.jpg")
    ]

    static func payload() -> [String: Any] {
        [
            "templateID": "discover-genres",
            "templateVersion": 3,
            "title": "Discover by Genre",
            "pinToTop": false,
            "focusGlowEnabled": true,
            "viewMode": "ROWS",
            "showAllTab": false,
            "folders": groups.map { folder(for: $0) }
        ]
    }

    private static func folder(for group: GenreGroup) -> [String: Any] {
        var sources: [[String: Any]] = []
        if let movieGenres = group.movieGenres {
            let filters: [String: Any] = ["withGenres": movieGenres]
            sources.append(source(
                title: "Movies • Popular",
                mediaType: "movie",
                sortBy: "popularity.desc",
                filters: filters
            ))
            sources.append(source(
                title: "Recent Movies",
                mediaType: "movie",
                sortBy: "primary_release_date.desc",
                filters: filters
            ))
        }
        let seriesFilters: [String: Any]?
        if let seriesGenres = group.seriesGenres {
            seriesFilters = ["withGenres": seriesGenres]
        } else if let seriesKeywords = group.seriesKeywords {
            seriesFilters = ["withKeywords": seriesKeywords]
        } else {
            seriesFilters = nil
        }
        if let seriesFilters {
            sources.insert(source(
                title: "Series • Popular",
                mediaType: "tv",
                sortBy: "popularity.desc",
                filters: seriesFilters
            ), at: min(1, sources.count))
            sources.append(source(
                title: "Recent Shows",
                mediaType: "tv",
                sortBy: "first_air_date.desc",
                filters: seriesFilters
            ))
        }
        return [
            "id": UUID().uuidString,
            "title": group.title,
            "coverEmoji": group.emoji,
            "heroBackdropUrl": tmdbBackdropURL(path: group.backdropPath),
            "tileShape": "SQUARE",
            "hideTitle": false,
            "focusGifEnabled": false,
            "sources": sources
        ]
    }

    private static func source(
        title: String,
        mediaType: String,
        sortBy: String,
        filters: [String: Any]
    ) -> [String: Any] {
        [
            "provider": "tmdb",
            "tmdbSourceType": "DISCOVER",
            "title": title,
            "mediaType": mediaType,
            "sortBy": sortBy,
            "filters": filters
        ]
    }

    private static func tmdbBackdropURL(path: String) -> String {
        "https://image.tmdb.org/t/p/w1280\(path)"
    }
}

private enum AsianFilmAndSeriesCollectionTemplate {
    static func payload() -> [String: Any] {
        let folders: [[String: Any]] = [
            kisskhFolder(),
            mkvFolder(),
            asianOttFolder(),
            kdramaFolder(),
            cdramaFolder(),
            animeAndJdramaFolder(),
            asianActionFolder()
        ]

        return [
            "templateID": "asian-film-series",
            "templateVersion": 1,
            "title": "Asian Film & Series",
            "pinToTop": false,
            "focusGlowEnabled": true,
            "viewMode": "ROWS",
            "showAllTab": false,
            "folders": folders
        ]
    }

    private static func kisskhFolder() -> [String: Any] {
        [
            "id": UUID().uuidString,
            "title": "KissKH",
            "coverEmoji": "💋",
            "heroBackdropUrl": tmdbBackdropURL(path: "/oaGvjB0DvdurWhqAuTLYV3t4b2o.jpg"),
            "tileShape": "LANDSCAPE",
            "hideTitle": false,
            "focusGifEnabled": false,
            "sources": [
                [
                    "provider": "addon",
                    "addonId": "kisskh",
                    "type": "series",
                    "catalogId": "kisskh-drama",
                    "title": "KissKH • Asian Dramas"
                ],
                [
                    "provider": "addon",
                    "addonId": "kisskh",
                    "type": "movie",
                    "catalogId": "kisskh-movies",
                    "title": "KissKH • Asian Movies"
                ],
                tmdbSource(
                    title: "K-Drama • Popular",
                    mediaType: "tv",
                    sortBy: "popularity.desc",
                    filters: ["withOriginalLanguage": "ko"]
                ),
                tmdbSource(
                    title: "C-Drama • Popular",
                    mediaType: "tv",
                    sortBy: "popularity.desc",
                    filters: ["withOriginalLanguage": "zh"]
                ),
                tmdbSource(
                    title: "Recent Asian Dramas",
                    mediaType: "tv",
                    sortBy: "first_air_date.desc",
                    filters: ["withOriginalLanguage": "ko|zh|ja|th"]
                )
            ]
        ]
    }

    private static func mkvFolder() -> [String: Any] {
        [
            "id": UUID().uuidString,
            "title": "MKV Asian Hub",
            "coverEmoji": "🎬",
            "heroBackdropUrl": tmdbBackdropURL(path: "/7IiTTgloJzvGI1TAYymCfbfl3vT.jpg"),
            "tileShape": "LANDSCAPE",
            "hideTitle": false,
            "focusGifEnabled": false,
            "sources": [
                [
                    "provider": "addon",
                    "addonId": "mkv",
                    "type": "series",
                    "catalogId": "mkv-drama",
                    "title": "MKVDrama • Series"
                ],
                [
                    "provider": "addon",
                    "addonId": "mkv",
                    "type": "movie",
                    "catalogId": "mkv-movies",
                    "title": "MKV • Movies"
                ],
                tmdbSource(
                    title: "Asian Movies • Popular",
                    mediaType: "movie",
                    sortBy: "popularity.desc",
                    filters: ["withOriginalLanguage": "ko|ja|zh|th|hk"]
                ),
                tmdbSource(
                    title: "Asian Series • Popular",
                    mediaType: "tv",
                    sortBy: "popularity.desc",
                    filters: ["withOriginalLanguage": "ko|ja|zh|th|hk"]
                ),
                tmdbSource(
                    title: "Recent Asian Movies",
                    mediaType: "movie",
                    sortBy: "primary_release_date.desc",
                    filters: ["withOriginalLanguage": "ko|ja|zh|th|hk"]
                )
            ]
        ]
    }

    private static func asianOttFolder() -> [String: Any] {
        [
            "id": UUID().uuidString,
            "title": "Asian OTT & Streaming",
            "coverEmoji": "📺",
            "heroBackdropUrl": tmdbBackdropURL(path: "/577eXC8wFQT0eUrJcgznSiFPRmk.jpg"),
            "tileShape": "LANDSCAPE",
            "hideTitle": false,
            "focusGifEnabled": false,
            "sources": [
                tmdbSource(
                    title: "Viki • Popular Series",
                    mediaType: "tv",
                    sortBy: "popularity.desc",
                    filters: [
                        "withWatchProviders": "344",
                        "watchRegion": "US"
                    ]
                ),
                tmdbSource(
                    title: "iQIYI • Asian Series",
                    mediaType: "tv",
                    sortBy: "popularity.desc",
                    filters: [
                        "withWatchProviders": "584",
                        "watchRegion": "US"
                    ]
                ),
                tmdbSource(
                    title: "Kocowa • K-Dramas",
                    mediaType: "tv",
                    sortBy: "popularity.desc",
                    filters: [
                        "withWatchProviders": "455",
                        "watchRegion": "US"
                    ]
                ),
                tmdbSource(
                    title: "Asian OTT Movies",
                    mediaType: "movie",
                    sortBy: "popularity.desc",
                    filters: [
                        "withOriginalLanguage": "ko|zh|ja",
                        "withWatchProviders": "344|584|455",
                        "watchRegion": "US"
                    ]
                )
            ]
        ]
    }

    private static func kdramaFolder() -> [String: Any] {
        let filters: [String: Any] = [
            "withOriginalLanguage": "ko",
            "withOriginCountry": "KR"
        ]
        return [
            "id": UUID().uuidString,
            "title": "Korean Drama & Film",
            "coverEmoji": "🇰🇷",
            "heroBackdropUrl": tmdbBackdropURL(path: "/oaGvjB0DvdurWhqAuTLYV3t4b2o.jpg"),
            "tileShape": "LANDSCAPE",
            "hideTitle": false,
            "focusGifEnabled": false,
            "sources": [
                tmdbSource(
                    title: "K-Drama • Popular",
                    mediaType: "tv",
                    sortBy: "popularity.desc",
                    filters: filters
                ),
                tmdbSource(
                    title: "Korean Movies • Popular",
                    mediaType: "movie",
                    sortBy: "popularity.desc",
                    filters: filters
                ),
                tmdbSource(
                    title: "Recent K-Dramas",
                    mediaType: "tv",
                    sortBy: "first_air_date.desc",
                    filters: filters
                ),
                tmdbSource(
                    title: "Recent Korean Movies",
                    mediaType: "movie",
                    sortBy: "primary_release_date.desc",
                    filters: filters
                )
            ]
        ]
    }

    private static func cdramaFolder() -> [String: Any] {
        let seriesFilters: [String: Any] = [
            "withOriginalLanguage": "zh",
            "withOriginCountry": "CN"
        ]
        let movieFilters: [String: Any] = [
            "withOriginalLanguage": "zh"
        ]
        return [
            "id": UUID().uuidString,
            "title": "Chinese Drama & Film",
            "coverEmoji": "🇨🇳",
            "heroBackdropUrl": tmdbBackdropURL(path: "/qeQJx07rK2xm8SD2sJxFKhE7gs0.jpg"),
            "tileShape": "LANDSCAPE",
            "hideTitle": false,
            "focusGifEnabled": false,
            "sources": [
                tmdbSource(
                    title: "C-Drama • Popular",
                    mediaType: "tv",
                    sortBy: "popularity.desc",
                    filters: seriesFilters
                ),
                tmdbSource(
                    title: "Chinese Movies • Popular",
                    mediaType: "movie",
                    sortBy: "popularity.desc",
                    filters: movieFilters
                ),
                tmdbSource(
                    title: "Recent C-Dramas",
                    mediaType: "tv",
                    sortBy: "first_air_date.desc",
                    filters: seriesFilters
                ),
                tmdbSource(
                    title: "Recent Chinese Movies",
                    mediaType: "movie",
                    sortBy: "primary_release_date.desc",
                    filters: movieFilters
                )
            ]
        ]
    }

    private static func animeAndJdramaFolder() -> [String: Any] {
        let seriesFilters: [String: Any] = [
            "withOriginalLanguage": "ja",
            "withOriginCountry": "JP"
        ]
        let movieFilters: [String: Any] = [
            "withOriginalLanguage": "ja"
        ]
        return [
            "id": UUID().uuidString,
            "title": "Anime & Japanese Drama",
            "coverEmoji": "🇯🇵",
            "heroBackdropUrl": tmdbBackdropURL(path: "/1RgPyOhN4DRs225BGTlHJqCudII.jpg"),
            "tileShape": "LANDSCAPE",
            "hideTitle": false,
            "focusGifEnabled": false,
            "sources": [
                tmdbSource(
                    title: "Japanese Series • Popular",
                    mediaType: "tv",
                    sortBy: "popularity.desc",
                    filters: seriesFilters
                ),
                tmdbSource(
                    title: "Japanese Movies • Popular",
                    mediaType: "movie",
                    sortBy: "popularity.desc",
                    filters: movieFilters
                ),
                tmdbSource(
                    title: "Recent Japanese Shows",
                    mediaType: "tv",
                    sortBy: "first_air_date.desc",
                    filters: seriesFilters
                ),
                tmdbSource(
                    title: "Recent Japanese Movies",
                    mediaType: "movie",
                    sortBy: "primary_release_date.desc",
                    filters: movieFilters
                )
            ]
        ]
    }

    private static func asianActionFolder() -> [String: Any] {
        let movieFilters: [String: Any] = [
            "withOriginalLanguage": "zh|ko|ja|th|id|hk",
            "withGenres": "28"
        ]
        let seriesFilters: [String: Any] = [
            "withOriginalLanguage": "zh|ko|ja|th|id|hk",
            "withGenres": "10759"
        ]
        return [
            "id": UUID().uuidString,
            "title": "Asian Action & Martial Arts",
            "coverEmoji": "🥋",
            "heroBackdropUrl": tmdbBackdropURL(path: "/sSIzzVhhLfgLKVBcAUv0X6cLYz9.jpg"),
            "tileShape": "LANDSCAPE",
            "hideTitle": false,
            "focusGifEnabled": false,
            "sources": [
                tmdbSource(
                    title: "Action & Martial Arts Movies",
                    mediaType: "movie",
                    sortBy: "popularity.desc",
                    filters: movieFilters
                ),
                tmdbSource(
                    title: "Asian Action Series",
                    mediaType: "tv",
                    sortBy: "popularity.desc",
                    filters: seriesFilters
                ),
                tmdbSource(
                    title: "Recent Action Movies",
                    mediaType: "movie",
                    sortBy: "primary_release_date.desc",
                    filters: movieFilters
                ),
                tmdbSource(
                    title: "Recent Action Shows",
                    mediaType: "tv",
                    sortBy: "first_air_date.desc",
                    filters: seriesFilters
                )
            ]
        ]
    }

    private static func tmdbSource(
        title: String,
        mediaType: String,
        sortBy: String,
        filters: [String: Any]
    ) -> [String: Any] {
        [
            "provider": "tmdb",
            "tmdbSourceType": "DISCOVER",
            "title": title,
            "mediaType": mediaType,
            "sortBy": sortBy,
            "filters": filters
        ]
    }

    private static func tmdbBackdropURL(path: String) -> String {
        "https://image.tmdb.org/t/p/w1280\(path)"
    }
}
