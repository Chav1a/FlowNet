import Foundation

/// Fork (FlowNet TV): the built-in AIOStreams (Node.js on the Apple TV) is removed. FlowNet TV
/// carries no Node.js runtime and no AIOStreams installer, starts nothing and serves nothing.
/// This type keeps upstream's interface so the shared add-on, plugin and sync code compiles
/// unchanged; every answer says AIOStreams isn't here. A leftover local AIOStreams add-on address
/// (127.0.0.1, ports 8770/8767) is still recognised so the stream list skips it instead of
/// asking a server that no longer exists. AIOStreams installed as an ordinary Stremio add-on from
/// elsewhere is unaffected. See FORK.md.
@MainActor
final class AIOStreamsHost: ObservableObject {
    static let shared = AIOStreamsHost()

    nonisolated static let aioPort = 8770
    nonisolated static let lanPort = 8767

    // Upstream's setting keys, kept so stored and synced values stay readable.
    nonisolated static let autoStartKey = "aio.experiment.autoStart"
    nonisolated static let addonKey = "aio.experiment.addonEnabled"
    nonisolated static let detailedLogKey = "aio.experiment.detailedLog"
    nonisolated static let sourceKey = "aio.experiment.source"
    nonisolated static let animeRequestKey = "aio.experiment.animeRequest"
    nonisolated static let defaultSource = "ghcr.io/viren070/aiostreams"
    nonisolated static let addonChangedNotification = Notification.Name("nuvio.aio.experiment.addonChanged")

    enum AnimeRequest: String, CaseIterable {
        case aniList = "anilist"
        case converted
        case both
    }

    private init() {}

    /// Never: there is no AIOStreams here.
    nonisolated static var isServingAddon: Bool { false }

    nonisolated static func aioAddonURLs(besides installed: [URL]) -> [URL] { [] }

    nonisolated static func startingAddonURL(besides installed: [URL]) -> URL? { nil }

    nonisolated static func waitForAddon(seconds: TimeInterval) async -> URL? { nil }

    nonisolated static func waitWhileWaking(for url: URL) async {}

    nonisolated static var animeRequestSetting: AnimeRequest {
        UserDefaults.standard.string(forKey: animeRequestKey).flatMap(AnimeRequest.init(rawValue:)) ?? .both
    }

    /// The address the removed built-in AIOStreams served its add-on at.
    nonisolated static func isAIOAddon(_ manifestURL: URL) -> Bool {
        guard let port = manifestURL.port, port == aioPort || port == lanPort,
              manifestURL.path.contains("/stremio/") else { return false }
        return manifestURL.host == "127.0.0.1"
    }

    /// None: the removed built-in AIOStreams' add-on is never asked.
    nonisolated static func requestIDs(
        videoId: String,
        alternatives: [String],
        request: AnimeRequest = animeRequestSetting,
        supports: (String) -> Bool
    ) -> [String] {
        []
    }

    func noteAnimeSearch(_ text: String) {}

    func startIfWanted() {}

    func syncedFromAccount(_ imported: AIOSettingsSync.Imported) {}

    @discardableResult
    nonisolated static func saveBackup(_ data: Data) -> Bool { false }

    nonisolated static func loadBackup() -> [String: Any]? { nil }

    nonisolated static func note(_ text: String) {}
}
