import Foundation

/// One token refresh per key at a time, for the trackers whose refresh tokens rotate (Trakt,
/// Simkl, MDBList). Their auth services are short-lived and built in many places (Home rows,
/// Details, sync, playback); without this, refreshes started together send the same refresh
/// token, and the provider's rejection of the reused one could clear the session that the first
/// refresh had just renewed. Each service keeps its own coordinator.
actor TokenRefreshCoordinator {
    private struct Entry {
        let generation: Int
        let task: Task<Bool, Never>
    }

    private var nextGeneration = 0
    private var entries: [String: Entry] = [:]

    /// Runs `operation`, or waits for the one already running under `key`. `joined` is true
    /// when the caller waited for a refresh another caller started.
    func refresh(key: String, operation: @escaping () async -> Bool) async -> (succeeded: Bool, joined: Bool) {
        if let existing = entries[key] {
            return (await existing.task.value, true)
        }
        nextGeneration &+= 1
        let generation = nextGeneration
        let task = Task { await operation() }
        entries[key] = Entry(generation: generation, task: task)

        let result = await task.value
        if entries[key]?.generation == generation {
            entries.removeValue(forKey: key)
        }
        return (result, false)
    }
}
