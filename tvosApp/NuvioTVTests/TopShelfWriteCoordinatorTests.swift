import XCTest
@testable import NuvioTV

final class TopShelfWriteCoordinatorTests: XCTestCase {
    func testOlderDetachedCompletionCannotReplaceNewerFeed() {
        let coordinator = TopShelfWriteCoordinator()
        let old = coordinator.beginWrite()
        let newest = coordinator.beginWrite()
        var feed = "initial"

        XCTAssertTrue(coordinator.commitIfCurrent(newest) { feed = "new" })
        XCTAssertFalse(coordinator.commitIfCurrent(old) { feed = "old" })

        XCTAssertEqual(feed, "new")
    }

    func testNewWriteCanReplaceAnAlreadyCommittedOldFeed() {
        let coordinator = TopShelfWriteCoordinator()
        let old = coordinator.beginWrite()
        var feed = "initial"
        XCTAssertTrue(coordinator.commitIfCurrent(old) { feed = "old" })

        let newest = coordinator.beginWrite()
        XCTAssertTrue(coordinator.commitIfCurrent(newest) { feed = "new" })

        XCTAssertEqual(feed, "new")
    }

    func testOnlyLatestOfSeveralSnapshotsCanCommit() {
        let coordinator = TopShelfWriteCoordinator()
        let generations = (0..<4).map { _ in coordinator.beginWrite() }
        var committed: [Int] = []

        for index in generations.indices.reversed() {
            let accepted = coordinator.commitIfCurrent(generations[index]) { committed.append(index) }
            XCTAssertEqual(accepted, index == generations.count - 1)
        }

        XCTAssertEqual(committed, [3])
    }

    func testNewEmptyFeedCannotBeRepopulatedByOldSnapshot() {
        let coordinator = TopShelfWriteCoordinator()
        let old = coordinator.beginWrite()
        let cleared = coordinator.beginWrite()
        var feed = ["initial"]

        XCTAssertTrue(coordinator.commitIfCurrent(cleared) { feed = [] })
        XCTAssertFalse(coordinator.commitIfCurrent(old) { feed = ["old"] })

        XCTAssertTrue(feed.isEmpty)
    }
}

final class TopShelfPublicationTests: XCTestCase {
    private let fileManager = FileManager.default
    private var group: URL!

    override func setUpWithError() throws {
        group = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: group, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try fileManager.removeItem(at: group)
    }

    private func publication(fileManager: FileManager = .default) -> TopShelfPublication {
        TopShelfPublication(
            root: group.appendingPathComponent("Library/Caches/FlowNetShelf.v2", isDirectory: true),
            installation: group.appendingPathComponent("FlowNet.app"),
            fileManager: fileManager
        )
    }

    func testChangingOwnerKeepsCurrentGenerationAndPreservesUnrelatedData() throws {
        let shelf = publication()
        try shelf.setOwner("Kids")
        let old = try XCTUnwrap(shelf.directory(for: "Kids"))
        let payload = Data("sentinel".utf8)
        let unrelated = group.appendingPathComponent("another-app.json")
        let settings = shelf.root.appendingPathComponent("settings.json")
        let unrelatedDirectory = shelf.root.appendingPathComponent("other-cache", isDirectory: true)
        let uuidFile = shelf.root.appendingPathComponent(UUID().uuidString)
        let link = shelf.root.appendingPathComponent(UUID().uuidString)
        try payload.write(to: old.appendingPathComponent("feed.json"))
        try payload.write(to: unrelated)
        try payload.write(to: settings)
        try payload.write(to: uuidFile)
        try fileManager.createDirectory(at: unrelatedDirectory, withIntermediateDirectories: false)
        try fileManager.createSymbolicLink(at: link, withDestinationURL: unrelatedDirectory)

        try shelf.setOwner("Main")
        let current = try XCTUnwrap(shelf.directory(for: "Main"))
        XCTAssertNotEqual(old, current)
        XCTAssertNil(shelf.directory(for: "Kids"))
        XCTAssertFalse(fileManager.fileExists(atPath: old.path))
        let feed = current.appendingPathComponent("feed.json")
        try payload.write(to: feed)
        try shelf.setOwner("Main")
        XCTAssertEqual(shelf.directory, current)
        XCTAssertEqual(try Data(contentsOf: feed), payload)

        try shelf.setOwner(nil)
        XCTAssertNil(shelf.directory)
        XCTAssertFalse(fileManager.fileExists(atPath: current.path))
        XCTAssertEqual(try Data(contentsOf: unrelated), payload)
        XCTAssertEqual(try Data(contentsOf: settings), payload)
        XCTAssertEqual(try Data(contentsOf: uuidFile), payload)
        XCTAssertTrue(fileManager.fileExists(atPath: unrelatedDirectory.path))
        XCTAssertEqual(try fileManager.attributesOfItem(atPath: link.path)[.type] as? FileAttributeType,
                       .typeSymbolicLink)
    }

