import Foundation

// Fork (FlowNet TV): the Real-Debrid, TorBox and Premiumize integrations are removed: no resolving,
// no cache checks, no device sign-in. What stays is what the Nuvio account sync needs to carry a
// profile's stored debrid values through unchanged (`DebridProviderKind`, `DebridCredentials`),
// and helpers the rest of the app shares (`DebridVideo` for Usenet releases, the query-value
// character set). See FORK.md, "Removed integrations".

/// Provider identifiers stored under `SettingsKey.debridProvider` and synced with the Nuvio
/// account; kept so stored and synced values stay readable.
enum DebridProviderKind: String, CaseIterable {
    case none = "None"
    case realDebrid = "Real-Debrid"
    case allDebrid = "AllDebrid"
    case premiumize = "Premiumize"
    case debridLink = "Debrid-Link"
    case torbox = "TorBox"

    init(settingsValue: String?) {
        self = DebridProviderKind(rawValue: settingsValue ?? "None") ?? .none
    }

    /// Android TV `debrid_settings.preferred_resolver_provider_id` values.
    var androidProviderId: String? {
        switch self {
        case .torbox: return "torbox"
        case .premiumize: return "premiumize"
        case .realDebrid: return "realdebrid"
        case .none, .allDebrid, .debridLink: return nil
        }
    }

    init(androidProviderId: String?) {
        switch (androidProviderId ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "torbox": self = .torbox
        case "premiumize": self = .premiumize
        case "realdebrid", "real-debrid", "real_debrid": self = .realDebrid
        default: self = .none
        }
    }
}

// MARK: - Shared helpers

extension CharacterSet {
    /// Characters allowed unescaped inside a single URL query value.
    static let urlQueryValueAllowed: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.remove(charactersIn: "&=?+")
        return set
    }()
}

enum DebridVideo {
    static let extensions: Set<String> = [
        "mkv", "mp4", "avi", "mov", "wmv", "flv", "webm",
        "m4v", "mpg", "mpeg", "ts", "m2ts", "vob", "ogv",
        "iso", "img"
    ]

    /// Whether a file path looks like a playable video (by extension).
    static func isPlayable(_ path: String) -> Bool {
        guard let ext = path.split(separator: ".").last?.lowercased() else { return false }
        return extensions.contains(ext)
    }

    /// A release's sample clip (`Show.S01E05.1080p-GRP-sample.mkv`, `Sample/show.s01e05.mkv`).
    /// For episode names, treat text before the episode marker as a possible title.
    static func isSample(_ path: String) -> Bool {
        let components = path.replacingOccurrences(of: "\\", with: "/").split(separator: "/").map(String.init)
        guard let filename = components.last else { return false }
        let samplePattern = "(?<![a-z0-9])sample(?![a-z0-9])"
        let episodePattern = #"(?i)(?:^|[^a-z0-9])(?:s\d+e\d+|\d+x\d+)(?![0-9])"#
        if let episode = filename.range(of: episodePattern, options: .regularExpression) {
            if components.dropLast().contains(where: { $0.caseInsensitiveCompare("sample") == .orderedSame }) {
                return true
            }
            return filename[episode.upperBound...].range(
                of: samplePattern, options: [.regularExpression, .caseInsensitive]
            ) != nil
        }
        return path.range(of: samplePattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
