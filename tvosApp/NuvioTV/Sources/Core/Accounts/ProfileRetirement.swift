import Foundation
import os

/// Serializes retirement publication and admission to profile-owned writes.
/// Store operations run outside the lock. In-flight writers keep cleanup pending.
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

    nonisolated(unsafe) private static var writers: [String: Int] = [:]
    private static let establishedKey = "flownet.profiles.retirementFile.v1"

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
        guard validOwner(id), id != Profile.mainID else { return false }
        return update { state in
            state.retired.insert(id)
            state.pendingSweep.insert(id)
        }
    }

    static func isRetired(_ id: String?) -> Bool {
        guard let id, !id.isEmpty else { return false }
        lock.lock()
        defer { lock.unlock() }
        return (try? loadedLocked().retired.contains(id)) ?? true
    }

    /// Retired profiles whose data must be erased again at launch.
    static func pendingSweep() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return (try? loadedLocked().pendingSweep.sorted()) ?? []
    }

    /// The sweep found nothing left of `id`. It stays retired.
    @discardableResult
    static func markSwept(_ id: String) -> Bool {
        update { state in
            if writers[id] == nil { state.pendingSweep.remove(id) }
        }
    }

    /// Runs `write` for data owned by `owner` (nil: not owned by one profile). Refuses a retired
    /// owner, and undoes the write when the owner was retired while it ran. Returns whether the
    /// data was written and kept.
    @discardableResult
    static func commit(owner: String?, write: () -> Bool, undo: () -> Void) -> Bool {
        guard let owner, !owner.isEmpty else { return write() }
        lock.lock()
        guard let state = try? loadedLocked(), !state.retired.contains(owner) else {
            lock.unlock()
            return false
        }
        writers[owner, default: 0] += 1
        lock.unlock()
        defer {
            lock.lock()
            if writers[owner] == 1 { writers.removeValue(forKey: owner) }
            else { writers[owner, default: 1] -= 1 }
            lock.unlock()
        }
        let written = write()
        guard isRetired(owner) else { return written }
        undo()
        return false
    }

    /// Applies `change` and writes the record; the change is kept only when the write succeeded.
    private static func update(_ change: (inout State) -> Void) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard var state = try? loadedLocked() else { return false }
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

    static func verifyAvailable() throws {
        lock.lock()
        defer { lock.unlock() }
        _ = try loadedLocked()
    }

    private static func loadedLocked() throws -> State {
        if let cached { return cached }
        let state: State
        let production = storageURL == defaultStorageURL
        do {
            state = try JSONDecoder().decode(State.self, from: Data(contentsOf: storageURL))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            let defaults = UserDefaults.standard
            guard !production || !defaults.bool(forKey: establishedKey) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            state = production ? (try checkpointState(in: defaults) ?? State()) : State()
            try validate(state)
            try FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(state).write(to: storageURL, options: .atomic)
        }
        try validate(state)
        if production { UserDefaults.standard.set(true, forKey: establishedKey) }
        cached = state
        return state
    }

    /// Reads only evidence created by independent FlowNet, without initializing or
    /// migrating the registry. Setup can use it before deciding whether to erase anything.
    static func hasIndependentEvidence(
        in defaults: UserDefaults, at url: URL, read: (URL) throws -> Data
    ) throws -> Bool {
        let checkpoint = try checkpointState(in: defaults)
        let established = defaults.object(forKey: establishedKey)
        if let established, (established as? Bool) != true { throw CocoaError(.fileReadCorruptFile) }

        let bytes: Data
        do {
            bytes = try read(url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            guard established == nil else { throw CocoaError(.fileReadCorruptFile) }
            if let checkpoint, checkpoint.retired.isEmpty { throw CocoaError(.fileReadCorruptFile) }
            return checkpoint != nil
        }
        let state = try JSONDecoder().decode(State.self, from: bytes)
        try validate(state)
        if let checkpoint, !checkpoint.retired.isSubset(of: state.retired) {
            throw CocoaError(.fileReadCorruptFile)
        }
        return true
    }

    private static func checkpointState(in defaults: UserDefaults) throws -> State? {
        func ids(_ key: String) throws -> Set<String>? {
            guard let value = defaults.object(forKey: key) else { return nil }
            guard let ids = value as? [String] else { throw CocoaError(.fileReadCorruptFile) }
            return Set(ids)
        }

        let retired = try ids("flownet.profiles.retired.v1")
        let pending = try ids("flownet.profiles.retiredPendingSweep.v1")
        guard retired != nil || pending != nil else { return nil }
        let all = (retired ?? []).union(pending ?? [])
        let state = State(retired: all, pendingSweep: all)
        try validate(state)
        return state
    }

    private static func validOwner(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 64 && id != "default" &&
            id.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) ||
                (97...122).contains($0) || $0 == 45 || $0 == 95 }
    }

    private static func validate(_ state: State) throws {
        guard state.pendingSweep.isSubset(of: state.retired),
              state.retired.allSatisfy({ validOwner($0) && $0 != Profile.mainID }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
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
