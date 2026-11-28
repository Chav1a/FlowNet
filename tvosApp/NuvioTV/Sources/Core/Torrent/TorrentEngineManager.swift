import Foundation
import Combine

// Fork (FlowNet TV): native torrent (P2P) playback is removed. FlowNet TV carries no torrent
// engine (LibTorrentEngine is gone), never joins a swarm and never uploads to peers. This type keeps
// upstream's interface so the shared player and picker code compiles unchanged, but it can't
// start anything: `startStream` always fails, and nothing is ever "streaming". The callers only
// reach it when `TorrentSettings.isEnabled()` is true, which it never is. See FORK.md.
@MainActor
final class TorrentEngineManager: ObservableObject {
    static let shared = TorrentEngineManager()

    @Published private(set) var activeStats = SwarmStats()
    @Published private(set) var activeDiagnostics: TorrentSwarmDiagnostics?
    @Published private(set) var startupStage: String?
    @Published private(set) var isStreaming = false
    @Published private(set) var currentInfoHash: String?

    private(set) var activeStreamURL: URL?
    private(set) var activeIdentity: TorrentStreamIdentity?

    private init() {}

    func isActiveStreamURL(_ urlString: String?) -> Bool { false }

    nonisolated static func shouldReuseActiveSession(
        isStreaming: Bool,
        hasActiveSession: Bool,
        activeIdentity: TorrentStreamIdentity?,
        activeStreamURL: URL?,
        requestedIdentity: TorrentStreamIdentity
    ) -> URL? {
        nil
    }

    nonisolated static func remember(identity: TorrentStreamIdentity, playbackURL: String) {}

    nonisolated static func isExcluded(
        infoHash: String,
        fileIdx: Int?,
        filename: String?,
        excludedPlaybackURLs: Set<String>
    ) -> Bool {
        false
    }

    /// Always fails: FlowNet TV has no torrent engine.
    func startStream(
        infoHash: String,
        fileIdx: Int? = nil,
        trackers: [String]? = nil,
        filename: String? = nil,
        timeout: TimeInterval = 40
    ) async throws -> URL {
        throw TorrentEngineError.failedToStart
    }

    func stopActiveStream(for sourceURL: URL) async {}
}
