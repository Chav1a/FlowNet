import Foundation

/// Fork (FlowNet TV): the profiles that were deleted. Profile ids are never reused, so a deleted
/// profile's id stays retired, and nothing may store data for it again.
///
/// Deleting a profile retires its id first and erases its data second (`ProfileDataEraser`). Work
/// that captured the id earlier (a sync, a queued save) can still reach a store afterwards. A
/// guarded store therefore commits through `commit(owner:write:undo:)`: it writes, then checks the
/// registry, and undoes its own write when the owner is retired. Whatever the interleaving, one of
/// the two removes the data: a write that finished before the retirement is erased by the eraser,
/// and a write that finishes after it sees the retirement and undoes itself. No lock is held
/// across the write, so a store's own locks never wait on this one.
///
/// A path that isn't guarded is covered once more at the next launch: retired profiles that were
/// not swept since their deletion are erased again (`ProfileDataEraser.sweepRetiredProfiles`).
enum ProfileRetirement {
    static let retiredKey = "flownet.profiles.retired.v1"
    static let pendingSweepKey = "flownet.profiles.retiredPendingSweep.v1"

    private static let lock = NSLock()
    nonisolated(unsafe) private static var defaults: UserDefaults = .standard
    nonisolated(unsafe) private static var retired: Set<String>?

    /// Retires `id`; Main is never retired. Returns whether the id is retired afterwards.
    @discardableResult
    static func retire(_ id: String) -> Bool {
        guard !id.isEmpty, id != Profile.mainID else { return false }
        lock.lock()
        defer { lock.unlock() }
        var set = loadedLocked()
        guard set.insert(id).inserted else { return true }
        retired = set
        defaults.set(Array(set).sorted(), forKey: retiredKey)
        var pending = Set(defaults.stringArray(forKey: pendingSweepKey) ?? [])
        pending.insert(id)
        defaults.set(Array(pending).sorted(), forKey: pendingSweepKey)
        return true
    }

    static func isRetired(_ id: String?) -> Bool {
        guard let id, !id.isEmpty else { return false }
        lock.lock()
        defer { lock.unlock() }
        return loadedLocked().contains(id)
    }

    /// Retired profiles whose data must be erased once more at launch.
    static func pendingSweep() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return (defaults.stringArray(forKey: pendingSweepKey) ?? []).sorted()
    }

    static func markSwept(_ id: String) {
        lock.lock()
        defer { lock.unlock() }
        let pending = (defaults.stringArray(forKey: pendingSweepKey) ?? []).filter { $0 != id }
        defaults.set(pending, forKey: pendingSweepKey)
    }

    /// Runs `write` for data owned by `owner` (nil: not owned by one profile). Refuses a retired
    /// owner, and undoes the write when the owner was retired while it ran. Returns whether the
    /// data was written and kept.
    @discardableResult
    static func commit(owner: String?, write: () -> Bool, undo: () -> Void) -> Bool {
        guard let owner, !owner.isEmpty else { return write() }
        guard !isRetired(owner) else { return false }
        let written = write()
        guard isRetired(owner) else { return written }
        undo()
        return false
    }

    private static func loadedLocked() -> Set<String> {
        if let retired { return retired }
        let loaded = Set(defaults.stringArray(forKey: retiredKey) ?? [])
        retired = loaded
        return loaded
    }

    /// For tests: point the registry at other defaults (nil: back to `.standard`).
    static func useDefaultsForTesting(_ testDefaults: UserDefaults?) {
        lock.lock()
        defer { lock.unlock() }
        defaults = testDefaults ?? .standard
        retired = nil
    }
}
