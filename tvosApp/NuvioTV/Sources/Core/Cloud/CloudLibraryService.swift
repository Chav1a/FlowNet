import Foundation

// Fork (FlowNet TV): the TorBox and Premiumize Cloud Library is removed with their integrations.
// No provider is ever connected, so Library shows no Cloud Library entry and nothing is requested.
// The generic batch loader stays for the shared Cloud Library view model. See FORK.md.

enum CloudLibraryError: Error { case request }

struct ConnectedCloudProvider: Identifiable, Hashable {
    let id: String
    let displayName: String
    let apiKey: String

    static func == (lhs: ConnectedCloudProvider, rhs: ConnectedCloudProvider) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct CloudLibraryService {
    init(store: UserDefaults) {}

    var connectedProviders: [ConnectedCloudProvider] { [] }

    var provider: CloudLibraryProvider? { nil }

    var isAvailable: Bool { false }

    var providerName: String? { nil }

    func loadItems(providerId: String? = nil) async throws -> [CloudItem] {
        try Task.checkCancellation()
        throw CloudLibraryError.request
    }

    /// A successful empty response is different from an unavailable provider.
    /// Keep partial results, but never report total failure as an empty library.
    static func loadProviderItems(
        _ requests: [(provider: CloudLibraryProvider, apiKey: String)]
    ) async throws -> [CloudItem] {
        try Task.checkCancellation()
        return try await withThrowingTaskGroup(of: Result<[CloudItem], Error>.self) { group in
            for request in requests {
                group.addTask {
                    do {
                        try Task.checkCancellation()
                        let items = try await request.provider.listItems(apiKey: request.apiKey)
                        try Task.checkCancellation()
                        return .success(items)
                    } catch {
                        if Task.isCancelled || error is CancellationError {
                            throw CancellationError()
                        }
                        return .failure(error)
                    }
                }
            }

            var all: [CloudItem] = []
            var successes = 0
            var failure: Error?
            for try await result in group {
                try Task.checkCancellation()
                switch result {
                case let .success(items):
                    successes += 1
                    all.append(contentsOf: items)
                case let .failure(error):
                    failure = error
                }
            }
            try Task.checkCancellation()
            guard successes > 0 else { throw failure ?? CloudLibraryError.request }
            return all
        }
    }

    func resolve(item: CloudItem, file: CloudFile) async -> CloudPlaybackResult {
        .missingCredentials
    }
}
