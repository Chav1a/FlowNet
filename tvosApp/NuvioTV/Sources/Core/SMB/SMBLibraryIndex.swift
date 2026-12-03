import Foundation

/// One resolved SMB file within a title. `season`/`episode` are set only when
/// the parent title is a series.
struct SMBIndexedFile: Codable, Equatable, Sendable {
    let serverID: String
    let share: String
    /// Share-relative path, e.g. `"Movies/Foo (2020)/Foo.mkv"`.
    let path: String
    let filename: String
    let size: Int64
    var season: Int?
    var episode: Int?

    /// `smb://host[:port]/share/path` — what `AetherPlaybackController` opens
    /// and what backs the synthetic "Local (SMB)" stream's `NuvioStream.url`.
    /// `host` is not stored on the file (only on `SMBServerConfig`); callers
    /// build the full URL once they have both.
    func streamPath(hostAndPort: String) -> String {
        "smb://\(hostAndPort)/\(share)/\(path)"
    }
}

/// A local title the scanner matched to a real Cinemeta id. Metadata itself
/// is never stored here — it's re-fetched through the same `getMetadata` path
/// remote catalog rows use, which is the entire point of resolving to a real
/// id instead of caching the filename's guess.
struct SMBIndexedTitle: Codable, Equatable, Sendable {
    let contentId: String
    let type: String
    let year: Int?
    var files: [SMBIndexedFile]
}

/// Persisted record of every server's scan results: `contentId → files`. This
/// is the durable index — small (ids and paths, not artwork or descriptions)
/// and must survive app eviction, unlike the Caches-backed continue-watching
/// snapshot (`Models/CatalogModels.swift`, whose own comment notes Caches is
/// evictable and Application Support only worked in the Simulator on tvOS).
/// Stored as a JSON file per profile (`LargePayloadStore`); a copy an earlier
/// build left in the profile's `UserDefaults` is moved there on first load.
@MainActor
final class SMBLibraryIndex: ObservableObject {
    static let shared = SMBLibraryIndex()

    static let changedNotification = Notification.Name("nuvio.tv.smb.library.changed")

    @Published private(set) var titlesByServerID: [String: [SMBIndexedTitle]] = [:]

    private var loadedProfileID: String?

    private init() { reload() }

    func reload() {
        guard let profileID = ProfileSettings.activeProfileID else {
            loadedProfileID = nil
            titlesByServerID = [:]
            return
        }
        var titles: [String: [SMBIndexedTitle]] = [:]
        let admitted = ProfileSettings.commitPreferences(for: profileID) { suite in
            titles = Self.load(profileID: profileID, in: suite, migrate: true) ?? [:]
        }
        loadedProfileID = admitted ? profileID : nil
        titlesByServerID = admitted ? titles : [:]
    }

    /// All indexed titles across every server, ordered by
    /// `SMBServerStore.servers` when possible. Falls back to appending any
    /// server id `SMBServerStore` doesn't currently know about (rather than
    /// silently dropping its titles) — the two stores are kept in sync in
    /// normal operation (`SMBServerStore.remove` clears the matching index
    /// entry), but a title must never simply vanish if they ever diverge.
    func titles() -> [SMBIndexedTitle] {
        guard let loadedProfileID, loadedProfileID == ProfileSettings.activeProfileID else { return [] }
        let orderedServerIDs = SMBServerStore.shared.servers.map(\.id)
        let ordered = orderedServerIDs.flatMap { titlesByServerID[$0] ?? [] }
        let knownIDs = Set(orderedServerIDs)
        let unordered = titlesByServerID
            .filter { !knownIDs.contains($0.key) }
            .values
            .flatMap { $0 }
        return ordered + unordered
    }

    func files(forContentId contentId: String, season: Int?, episode: Int?) -> [SMBIndexedFile] {
        let canonicalTarget = NuvioMeta.canonicalImdbID(from: contentId) ?? contentId
        return titles()
            .first { (NuvioMeta.canonicalImdbID(from: $0.contentId) ?? $0.contentId) == canonicalTarget }?
            .files
            .filter { $0.season == season && $0.episode == episode }
            ?? []
    }

    /// Called by the server store while admission is held for the captured suite.
    func save(_ titles: [SMBIndexedTitle]?, forServerID serverID: String, profileID: String, in suite: UserDefaults) -> Bool {
        guard var indexed = Self.load(profileID: profileID, in: suite, migrate: false) else { return false }
        if titles == nil, indexed[serverID] == nil { return true }
        indexed[serverID] = titles
        guard let data = try? JSONEncoder().encode(indexed),
              LargePayloadStore.write(data, key: Self.storageKey(for: profileID), directory: Self.storageDirectoryName, owner: profileID) else {
            return false
        }
        Self.removeLegacy(profileID: profileID, in: suite)
        return true
    }

    func indexChanged(for profileID: String) {
        guard ProfileSettings.activeProfileID == profileID else { return }
        reload()
        NotificationCenter.default.post(name: Self.changedNotification, object: nil)
    }

    /// The same directory and exact profile key are used by the retirement sweep.
    nonisolated static let storageDirectoryName = "smbLibraryIndex"

    nonisolated static func storageKey(for profileID: String) -> String {
        "smbLibraryIndex.\(profileID)"
    }

    private static func load(profileID: String, in suite: UserDefaults, migrate: Bool) -> [String: [SMBIndexedTitle]]? {
        let key = storageKey(for: profileID)
        if let data = LargePayloadStore.read(key: key, directory: storageDirectoryName) {
            return try? JSONDecoder().decode([String: [SMBIndexedTitle]].self, from: data)
        }
        // A failed file read must not permit replacing an existing profile index.
        guard LargePayloadStore.keysIfReadable(directory: storageDirectoryName)?.contains(key) == false else { return nil }
        let legacy = suite.object(forKey: SettingsKey.smbLibraryIndex)
            ?? (profileID == Profile.mainID ? UserDefaults.standard.object(forKey: SettingsKey.smbLibraryIndex) : nil)
        guard let legacy else { return [:] }
        guard let data = legacy as? Data,
              let decoded = try? JSONDecoder().decode([String: [SMBIndexedTitle]].self, from: data) else { return nil }
        if migrate, LargePayloadStore.write(data, key: key, directory: storageDirectoryName, owner: profileID) {
            removeLegacy(profileID: profileID, in: suite)
        }
        return decoded
    }

    private static func removeLegacy(profileID: String, in suite: UserDefaults) {
        suite.removeObject(forKey: SettingsKey.smbLibraryIndex)
        if profileID == Profile.mainID {
            UserDefaults.standard.removeObject(forKey: SettingsKey.smbLibraryIndex)
        }
    }
}
