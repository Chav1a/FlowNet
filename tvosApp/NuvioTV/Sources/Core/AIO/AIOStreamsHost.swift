import Foundation

/// Fork (FlowNet TV): the built-in AIOStreams (Node.js on the Apple TV) is removed, and with it its
/// settings, its account sync and the plugins' bridge to it. What stays is recognising the address
/// it served its add-on at (127.0.0.1, ports 8770/8767), so an add-on list saved by an earlier
/// build skips it instead of asking a server that no longer exists. The account's AIOStreams
/// feature is passed through unchanged by `NuvioSyncService`, and settings earlier builds stored
/// are left as they are. AIOStreams installed as an ordinary Stremio add-on from elsewhere is
/// unaffected. See FORK.md, "Removed integrations".
enum AIOStreamsHost {
    static let aioPort = 8770
    static let lanPort = 8767

    /// The address the removed built-in AIOStreams served its add-on at.
    static func isAIOAddon(_ manifestURL: URL) -> Bool {
        guard let port = manifestURL.port, port == aioPort || port == lanPort,
              manifestURL.path.contains("/stremio/") else { return false }
        return manifestURL.host == "127.0.0.1"
    }
}
