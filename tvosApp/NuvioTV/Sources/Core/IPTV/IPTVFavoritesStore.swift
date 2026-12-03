import Foundation
import CryptoKit

/// Device-local favorites. Values contain only a source UUID and a digest,
/// never a channel URL, portal command, token or MAC address.
struct IPTVFavoritesStore {
    private static let storageKey = "nuvio.tv.iptv.favorites.v1"
    private static let orderStorageKey = "nuvio.tv.iptv.favorites.order.v1"
    let profileID: String
    private var defaults: UserDefaults { ProfileSettings.store(for: profileID) }

    func load() -> Set<String> {
        Set(defaults.stringArray(forKey: Self.storageKey) ?? [])
    }

    func save(_ favorites: Set<String>) {
        ProfileSettings.commitPreferences(for: profileID) { suite in
            suite.set(favorites.sorted(), forKey: Self.storageKey)
            let order = suite.stringArray(forKey: Self.orderStorageKey) ?? []
            suite.set(Self.unique(order.filter { favorites.contains($0) }), forKey: Self.orderStorageKey)
        }
    }

    func loadOrder() -> [String] {
        Self.unique(defaults.stringArray(forKey: Self.orderStorageKey) ?? [])
    }

    func saveOrder(_ order: [String]) {
        ProfileSettings.commitPreferences(for: profileID) {
            $0.set(Self.unique(order), forKey: Self.orderStorageKey)
        }
    }

    static func removeAll(from defaults: UserDefaults) {
        defaults.removeObject(forKey: storageKey)
        defaults.removeObject(forKey: orderStorageKey)
    }

    private static func unique(_ order: [String]) -> [String] {
        var seen = Set<String>()
        return order.filter { seen.insert($0).inserted }
    }

    /// Keeps stored order, inserts legacy favorites in playlist order, and drops stale keys.
    func reconciledOrder(_ order: [String], playlistOrder: [String], favorites: Set<String>) -> [String] {
        var seen = Set<String>()
        return (order + playlistOrder).filter {
            favorites.contains($0) && seen.insert($0).inserted
        }
    }

    static func key(sourceID: UUID, channelID: String) -> String {
        let hash = SHA256.hash(data: Data(channelID.utf8)).map { String(format: "%02x", $0) }.joined()
        return "\(sourceID.uuidString):\(hash)"
    }

    static func removingSource(_ sourceID: UUID, from favorites: Set<String>) -> Set<String> {
        let prefix = "\(sourceID.uuidString):"
        return Set(favorites.filter { !$0.hasPrefix(prefix) })
    }
}
