import Foundation

struct StremioManifest: Decodable {
    let id: String?
    let name: String?
    let version: String?
    let description: String?
    let catalogs: [StremioManifestCatalog]?
    /// Stremio manifests carry `logo` (wide/wordmark) and/or `icon` (square).
    let logo: String?
    let icon: String?

    /// Absolute artwork URL, preferring the logo. A manifest may give a path
    /// relative to its own location ("/logo.png"), which has to be resolved
    /// against the manifest URL or it loads nothing.
    func artworkURL(relativeTo manifestURL: URL) -> URL? {
        for candidate in [logo, icon] {
            guard let raw = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else { continue }
            if let absolute = URL(string: raw), absolute.scheme != nil { return absolute }
            if let resolved = URL(string: raw, relativeTo: manifestURL)?.absoluteURL {
                return resolved
            }
        }
        return nil
    }

    static func fetch(from manifestURL: URL) async -> StremioManifest? {
        guard let data = await StremioManifestDataCache.shared.data(for: manifestURL) else {
            return nil
        }
        return try? JSONDecoder().decode(StremioManifest.self, from: data)
    }
}

struct StremioManifestCatalog: Decodable {
    let type: String?
    let id: String?
    let name: String?
    let showInHome: Bool?
    let extra: [StremioManifestCatalogExtra]?
    let extraRequired: [String]?

    var eligibleForHome: Bool {
        let required = requiredExtraNames
        if showInHome == false || required.contains("search") { return false }
        return required.allSatisfy { $0 == "genre" }
    }

    var requiresGenre: Bool { requiredExtraNames.contains("genre") }

    var firstGenreOption: String? {
        extra?.first { $0.name.lowercased() == "genre" }?.options?.first
    }

    private var requiredExtraNames: [String] {
        let structured = (extra ?? [])
            .filter { $0.isRequired == true }
            .map { $0.name.lowercased() }
        let legacy = (extraRequired ?? []).map { $0.lowercased() }
        return structured + legacy
    }

    func settingsKey(addonID: String) -> String? {
        guard let type, let id else { return nil }
        return TVHomeCatalogOrder.catalogSettingsKey(
            addonId: addonID,
            contentType: type,
            catalogId: id
        )
    }
}

struct StremioManifestCatalogExtra: Decodable {
    let name: String
    let isRequired: Bool?
    let options: [String]?
}
