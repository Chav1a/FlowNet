import Foundation

// Fork (FlowNet TV): the Real-Debrid, TorBox and Premiumize cache checks are removed with their
// integrations. The types stay for the shared stream presentation; nothing is ever asked. See
// FORK.md.

struct LocalDebridCachedItem: Sendable {
    let name: String?
    let size: Int64?
}

enum LocalDebridCacheStatus: Sendable {
    case cached(LocalDebridCachedItem)
    case notCached
    case unknown
}

struct LocalDebridService: Sendable {
    init(session: URLSession = .shared) {}

    /// Always unknown, without any request.
    func checkCached(
        provider: DebridProviderKind,
        apiKey: String,
        hashes: [String]
    ) async -> [String: LocalDebridCacheStatus] {
        let normalized = hashes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        return Dictionary(normalized.map { ($0, LocalDebridCacheStatus.unknown) }, uniquingKeysWith: { first, _ in first })
    }

    static func resetRealDebridAvailabilityCacheForTesting() async {}
}
