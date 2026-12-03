import Foundation
import os

/// Fork (FlowNet TV): the profiles that were deleted. Profile ids are never reused, so a deleted
/// profile's id stays retired, and nothing may store data for it again.
///
/// **Durable commit point.** Deleting a profile starts by retiring its id: the retired and
/// pending-sweep sets are one record, written to a file atomically (written aside, then renamed)
/// before `retire` returns. A deletion whose retirement can't be written stops there
/// (`ProfileManager.deleteProfile` throws) and removes nothing. Once retired, the id is never
/// listed again (`ProfileManager.getProfiles` drops it), so a termination right after this point
/// still ends with the profile deleted: its data is erased by the next launch's sweep.
///
/// **Late writes.** Work that captured the id earlier (a sync, a queued save) can still reach a
/// store. A guarded store commits through `commit(owner:write:undo:)`: it writes, then checks the
/// registry, and undoes its own write when the owner is retired. Whatever the interleaving, one of
/// the two removes the data. If the app ends between such a write and its undo, the id is still
/// pending, and the next launch erases it again (`ProfileDataEraser.sweepRetiredProfiles`).
///
/// The lock guards only this registry and is never held while calling other code; the write and
/// the undo run outside it.
enum ProfileRetirement {
    struct State: Codable, Equatable {
        var retired: Set<String> = []
        /// Retired profiles whose data must be erased again at launch, until none is found.
        var pendingSweep: Set<String> = []
    }

    private static let lock = NSLock()
    private static let log = Logger(subsystem: "chav1a.flownet", category: "ProfileRetirement")
    nonisolated(unsafe) private static var storageURL: URL = defaultStorageURL
    nonisolated(unsafe) private static var cached: State?

    /// `Application Support/FlowNet/retired-profiles.json`.
    static var defaultStorageURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("FlowNet", isDirectory: true)
            .appendingPathComponent("retired-profiles.json", isDirectory: false)
    }

    /// Retires `id`; Main is never retired. Returns whether the id is durably retired: false when
    /// the record couldn't be written, and nothing changes then.
    @discardableResult
    static func retire(_ id: String) -> Bool {
        guard !id.isEmpty, id != Profile.mainID else { return false }
        return update { state in
            state.retired.insert(id)
            state.pendingSweep.insert(id)
        }
    }

    static func isRetired(_ id: String?) -> Bool {
        guard let id, !id.isEmpty else { return false }
        lock.lock()
        defer { lock.unlock() }
        return loadedLocked().retired.contains(id)
    }

    /// Retired profiles whose data must be erased again at launch.
    static func pendingSweep() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return loadedLocked().pendingSweep.sorted()
    }

    /// The sweep found nothing left of `id`. It stays retired.
    @discardableResult
    static func markSwept(_ id: String) -> Bool {
        update { state in _ = state.pendingSweep.remove(id) }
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

    /// Applies `change` and writes the record; the change is kept only when the write succeeded.
    private static func update(_ change: (inout State) -> Void) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        var state = loadedLocked()
        let before = state
        change(&state)
        guard state != before else { return true }
        do {
            try FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(state).write(to: storageURL, options: [.atomic])
            cached = state
            return true
        } catch {
            log.error("retired profiles not saved: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    /// The record on disk. Missing: nothing was ever retired. Unreadable: kept aside and logged;
    /// profiles it named that are no longer listed are found again at launch
    /// (`ProfileDataEraser.eraseOrphanedProfiles`).
    private static func loadedLocked() -> State {
        if let cached { return cached }
        var state = State()
        if FileManager.default.fileExists(atPath: storageURL.path) {
            if let data = try? Data(contentsOf: storageURL), let decoded = try? JSONDecoder().decode(State.self, from: data) {
                state = decoded
            } else {
                let aside = storageURL.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
                try? FileManager.default.moveItem(at: storageURL, to: aside)
                log.error("retired profiles unreadable; kept aside as \(aside.lastPathComponent, privacy: .public)")
            }
        }
        cached = state
        return state
    }

    /// For tests: keep the record in another file (nil: back to the app's), read afresh.
    static func useStorageForTesting(_ url: URL?) {
        lock.lock()
        defer { lock.unlock() }
        storageURL = url ?? defaultStorageURL
        cached = nil
    }

    /// For tests: forget what was read, as a relaunch would.
    static func reloadForTesting() {
        lock.lock()
        defer { lock.unlock() }
        cached = nil
    }
}