    func testQueuedCompletionCannotCommitToRevokedGeneration() throws {
        let shelf = publication()
        try shelf.setOwner("Kids")
        let captured = try XCTUnwrap(shelf.directory)
        let coordinator = TopShelfWriteCoordinator()
        let oldWrite = coordinator.beginWrite()

        try shelf.setOwner("Main")
        let current = try XCTUnwrap(shelf.directory)
        var writes: [URL] = []
        let stale = shelf.withCurrentDirectory(captured) {
            coordinator.commitIfCurrent(oldWrite) { writes.append(captured) }
        }
        XCTAssertNil(stale)
        XCTAssertTrue(writes.isEmpty)

        let newWrite = coordinator.beginWrite()
        let accepted = shelf.withCurrentDirectory(current) {
            coordinator.commitIfCurrent(newWrite) { writes.append(current) }
        }
        XCTAssertEqual(accepted, true)
        XCTAssertEqual(writes, [current])

        try shelf.setOwner(nil)
        XCTAssertNil(shelf.withCurrentDirectory(current) { writes.append(current) })
        XCTAssertEqual(writes, [current])

        try shelf.setOwner("Kids")
        let reopened = try XCTUnwrap(shelf.directory(for: "Kids"))
        XCTAssertNotEqual(reopened, captured)
        XCTAssertNil(shelf.withCurrentDirectory(captured) { writes.append(captured) })
        XCTAssertEqual(writes, [current])
    }

    func testCleanupFailureLeavesNewOwnerCurrentAndRetriesWithoutRotating() throws {
        let refusingManager = RefusingFileManager()
        let shelf = publication(fileManager: refusingManager)
        try shelf.setOwner("Kids")
        let old = try XCTUnwrap(shelf.directory)
        refusingManager.refusedRemoval = old

        XCTAssertThrowsError(try shelf.setOwner("Main"))
        let current = try XCTUnwrap(shelf.directory(for: "Main"))
        XCTAssertNil(shelf.directory(for: "Kids"))
        XCTAssertTrue(fileManager.fileExists(atPath: old.path))
        let feed = current.appendingPathComponent("current.json")
        let payload = Data("current".utf8)
        try payload.write(to: feed)

        refusingManager.refusedRemoval = nil
        try shelf.setOwner("Main")
        XCTAssertFalse(fileManager.fileExists(atPath: old.path))
        XCTAssertEqual(shelf.directory, current)
        XCTAssertEqual(try Data(contentsOf: feed), payload)
    }

    func testMarkerRemovalFailureRevokesTheDirectoryAndReportsFailure() throws {
        let refusingManager = RefusingFileManager()
        let shelf = publication(fileManager: refusingManager)
        try shelf.setOwner("Kids")
        let old = try XCTUnwrap(shelf.directory)
        refusingManager.refusedRemoval = shelf.root.appendingPathComponent("ready.json")

        XCTAssertThrowsError(try shelf.setOwner(nil))
        XCTAssertNil(shelf.directory)
        XCTAssertFalse(fileManager.fileExists(atPath: old.path))

        refusingManager.refusedRemoval = nil
        try shelf.setOwner("Main")
        XCTAssertNotNil(shelf.directory(for: "Main"))
    }

    func testInventoryFailureReportsIncompleteCleanupAfterRevokingReadiness() throws {
        let refusingManager = RefusingFileManager()
        let shelf = publication(fileManager: refusingManager)
        try shelf.setOwner("Kids")
        let old = try XCTUnwrap(shelf.directory)
        refusingManager.refusedInventory = shelf.root

        XCTAssertThrowsError(try shelf.setOwner(nil))
        XCTAssertNil(shelf.directory)
        XCTAssertTrue(fileManager.fileExists(atPath: old.path))

        refusingManager.refusedInventory = nil
        try shelf.setOwner(nil)
        XCTAssertFalse(fileManager.fileExists(atPath: old.path))
    }

    private final class RefusingFileManager: FileManager, @unchecked Sendable {
        var refusedRemoval: URL?
        var refusedInventory: URL?

        override func removeItem(at url: URL) throws {
            if url.path == refusedRemoval?.path { throw CocoaError(.fileWriteNoPermission) }
            try super.removeItem(at: url)
        }

        override func contentsOfDirectory(
            at url: URL, includingPropertiesForKeys keys: [URLResourceKey]?,
            options mask: FileManager.DirectoryEnumerationOptions = []
        ) throws -> [URL] {
            if url.path == refusedInventory?.path { throw CocoaError(.fileReadNoPermission) }
            return try super.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: mask)
        }
    }
}
