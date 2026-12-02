import Combine
import XCTest
@testable import NuvioTV

private func eraseContinueWatchingTestSettingsSuite(_ profileID: String) {
    UserDefaults.standard.removePersistentDomain(forName: "nuvio.tv.profile.settings.\(profileID)")
}

private final class WatchedStoreReconciliationProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var storedReentryCompleted = true
    private var storedReconciliationSucceeded = false
    private var observerDeliveryStarted = false

    func recordReentryCompleted(_ completed: Bool) {
        lock.lock()
        storedReentryCompleted = storedReentryCompleted && completed
        lock.unlock()
    }

    func beginObserverDelivery() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !observerDeliveryStarted else { return false }
        observerDeliveryStarted = true
        return true
    }

    func recordReconciliationSucceeded(_ succeeded: Bool) {
        lock.lock()
        storedReconciliationSucceeded = succeeded
        lock.unlock()
    }

    var reentryCompleted: Bool {
        lock.lock()
        defer { lock.unlock() }
        return storedReentryCompleted
    }

    var reconciliationSucceeded: Bool {
        lock.lock()
        defer { lock.unlock() }
        return storedReconciliationSucceeded
    }
}

final class ContinueWatchingAndPlayerSyncTests: XCTestCase {
    private let dismissalTestProfileId = "continue-watching-sync-\(UUID().uuidString)"
    private var previousWatchedProfileId: String?
    private var previousWatchProgressProfileId: String?
    private var previousContinueWatchingProfileId: String?
    private var previousDismissalProfileId: String?
    private var previousSettingsProfileId: String?
    private var previousSettingsProfileIsPrimary = false

    override func setUp() {
        super.setUp()
        previousSettingsProfileId = ProfileSettings.activeProfileID
        previousSettingsProfileIsPrimary = ProfileSettings.isPrimaryProfileStore(ProfileSettings.current)
        previousWatchedProfileId = WatchedStore.activeProfileId
        previousWatchProgressProfileId = WatchProgressLedger.activeProfileId
        previousContinueWatchingProfileId = ContinueWatchingStore.activeProfileId
        previousDismissalProfileId = ContinueWatchingDismissStore.activeProfileId
        eraseContinueWatchingTestSettingsSuite(dismissalTestProfileId)
        ProfileSettings.setActiveProfile(dismissalTestProfileId, isPrimary: false)
        WatchedStore.setActiveProfile(dismissalTestProfileId)
        ContinueWatchingStore.setActiveProfile(dismissalTestProfileId)
        ContinueWatchingStore.eraseProfile(dismissalTestProfileId)
        WatchedStore.eraseProfile(dismissalTestProfileId)
    }

    override func tearDown() {
        ContinueWatchingStore.eraseProfile(dismissalTestProfileId)
        WatchedStore.eraseProfile(dismissalTestProfileId)
        WatchedStore.setActiveProfile(previousWatchedProfileId)
        ContinueWatchingStore.setActiveProfile(previousContinueWatchingProfileId)
        WatchProgressLedger.setActiveProfile(previousWatchProgressProfileId)
        ContinueWatchingDismissStore.setActiveProfile(previousDismissalProfileId)
        if let previousSettingsProfileId {
            ProfileSettings.setActiveProfile(previousSettingsProfileId, isPrimary: previousSettingsProfileIsPrimary)
        } else {
            ProfileSettings.clearActiveProfile()
        }
        eraseContinueWatchingTestSettingsSuite(dismissalTestProfileId)
        super.tearDown()
    }

    private func makeDismissalTestItem(contentId: String) -> ContinueWatchingItem {
        ContinueWatchingItem(
            meta: NuvioMeta(id: contentId, name: "Dismiss test", type: "series"),
            streamUrl: "",
            position: 100,
            duration: 1_800,
            lastWatchedAt: Date(timeIntervalSince1970: 1_700_000_000),
            season: 1,
            episode: 1
        )
    }

    private func makeEpisodeProgress(
        contentId: String,
        season: Int,
        episode: Int,
        position: Double,
        duration: Double = 1_000,
        lastWatchedAt: Date
    ) -> WatchProgressRecord {
        WatchProgressRecord(
            progressKey: WatchProgressLedger.progressKey(
                contentId: contentId,
                season: season,
                episode: episode
            ),
            contentId: contentId,
            contentType: "series",
            videoId: WatchProgressLedger.videoId(
                contentId: contentId,
                season: season,
                episode: episode
            ),
            season: season,
            episode: episode,
            position: position,
            duration: duration,
            lastWatchedAt: lastWatchedAt
        )
    }

    private func disableRemoteWatchedSyncForTest() -> () -> Void {
        let defaults = ProfileSettings.current
        let keys = [
            "nuvio.tv.trakt.auth.accessToken",
            "nuvio.tv.trakt.auth.refreshToken",
            SettingsKey.traktConnected,
            SettingsKey.traktWatchProgressSource
        ]
        let previousValues = keys.map { ($0, defaults.object(forKey: $0)) }
        defaults.removeObject(forKey: keys[0])
        defaults.removeObject(forKey: keys[1])
        defaults.removeObject(forKey: keys[2])
        defaults.set(TraktWatchProgressSource.nuvioSync.rawValue, forKey: keys[3])
        return {
            for (key, value) in previousValues {
                if let value {
                    defaults.set(value, forKey: key)
                } else {
                    defaults.removeObject(forKey: key)
                }
            }
        }
    }

    // MARK: - Continue Watching Sync Tests

    func testEraseAllProfilesRemovesResumeMarkersAndRestoresOtherStoredProfiles() {
        let defaults = UserDefaults.standard
        let relevantPrefixes = [
            "nuvio.tv.continueWatching.dismissedKeys",
            "nuvio.tv.continueWatching.pendingDismissedKeys",
            "nuvio.tv.continueWatching.resumedContentIDs"
        ]
        let previousValues = defaults.dictionaryRepresentation().filter { key, _ in
            relevantPrefixes.contains(where: key.hasPrefix)
        }
        defer {
            defaults.dictionaryRepresentation().keys
                .filter { key in relevantPrefixes.contains(where: key.hasPrefix) }
                .forEach { defaults.removeObject(forKey: $0) }
            previousValues.forEach { defaults.set($0.value, forKey: $0.key) }
        }

        let markerStorageKey = "nuvio.tv.continueWatching.resumedContentIDs.\(dismissalTestProfileId)"
        defaults.set(["tt-erase-all-marker"], forKey: markerStorageKey)
        ContinueWatchingDismissStore.eraseAllProfiles()

        XCTAssertNil(defaults.object(forKey: markerStorageKey))
    }

    func testClearRemovesEveryDismissalOfATitleAndKeepsOtherTitles() {
        ContinueWatchingDismissStore.dismiss(contentId: "tt-cleared")
        ContinueWatchingDismissStore.dismiss(contentId: "tt-kept")

        ContinueWatchingDismissStore.clear(contentId: "tt-cleared")

        XCTAssertEqual(ContinueWatchingDismissStore.keys(profileId: dismissalTestProfileId), ["tt-kept|-1|-1"])
    }

    func testClearWithoutMatchingLocalDismissalDoesNotPostChangedNotification() {
        ContinueWatchingDismissStore.dismiss(contentId: "tt-unrelated-dismissal")
        var notifications = 0
        let token = NotificationCenter.default.addObserver(
            forName: ContinueWatchingDismissStore.changedNotification,
            object: nil,
            queue: nil
        ) { _ in
            notifications += 1
        }
        defer { NotificationCenter.default.removeObserver(token) }

        // Repeating clear for an active playback title that has no local dismissal must not
        // spam ContinueWatchingDismissStore.changedNotification (which triggers settings sync pushes).
        ContinueWatchingDismissStore.clear(contentId: "tt-active-playback")
        XCTAssertEqual(notifications, 0)

        // Clearing a title that actually had a local dismissal still notifies immediately.
        ContinueWatchingDismissStore.clear(contentId: "tt-unrelated-dismissal")
        XCTAssertEqual(notifications, 1)
    }

    // MARK: - Player Settings Sync Tests

    // MARK: - MDBList Settings Sync Tests

    // MARK: - Theme / Focus Color Settings Sync Tests

    // MARK: - Settings Sync Flush Tests

    // MARK: - WatchedStore & Re-watch Tests

    func testWatchedSnapshotWatchedAtWithAliasing() {
        let watchedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let seriesMeta = NuvioMeta(
            id: "tt1234567",
            name: "Test Show",
            description: nil,
            posterUrl: nil,
            backgroundUrl: nil,
            logoUrl: nil,
            imdbId: "tt1234567",
            tmdbId: 100,
            type: "series",
            year: 2024,
            genres: nil,
            rating: nil,
            releaseInfo: nil,
            runtime: nil,
            cast: nil,
            director: nil,
            writer: nil,
            certification: nil,
            country: nil,
            released: nil,
            videos: []
        )
        let episodeItem = WatchedStoreItem(
            meta: seriesMeta,
            watchedAt: watchedDate,
            season: 1,
            episode: 1,
            sources: [TraktWatchProgressSource.nuvioSync.rawValue]
        )
        let movieMeta = NuvioMeta(
            id: "tt7654321",
            name: "Test Movie",
            description: nil,
            posterUrl: nil,
            backgroundUrl: nil,
            logoUrl: nil,
            imdbId: "tt7654321",
            tmdbId: 200,
            type: "movie",
            year: 2024,
            genres: nil,
            rating: nil,
            releaseInfo: nil,
            runtime: nil,
            cast: nil,
            director: nil,
            writer: nil,
            certification: nil,
            country: nil,
            released: nil,
            videos: []
        )
        let movieItem = WatchedStoreItem(
            meta: movieMeta,
            watchedAt: watchedDate,
            season: nil,
            episode: nil,
            sources: [TraktWatchProgressSource.nuvioSync.rawValue]
        )

        let snapshot = WatchedSnapshot(items: [episodeItem, movieItem], source: .nuvioSync)

        // Exact match
        XCTAssertEqual(snapshot.watchedAt(metaId: "tt1234567", season: 1, episode: 1), watchedDate)
        // Alias match with imdb prefix
        XCTAssertEqual(snapshot.watchedAt(metaId: "imdb:tt1234567", season: 1, episode: 1), watchedDate)
        // Different episode returns nil
        XCTAssertNil(snapshot.watchedAt(metaId: "tt1234567", season: 1, episode: 2))

        // Movie match
        XCTAssertEqual(snapshot.watchedAt(metaId: "tt7654321"), watchedDate)
        XCTAssertEqual(snapshot.watchedAt(metaId: "imdb:tt7654321"), watchedDate)
        XCTAssertNil(snapshot.watchedAt(metaId: "tt9999999"))
    }

    func testContinueWatchingCandidatesAllowsRewatchingAfterWatchedStoreMark() {
        let movieMeta = NuvioMeta(
            id: "tt8888888",
            name: "Rewatch Movie",
            description: nil,
            posterUrl: nil,
            backgroundUrl: nil,
            logoUrl: nil,
            imdbId: "tt8888888",
            tmdbId: 300,
            type: "movie",
            year: 2024,
            genres: nil,
            rating: nil,
            releaseInfo: nil,
            runtime: nil,
            cast: nil,
            director: nil,
            writer: nil,
            certification: nil,
            country: nil,
            released: nil,
            videos: []
        )

        let seriesMeta = NuvioMeta(
            id: "tt8888889",
            name: "Rewatch Series",
            description: nil,
            posterUrl: nil,
            backgroundUrl: nil,
            logoUrl: nil,
            imdbId: "tt8888889",
            tmdbId: 301,
            type: "series",
            year: 2024,
            genres: nil,
            rating: nil,
            releaseInfo: nil,
            runtime: nil,
            cast: nil,
            director: nil,
            writer: nil,
            certification: nil,
            country: nil,
            released: nil,
            videos: []
        )

        let movieKey = WatchProgressLedger.progressKey(contentId: movieMeta.id, season: nil, episode: nil)
        let episodeKey = WatchProgressLedger.progressKey(contentId: seriesMeta.id, season: 1, episode: 1)

        defer {
            _ = WatchProgressLedger.remove(keys: [movieKey, episodeKey])
            if WatchedStore.contains(meta: movieMeta) {
                _ = WatchedStore.toggle(meta: movieMeta)
            }
            if WatchedStore.containsEpisode(meta: seriesMeta, season: 1, episode: 1) {
                _ = WatchedStore.toggleEpisode(meta: seriesMeta, season: 1, episode: 1)
            }
        }

        // Mark both as watched now
        XCTAssertTrue(WatchedStore.markWatched(movieMeta))
        XCTAssertTrue(WatchedStore.markWatched(seriesMeta, season: 1, episode: 1))

        guard let movieWatchedAt = WatchedStore.watchedAt(meta: movieMeta),
              let episodeWatchedAt = WatchedStore.watchedAt(meta: seriesMeta, season: 1, episode: 1) else {
            XCTFail("Watched dates should be recorded")
            return
        }

        // 1. Progress recorded BEFORE the watched mark must NOT be offered as a candidate
        let oldMovieRecord = WatchProgressRecord(
            progressKey: movieKey,
            contentId: movieMeta.id,
            contentType: movieMeta.type,
            videoId: movieMeta.id,
            season: nil,
            episode: nil,
            position: 300,
            duration: 1000,
            lastWatchedAt: movieWatchedAt.addingTimeInterval(-60),
            isPendingPush: false
        )
        _ = WatchProgressLedger.upsert(oldMovieRecord)
        XCTAssertFalse(WatchProgressLedger.continueWatchingCandidates().contains { $0.contentId == movieMeta.id })

        let oldEpisodeRecord = WatchProgressRecord(
            progressKey: episodeKey,
            contentId: seriesMeta.id,
            contentType: seriesMeta.type,
            videoId: "\(seriesMeta.id):1:1",
            season: 1,
            episode: 1,
            position: 300,
            duration: 1000,
            lastWatchedAt: episodeWatchedAt.addingTimeInterval(-60),
            isPendingPush: false
        )
        _ = WatchProgressLedger.upsert(oldEpisodeRecord)
        XCTAssertFalse(WatchProgressLedger.continueWatchingCandidates().contains { $0.contentId == seriesMeta.id })

        // 2. Progress recorded AFTER the watched mark (re-watch) MUST be offered as a candidate
        let newMovieRecord = WatchProgressRecord(
            progressKey: movieKey,
            contentId: movieMeta.id,
            contentType: movieMeta.type,
            videoId: movieMeta.id,
            season: nil,
            episode: nil,
            position: 300,
            duration: 1000,
            lastWatchedAt: movieWatchedAt.addingTimeInterval(60),
            isPendingPush: false
        )
        _ = WatchProgressLedger.upsert(newMovieRecord)
        XCTAssertTrue(WatchProgressLedger.continueWatchingCandidates().contains { $0.contentId == movieMeta.id })

        let newEpisodeRecord = WatchProgressRecord(
            progressKey: episodeKey,
            contentId: seriesMeta.id,
            contentType: seriesMeta.type,
            videoId: "\(seriesMeta.id):1:1",
            season: 1,
            episode: 1,
            position: 300,
            duration: 1000,
            lastWatchedAt: episodeWatchedAt.addingTimeInterval(60),
            isPendingPush: false
        )
        _ = WatchProgressLedger.upsert(newEpisodeRecord)
        XCTAssertTrue(WatchProgressLedger.continueWatchingCandidates().contains { $0.contentId == seriesMeta.id })
    }

    func testContinueWatchingCandidatesDropOlderEpisodeAfterNewerCompletion() {
        let contentId = "tt-cw-completed-latest-\(UUID().uuidString)"
        let profileId = "cw-completed-latest-\(UUID().uuidString)"
        let previousProfileId = WatchProgressLedger.activeProfileId
        WatchProgressLedger.setActiveProfile(profileId)
        defer {
            WatchProgressLedger.eraseProfile(profileId)
            WatchProgressLedger.setActiveProfile(previousProfileId)
        }

        let now = Date()
        let olderPartial = makeEpisodeProgress(
            contentId: contentId,
            season: 1,
            episode: 8,
            position: 300,
            lastWatchedAt: now.addingTimeInterval(-120)
        )
        let latestCompleted = makeEpisodeProgress(
            contentId: contentId,
            season: 1,
            episode: 10,
            position: 950,
            lastWatchedAt: now.addingTimeInterval(-60)
        )
        _ = WatchProgressLedger.upsert(olderPartial)
        _ = WatchProgressLedger.upsert(latestCompleted)

        XCTAssertTrue(WatchProgressLedger.isComplete(latestCompleted))
        XCTAssertFalse(
            WatchProgressLedger.continueWatchingCandidates().contains { $0.contentId == contentId },
            "A completed later episode must prevent an older partial episode from resurfacing"
        )
    }

    func testContinueWatchingCandidatesKeepNewerEarlierEpisodeRewatch() {
        let contentId = "tt-cw-earlier-rewatch-\(UUID().uuidString)"
        let profileId = "cw-earlier-rewatch-\(UUID().uuidString)"
        let previousProfileId = WatchProgressLedger.activeProfileId
        WatchProgressLedger.setActiveProfile(profileId)
        defer {
            WatchProgressLedger.eraseProfile(profileId)
            WatchProgressLedger.setActiveProfile(previousProfileId)
        }

        let now = Date()
        let completedEpisode10 = makeEpisodeProgress(
            contentId: contentId,
            season: 1,
            episode: 10,
            position: 950,
            lastWatchedAt: now.addingTimeInterval(-120)
        )
        let rewatchedEpisode8 = makeEpisodeProgress(
            contentId: contentId,
            season: 1,
            episode: 8,
            position: 300,
            lastWatchedAt: now.addingTimeInterval(-30)
        )
        _ = WatchProgressLedger.upsert(completedEpisode10)
        _ = WatchProgressLedger.upsert(rewatchedEpisode8)

        let candidate = WatchProgressLedger.continueWatchingCandidates()
            .first { $0.contentId == contentId }
        XCTAssertEqual(candidate?.progressKey, rewatchedEpisode8.progressKey)
    }

    func testPlaybackCompletionCountsPersistDeduplicateAndSurviveManualAndRemoteMarks() {
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let profileId = "watch-counts-\(UUID().uuidString)"
        let previousWatchedProfileId = WatchedStore.activeProfileId
        let previousProgressProfileId = WatchProgressLedger.activeProfileId
        let previousContinueWatchingProfileId = ContinueWatchingStore.activeProfileId
        WatchedStore.eraseProfile(profileId)
        ContinueWatchingStore.setActiveProfile(profileId)
        WatchProgressLedger.setActiveProfile(profileId)
        WatchedStore.setActiveProfile(profileId)
        defer {
            WatchedStore.eraseProfile(profileId)
            ContinueWatchingStore.eraseProfile(profileId)
            WatchedStore.setActiveProfile(previousWatchedProfileId)
            WatchProgressLedger.setActiveProfile(previousProgressProfileId)
            ContinueWatchingStore.setActiveProfile(previousContinueWatchingProfileId)
            restoreRemoteSettings()
        }

        let meta = NuvioMeta(id: "tt-watch-count-\(UUID().uuidString)", name: "Counted movie", type: "movie")
        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(meta, completionID: "play-1"))
        XCTAssertEqual(WatchedStore.watchCount(meta: meta), 1)
        let afterFirst = WatchedStore.items().first { $0.meta.id == meta.id }

        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(meta, completionID: "play-1"))
        XCTAssertEqual(WatchedStore.watchCount(meta: meta), 1)
        XCTAssertEqual(
            WatchedStore.items().first { $0.meta.id == meta.id }?.watchedAt,
            afterFirst?.watchedAt,
            "A repeated completion id is a no-op"
        )

        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(meta, completionID: "play-2"))
        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(meta, completionID: "play-3"))
        XCTAssertEqual(WatchedStore.watchCount(meta: meta), 3)
        XCTAssertTrue(WatchedStore.markWatched(meta), "A manual mark should remain durable")
        XCTAssertEqual(WatchedStore.watchCount(meta: meta), 3, "Manual marking does not increment playback count")

        let source = TraktWatchProgressSource.nuvioSync.rawValue
        let stored = try! XCTUnwrap(WatchedStore.items().first { $0.meta.id == meta.id })
        XCTAssertEqual(stored.watchCountsBySource[source], 3)
        XCTAssertEqual(stored.lastCountedPlaybackIDsBySource[source], "play-3")

        WatchedStore.invalidateCache()
        XCTAssertEqual(WatchedStore.watchCount(meta: meta), 3, "The count survives decoding the persisted store")

        let countlessRemoteRefresh = WatchedStoreItem(
            meta: meta,
            watchedAt: Date().addingTimeInterval(30),
            sources: [source]
        )
        let syncStartedAt = Date().addingTimeInterval(60)
        XCTAssertTrue(WatchedStore.reconcileNuvioSnapshot(
            [countlessRemoteRefresh],
            syncStartedAt: syncStartedAt,
            profileId: profileId
        ))
        XCTAssertTrue(WatchedStore.reconcileNuvioSnapshot(
            [countlessRemoteRefresh],
            syncStartedAt: syncStartedAt,
            profileId: profileId
        ))
        XCTAssertEqual(WatchedStore.watchCount(meta: meta), 3, "Count-less remote refreshes do not reset or inflate local counts")
        XCTAssertEqual(
            WatchedStore.items().first { $0.meta.id == meta.id }?.lastCountedPlaybackIDsBySource[source],
            "play-3"
        )

        let seriesMeta = NuvioMeta(
            id: "tt-watch-count-episode-\(UUID().uuidString)",
            name: "Counted episode",
            type: "series"
        )
        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(
            seriesMeta,
            season: 1,
            episode: 1,
            completionID: "episode-play-1"
        ))
        XCTAssertEqual(WatchedStore.episodeWatchCount(meta: seriesMeta, season: 1, episode: 1), 1)
        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(
            seriesMeta,
            season: 1,
            episode: 1,
            completionID: "episode-play-2"
        ))
        XCTAssertEqual(WatchedStore.episodeWatchCount(meta: seriesMeta, season: 1, episode: 1), 2)
    }

    func testWatchedSourceRemovalDropsOnlyThatSourcesCountAndCompletionID() {
        let profileId = "watch-count-source-removal-\(UUID().uuidString)"
        defer { WatchedStore.eraseProfile(profileId) }

        let meta = NuvioMeta(id: "tt-source-count-\(UUID().uuidString)", name: "Shared movie", type: "movie")
        let now = Date()
        let localSource = TraktWatchProgressSource.nuvioSync.rawValue
        let remoteSource = TraktWatchProgressSource.trakt.rawValue
        let item = WatchedStoreItem(
            meta: meta,
            watchedAt: now,
            sources: [localSource, remoteSource],
            watchCountsBySource: [localSource: 3, remoteSource: 4],
            lastCountedPlaybackIDsBySource: [localSource: "local-play-3", remoteSource: "trakt-play-4"]
        )
        WatchedStore.replaceAll([item], profileId: profileId)

        XCTAssertTrue(WatchedStore.reconcileNuvioSnapshot(
            [],
            syncStartedAt: now.addingTimeInterval(30),
            profileId: profileId
        ))

        let remaining = try! XCTUnwrap(WatchedStore.items(profileId: profileId).first)
        XCTAssertEqual(remaining.sources, [remoteSource])
        XCTAssertEqual(remaining.watchCountsBySource, [remoteSource: 4])
        XCTAssertEqual(remaining.lastCountedPlaybackIDsBySource, [remoteSource: "trakt-play-4"])
        let snapshot = WatchedSnapshot(items: [remaining], source: .nuvioSync, additionalVisibleSources: [.trakt])
        XCTAssertEqual(snapshot.watchCount(meta: meta), 4, "Connected Trakt is the fallback after the local source is removed")
    }

    @MainActor
    func testWatchedCountOnlyChangePostsStoreNotification() async {
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let profileId = "watch-count-notification-\(UUID().uuidString)"
        let previousProfileId = WatchedStore.activeProfileId
        WatchedStore.eraseProfile(profileId)
        WatchedStore.setActiveProfile(profileId)
        defer {
            WatchedStore.eraseProfile(profileId)
            WatchedStore.setActiveProfile(previousProfileId)
            restoreRemoteSettings()
        }

        let meta = NuvioMeta(id: "tt-count-notification-\(UUID().uuidString)", name: "Notify count", type: "movie")
        let watchedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let source = TraktWatchProgressSource.nuvioSync.rawValue
        let initialWrite = expectation(description: "initial watched row is published")
        let changed = expectation(description: "count-only store change is published")
        let observer = NotificationCenter.default.addObserver(
            forName: WatchedStore.changedNotification,
            object: nil,
            queue: .main
        ) { _ in
            if WatchedStore.watchCount(meta: meta) == 1 {
                initialWrite.fulfill()
            } else if WatchedStore.watchCount(meta: meta) == 2 {
                changed.fulfill()
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        WatchedStore.replaceAll([
            WatchedStoreItem(
                meta: meta,
                watchedAt: watchedAt,
                sources: [source],
                watchCountsBySource: [source: 1]
            )
        ])
        await fulfillment(of: [initialWrite], timeout: 1.0)

        WatchedStore.replaceAll([
            WatchedStoreItem(
                meta: meta,
                watchedAt: watchedAt,
                sources: [source],
                watchCountsBySource: [source: 2]
            )
        ])
        await fulfillment(of: [changed], timeout: 1.0)
        XCTAssertEqual(WatchedStore.watchCount(meta: meta), 2)
    }

    func testWatchedCountSnapshotUsesProviderAttributionAndLegacyDefault() {
        let movie = NuvioMeta(id: "tt-count-movie", name: "Count Movie", type: "movie")
        let fallbackMovie = NuvioMeta(id: "tt-count-trakt-only", name: "Trakt Only", type: "movie")
        let legacyMovie = NuvioMeta(id: "tt-count-legacy", name: "Legacy", type: "movie")
        let series = NuvioMeta(id: "tt-count-series", name: "Count Series", type: "series", year: 2024)
        let watchedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let nuvio = TraktWatchProgressSource.nuvioSync.rawValue
        let trakt = TraktWatchProgressSource.trakt.rawValue

        let rawCatalogMovie = NuvioMeta(id: "addon:raw-count-movie", name: "Resolved Count Movie", type: "movie")
        let resolvedCatalogMovie = NuvioMeta(id: "tt-resolved-count-movie", name: "Resolved Count Movie", type: "movie")
        let snapshot = WatchedSnapshot(
            items: [
                WatchedStoreItem(
                    meta: movie,
                    watchedAt: watchedAt,
                    sources: [nuvio],
                    watchCountsBySource: [nuvio: 2]
                ),
                WatchedStoreItem(
                    meta: movie,
                    watchedAt: watchedAt,
                    sources: [trakt],
                    watchCountsBySource: [trakt: 4]
                ),
                WatchedStoreItem(
                    meta: fallbackMovie,
                    watchedAt: watchedAt,
                    sources: [trakt],
                    watchCountsBySource: [trakt: 5]
                ),
                WatchedStoreItem(meta: legacyMovie, watchedAt: watchedAt, sources: [nuvio]),
                WatchedStoreItem(
                    meta: series,
                    watchedAt: watchedAt,
                    season: 1,
                    episode: 1,
                    sources: [nuvio],
                    watchCountsBySource: [nuvio: 3]
                ),
                WatchedStoreItem(
                    meta: series,
                    watchedAt: watchedAt,
                    season: 1,
                    episode: 1,
                    sources: [trakt],
                    watchCountsBySource: [trakt: 4]
                ),
                WatchedStoreItem(
                    meta: series,
                    watchedAt: watchedAt,
                    season: 1,
                    episode: 2,
                    sources: [trakt],
                    watchCountsBySource: [trakt: 5]
                ),
                WatchedStoreItem(
                    meta: resolvedCatalogMovie,
                    watchedAt: watchedAt,
                    sources: [nuvio],
                    watchCountsBySource: [nuvio: 2]
                ),
                WatchedStoreItem(
                    meta: rawCatalogMovie,
                    watchedAt: watchedAt,
                    sources: [trakt],
                    watchCountsBySource: [trakt: 5]
                )
            ],
            source: .nuvioSync,
            additionalVisibleSources: [.trakt]
        )

        XCTAssertEqual(snapshot.watchCount(meta: movie), 2, "The selected provider's count takes precedence over Trakt")
        XCTAssertEqual(snapshot.watchCount(meta: fallbackMovie), 5, "Connected Trakt supplies a missing selected-provider count")
        XCTAssertEqual(snapshot.watchCount(meta: legacyMovie), 1, "A legacy watched mark means one play")
        XCTAssertEqual(snapshot.episodeWatchCount(meta: series, season: 1, episode: 1), 3)
        XCTAssertEqual(snapshot.episodeWatchCount(meta: series, season: 1, episode: 2), 5)
        XCTAssertEqual(snapshot.watchCount(meta: rawCatalogMovie), 5)
        XCTAssertEqual(
            snapshot.watchCount(meta: rawCatalogMovie, additionalMeta: resolvedCatalogMovie),
            2,
            "Combining raw and resolved identities lets the active provider take precedence"
        )
    }

    func testCatalogWatchCountUsesHighestCompleteAiredRegularSeason() {
        let storedSeries = NuvioMeta(id: "tt-counted-series", name: "Counted Show", type: "series", year: 2024)
        let localCatalogSeries = NuvioMeta(
            id: "addon:counted-show",
            name: "Counted Show",
            type: "series",
            year: 2024,
            videos: [
                NuvioVideo(id: "s1e1", title: "S1E1", season: 1, episode: 1, released: "2000-01-01"),
                NuvioVideo(id: "s1e2", title: "S1E2", season: 1, episode: 2, released: "2000-01-01"),
                NuvioVideo(id: "s2e1", title: "S2E1", season: 2, episode: 1, released: "2000-01-01"),
                NuvioVideo(id: "s2e2", title: "S2E2", season: 2, episode: 2, released: "2000-01-01"),
                NuvioVideo(id: "s3e1", title: "S3E1", season: 3, episode: 1, released: "2000-01-01"),
                NuvioVideo(id: "s3e2", title: "S3E2", season: 3, episode: 2, released: "2000-01-01"),
                NuvioVideo(id: "s4e1", title: "S4E1", season: 4, episode: 1, released: "2999-01-01"),
                NuvioVideo(id: "special", title: "Special", season: 0, episode: 1, released: "2000-01-01")
            ]
        )
        let wrongYearSeries = NuvioMeta(
            id: "addon:counted-show-2025",
            name: "Counted Show",
            type: "series",
            year: 2025,
            videos: localCatalogSeries.videos
        )
        let source = TraktWatchProgressSource.nuvioSync.rawValue
        let watchedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let items = [
            WatchedStoreItem(meta: storedSeries, watchedAt: watchedAt, season: 1, episode: 1, sources: [source], watchCountsBySource: [source: 4]),
            WatchedStoreItem(meta: storedSeries, watchedAt: watchedAt, season: 1, episode: 2, sources: [source], watchCountsBySource: [source: 3]),
            WatchedStoreItem(meta: storedSeries, watchedAt: watchedAt, season: 2, episode: 1, sources: [source], watchCountsBySource: [source: 2]),
            WatchedStoreItem(meta: storedSeries, watchedAt: watchedAt, season: 2, episode: 2, sources: [source], watchCountsBySource: [source: 2]),
            WatchedStoreItem(meta: storedSeries, watchedAt: watchedAt, season: 3, episode: 1, sources: [source], watchCountsBySource: [source: 6]),
            WatchedStoreItem(meta: storedSeries, watchedAt: watchedAt, season: 4, episode: 1, sources: [source], watchCountsBySource: [source: 9]),
            WatchedStoreItem(meta: storedSeries, watchedAt: watchedAt, season: 0, episode: 1, sources: [source], watchCountsBySource: [source: 9])
        ]
        let snapshot = WatchedSnapshot(items: items, source: .nuvioSync)

        XCTAssertEqual(snapshot.catalogEpisodeWatchCounts(meta: localCatalogSeries)["1:1"], 4)
        XCTAssertEqual(snapshot.catalogEpisodeWatchCounts(meta: localCatalogSeries)["1:2"], 3)
        XCTAssertEqual(snapshot.catalogWatchCount(meta: localCatalogSeries), 3)
        XCTAssertEqual(snapshot.catalogEpisodeWatchCounts(meta: wrongYearSeries), [:])
        XCTAssertEqual(snapshot.catalogWatchCount(meta: wrongYearSeries), 0)

        let markedSeries = NuvioMeta(id: "tt-count-whole-title", name: "Marked", type: "series", year: 2024)
        let titleMarkerSnapshot = WatchedSnapshot(
            items: [WatchedStoreItem(meta: markedSeries, watchedAt: watchedAt, sources: [source])],
            source: .nuvioSync
        )
        XCTAssertEqual(titleMarkerSnapshot.catalogWatchCount(meta: markedSeries), 1)
    }

    func testWatchedStoreItemLegacyDecodeAndCounterRoundTrip() throws {
        let meta = NuvioMeta(id: "tt-count-codable", name: "Count Codable", type: "movie")
        let decoder = JSONDecoder()
        let watchedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let legacyItem = WatchedStoreItem(
            meta: meta,
            watchedAt: watchedAt,
            sources: [TraktWatchProgressSource.nuvioSync.rawValue]
        )
        var legacyPayload = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(legacyItem)) as? [String: Any]
        )
        legacyPayload.removeValue(forKey: "watchCountsBySource")
        legacyPayload.removeValue(forKey: "lastCountedPlaybackIDsBySource")
        legacyPayload.removeValue(forKey: "pendingPlaybackCompletions")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyPayload)
        let decodedLegacy = try decoder.decode(WatchedStoreItem.self, from: legacyData)
        XCTAssertEqual(decodedLegacy.watchCountsBySource, [:])
        XCTAssertEqual(decodedLegacy.lastCountedPlaybackIDsBySource, [:])
        XCTAssertEqual(decodedLegacy.pendingPlaybackCompletions, [])

        let countedItem = WatchedStoreItem(
            meta: meta,
            watchedAt: watchedAt,
            sources: [TraktWatchProgressSource.nuvioSync.rawValue],
            watchCountsBySource: [TraktWatchProgressSource.nuvioSync.rawValue: 3],
            lastCountedPlaybackIDsBySource: [TraktWatchProgressSource.nuvioSync.rawValue: "play-3"]
        )
        let roundTripped = try decoder.decode(WatchedStoreItem.self, from: JSONEncoder().encode(countedItem))
        XCTAssertEqual(roundTripped.watchCountsBySource, countedItem.watchCountsBySource)
        XCTAssertEqual(roundTripped.lastCountedPlaybackIDsBySource, countedItem.lastCountedPlaybackIDsBySource)

        let legacyMutation = WatchedStore.PendingTraktMutation(
            id: "legacy-reset",
            meta: meta,
            season: nil,
            episode: nil,
            isWatched: false,
            changedAt: watchedAt
        )
        var legacyMutationPayload = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(legacyMutation)) as? [String: Any]
        )
        legacyMutationPayload.removeValue(forKey: "provider")
        legacyMutationPayload.removeValue(forKey: "accountID")
        legacyMutationPayload.removeValue(forKey: "requiresExactAcknowledgment")
        let decodedMutation = try decoder.decode(
            WatchedStore.PendingProviderMutation.self,
            from: JSONSerialization.data(withJSONObject: legacyMutationPayload)
        )
        XCTAssertEqual(decodedMutation.provider, TraktWatchProgressSource.trakt.rawValue)
        XCTAssertFalse(decodedMutation.requiresExactAcknowledgment)
    }

    func testPlaybackCompletionOutboxPersistsRepeatedEventsByProviderAndProfile() throws {
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let profileId = "completion-outbox-\(UUID().uuidString)"
        let otherProfileId = "completion-outbox-other-\(UUID().uuidString)"
        let previousProfileId = WatchedStore.activeProfileId
        WatchedStore.eraseProfile(profileId)
        WatchedStore.eraseProfile(otherProfileId)
        WatchedStore.setActiveProfile(profileId)
        defer {
            WatchedStore.eraseProfile(profileId)
            WatchedStore.eraseProfile(otherProfileId)
            WatchedStore.setActiveProfile(previousProfileId)
            restoreRemoteSettings()
        }

        let meta = NuvioMeta(
            id: "tt-outbox-\(UUID().uuidString)",
            name: "Outbox movie",
            description: "Catalog copy",
            posterUrl: "https://example.invalid/poster.jpg",
            imdbId: "tt1234567",
            tmdbId: 123,
            type: "movie",
            year: 2024
        )
        let accounts = [
            TraktWatchProgressSource.wetrakr.rawValue: "we-account-a",
            TraktWatchProgressSource.trakt.rawValue: "trakt-account-a"
        ]
        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(
            meta,
            completionID: "completion-1",
            source: .wetrakr,
            completionAccounts: accounts
        ))
        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(
            meta,
            completionID: "completion-2",
            source: .wetrakr,
            completionAccounts: accounts
        ))

        let wetrakrEvents = WatchedStore.pendingPlaybackCompletions(provider: .wetrakr, profileId: profileId)
        let traktEvents = WatchedStore.pendingPlaybackCompletions(provider: .trakt, profileId: profileId)
        XCTAssertEqual(wetrakrEvents.map(\.completionID), ["completion-1", "completion-2"])
        XCTAssertEqual(traktEvents.map(\.completionID), ["completion-1", "completion-2"])
        XCTAssertEqual(wetrakrEvents.map(\.accountID), ["we-account-a", "we-account-a"])
        XCTAssertEqual(traktEvents.map(\.accountID), ["trakt-account-a", "trakt-account-a"])
        XCTAssertEqual(wetrakrEvents[0].meta.name, meta.name)
        XCTAssertEqual(wetrakrEvents[0].meta.year, meta.year)
        XCTAssertNil(wetrakrEvents[0].meta.description)
        XCTAssertNil(wetrakrEvents[0].meta.posterUrl)
        XCTAssertEqual(WatchedStore.pendingPlaybackCompletions(provider: .trakt, profileId: otherProfileId), [])

        WatchedStore.markWatched(meta)
        WatchedStore.invalidateCache()
        XCTAssertEqual(WatchedStore.pendingPlaybackCompletions(provider: .wetrakr, profileId: profileId), wetrakrEvents)

        XCTAssertFalse(WatchedStore.acknowledgePlaybackCompletion(
            completionID: "completion-1",
            provider: .wetrakr,
            accountID: "different-account",
            profileId: profileId
        ))
        XCTAssertEqual(WatchedStore.pendingPlaybackCompletions(provider: .wetrakr, profileId: profileId), wetrakrEvents)
        XCTAssertTrue(WatchedStore.acknowledgePlaybackCompletion(
            completionID: "completion-1",
            provider: .wetrakr,
            accountID: "we-account-a",
            profileId: profileId
        ))
        XCTAssertEqual(
            WatchedStore.pendingPlaybackCompletions(provider: .wetrakr, profileId: profileId).map(\.completionID),
            ["completion-2"]
        )
        XCTAssertEqual(WatchedStore.pendingPlaybackCompletions(provider: .trakt, profileId: profileId), traktEvents)
        XCTAssertTrue(WatchedStore.acknowledgePlaybackCompletion(
            completionID: "completion-1",
            provider: .trakt,
            accountID: "trakt-account-a",
            profileId: profileId
        ))
        XCTAssertEqual(
            WatchedStore.pendingPlaybackCompletions(provider: .trakt, profileId: profileId).map(\.completionID),
            ["completion-2"]
        )
    }

    func testPlaybackCompletionOutboxFailureDoesNotConsumeIDOrDuplicateQueuedEvents() {
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let profileId = "completion-outbox-failure-\(UUID().uuidString)"
        let previousProfileId = WatchedStore.activeProfileId
        WatchedStore.eraseProfile(profileId)
        WatchedStore.setActiveProfile(profileId)
        defer {
            WatchedStore.failNextPersistenceForTesting = false
            WatchedStore.eraseProfile(profileId)
            WatchedStore.setActiveProfile(previousProfileId)
            restoreRemoteSettings()
        }

        let meta = NuvioMeta(id: "tt-outbox-failure-\(UUID().uuidString)", name: "Atomic event", type: "movie")
        let accounts = [TraktWatchProgressSource.trakt.rawValue: "trakt-account"]
        WatchedStore.failNextPersistenceForTesting = true
        XCTAssertFalse(WatchedStore.recordPlaybackCompletion(
            meta,
            completionID: "retry-me",
            source: .trakt,
            completionAccounts: accounts
        ))
        XCTAssertEqual(WatchedStore.items(profileId: profileId), [])
        XCTAssertEqual(WatchedStore.pendingPlaybackCompletions(provider: .trakt, profileId: profileId), [])

        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(
            meta,
            completionID: "retry-me",
            source: .trakt,
            completionAccounts: accounts
        ))
        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(
            meta,
            completionID: "retry-me",
            source: .trakt,
            completionAccounts: accounts
        ))
        XCTAssertEqual(WatchedStore.items(profileId: profileId).first?.watchCountsBySource[TraktWatchProgressSource.trakt.rawValue], 1)
        XCTAssertEqual(WatchedStore.pendingPlaybackCompletions(provider: .trakt, profileId: profileId).map(\.completionID), ["retry-me"])
    }

    func testUnwatchWithUnknownAccountPreservesUnboundAndOtherProviderOutboxAndQueuesReset() {
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let defaults = ProfileSettings.current
        let sourceKey = SettingsKey.traktWatchProgressSource
        let previousSourceValue = defaults.object(forKey: sourceKey)
        let profileId = "completion-outbox-unwatch-\(UUID().uuidString)"
        let previousProfileId = WatchedStore.activeProfileId
        WatchedStore.eraseProfile(profileId)
        WatchedStore.setActiveProfile(profileId)
        defaults.set(TraktWatchProgressSource.wetrakr.rawValue, forKey: sourceKey)
        defer {
            WatchedStore.eraseProfile(profileId)
            WatchedStore.setActiveProfile(previousProfileId)
            if let previousSourceValue {
                defaults.set(previousSourceValue, forKey: sourceKey)
            } else {
                defaults.removeObject(forKey: sourceKey)
            }
            restoreRemoteSettings()
        }

        let meta = NuvioMeta(id: "tt-outbox-unwatch-\(UUID().uuidString)", name: "Unwatch episode", type: "series")
        let targetAccounts = [
            TraktWatchProgressSource.wetrakr.rawValue: "we-account",
            TraktWatchProgressSource.trakt.rawValue: "old-trakt-account"
        ]
        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(
            meta,
            season: 1,
            episode: 2,
            completionID: "old-play",
            source: .wetrakr,
            completionAccounts: targetAccounts
        ))
        XCTAssertTrue(WatchedStore.removeEpisode(meta: meta, season: 1, episode: 2))
        XCTAssertEqual(
            WatchedStore.pendingPlaybackCompletions(provider: .wetrakr, profileId: profileId).map(\.completionID),
            ["old-play"],
            "A reset with no verified account must leave the account-bound completion untouched"
        )
        XCTAssertEqual(
            WatchedStore.pendingPlaybackCompletions(provider: .trakt, profileId: profileId).map(\.completionID),
            ["old-play"],
            "An unwatch without a connected Trakt mirror preserves its unrelated queued event"
        )
        XCTAssertTrue(WatchedStore.items(profileId: profileId).first?.sources.isEmpty == true)
        XCTAssertFalse(WatchedStore.visibleItems().contains { $0.meta.id == meta.id })
        let pendingReset = try! XCTUnwrap(WatchedStore.pendingProviderMutations(provider: .wetrakr, profileId: profileId).first)
        XCTAssertFalse(pendingReset.isWatched)
        XCTAssertNil(pendingReset.accountID, "The isolated profile has no verified WeTrakr account binding")

        XCTAssertTrue(WatchedStore.recordPlaybackCompletion(
            meta,
            season: 1,
            episode: 2,
            completionID: "fresh-play",
            source: .wetrakr,
            completionAccounts: [TraktWatchProgressSource.wetrakr.rawValue: ""]
        ))
        XCTAssertEqual(WatchedStore.pendingProviderMutations(provider: .wetrakr, profileId: profileId).map(\.isWatched), [false])
        let freshEvents = WatchedStore.pendingPlaybackCompletions(provider: .wetrakr, profileId: profileId)
        XCTAssertEqual(freshEvents.map(\.completionID), ["old-play", "fresh-play"])
        XCTAssertLessThanOrEqual(pendingReset.changedAt, try! XCTUnwrap(freshEvents.last).watchedAt)
        XCTAssertEqual(WatchedStore.items(profileId: profileId).first?.watchCountsBySource[TraktWatchProgressSource.wetrakr.rawValue], 1)
        XCTAssertTrue(WatchedStore.visibleItems().contains { $0.meta.id == meta.id })
    }

    func testUnwatchFilteringMatchesProviderAndCapturedAccount() {
        let meta = NuvioMeta(id: "tt-outbox-account-filter-\(UUID().uuidString)", name: "Account filter", type: "series")
        let timestamp = Date()
        let oldAccountEvent = WatchedPlaybackCompletionUpload(
            completionID: "account-a-play",
            provider: .wetrakr,
            accountID: "account-a",
            meta: meta,
            season: 1,
            episode: 1,
            watchedAt: timestamp
        )
        let resetAccountEvent = WatchedPlaybackCompletionUpload(
            completionID: "account-b-play",
            provider: .wetrakr,
            accountID: "account-b",
            meta: meta,
            season: 1,
            episode: 1,
            watchedAt: timestamp.addingTimeInterval(1)
        )
        let otherProviderEvent = WatchedPlaybackCompletionUpload(
            completionID: "trakt-play",
            provider: .trakt,
            accountID: "trakt-account",
            meta: meta,
            season: 1,
            episode: 1,
            watchedAt: timestamp.addingTimeInterval(2)
        )
        let item = WatchedStoreItem(
            meta: meta,
            watchedAt: timestamp.addingTimeInterval(2),
            season: 1,
            episode: 1,
            sources: [TraktWatchProgressSource.wetrakr.rawValue],
            watchCountsBySource: [TraktWatchProgressSource.wetrakr.rawValue: 2],
            pendingPlaybackCompletions: [oldAccountEvent, resetAccountEvent, otherProviderEvent]
        )

        let rows = WatchedStore.removingWatchedRows(
            [item],
            resetBindings: [
                WatchedStore.PlaybackProviderAccountBinding(
                    provider: TraktWatchProgressSource.wetrakr.rawValue,
                    accountID: "account-b"
                )
            ],
            matching: { _ in true }
        )
        let retained = try! XCTUnwrap(rows.first)
        XCTAssertTrue(retained.sources.isEmpty)
        XCTAssertEqual(retained.watchCountsBySource, [:])
        XCTAssertEqual(retained.pendingPlaybackCompletions, [oldAccountEvent, otherProviderEvent])
        XCTAssertFalse(retained.isVisible(under: .wetrakr))
    }

    func testWatchedReconciliationPreservesQueuedEventsAndProviderMutations() {
        let previousSettingsProfileId = ProfileSettings.activeProfileID
        let previousSettingsProfileIsPrimary = ProfileSettings.isPrimaryProfileStore(ProfileSettings.current)
        let previousWatchedProfileId = WatchedStore.activeProfileId
        let profileId = "completion-outbox-reconcile-\(UUID().uuidString)"
        eraseContinueWatchingTestSettingsSuite(profileId)
        ProfileSettings.setActiveProfile(profileId, isPrimary: false)
        let defaults = ProfileSettings.current
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let keys = [
            "nuvio.tv.trakt.auth.accessToken",
            "nuvio.tv.trakt.auth.refreshToken",
            "nuvio.tv.trakt.auth.userSlug",
            "nuvio.tv.trakt.auth.credentialClientID",
            SettingsKey.traktConnected,
            SettingsKey.traktWatchProgressSource
        ]
        WatchedStore.eraseProfile(profileId)
        WatchedStore.setActiveProfile(profileId)
        defaults.set("test-access", forKey: keys[0])
        defaults.set("test-refresh", forKey: keys[1])
        defaults.set("test-account", forKey: keys[2])
        defaults.set("test-trakt-client", forKey: SettingsKey.traktClientID)
        defaults.set("test-trakt-client", forKey: keys[3])
        defaults.set(true, forKey: keys[4])
        defaults.set(TraktWatchProgressSource.nuvioSync.rawValue, forKey: keys[5])
        XCTAssertTrue(ProfileSettings.isActiveStore(defaults))
        XCTAssertTrue(TraktAuthStore.isAuthenticated(in: defaults))
        XCTAssertEqual(
            TraktHistoryService.completionAccountID(in: defaults, profileId: profileId),
            "test-account"
        )
        defer {
            restoreRemoteSettings()
            WatchedStore.eraseProfile(profileId)
            WatchedStore.setActiveProfile(previousWatchedProfileId)
            if let previousSettingsProfileId {
                ProfileSettings.setActiveProfile(previousSettingsProfileId, isPrimary: previousSettingsProfileIsPrimary)
            } else {
                ProfileSettings.clearActiveProfile()
            }
            eraseContinueWatchingTestSettingsSuite(profileId)
        }

        let meta = NuvioMeta(id: "tt-outbox-reconcile-\(UUID().uuidString)", name: "Reconciled", type: "movie")
        XCTAssertTrue(WatchedStore.markWatched(meta))
        defaults.set(TraktWatchProgressSource.wetrakr.rawValue, forKey: keys[5])
        XCTAssertTrue(WatchedStore.markWatched(meta))
        XCTAssertFalse(WatchedStore.pendingProviderMutations(provider: .trakt, profileId: profileId).isEmpty)
        XCTAssertFalse(WatchedStore.pendingProviderMutations(provider: .wetrakr, profileId: profileId).isEmpty)

        let remote = WatchedStoreItem(meta: meta, watchedAt: Date().addingTimeInterval(1), sources: [TraktWatchProgressSource.trakt.rawValue])
        XCTAssertTrue(WatchedStore.reconcileTraktSnapshot([remote], syncStartedAt: Date().addingTimeInterval(2)))
        XCTAssertFalse(WatchedStore.pendingProviderMutations(provider: .trakt, profileId: profileId).isEmpty)
        XCTAssertFalse(WatchedStore.pendingProviderMutations(provider: .wetrakr, profileId: profileId).isEmpty)

        let eventMeta = NuvioMeta(id: "tt-nuvio-absence-\(UUID().uuidString)", name: "Offline event", type: "movie")
        let event = WatchedPlaybackCompletionUpload(
            completionID: "offline-event",
            provider: .trakt,
            accountID: "captured-trakt",
            meta: eventMeta,
            season: nil,
            episode: nil,
            watchedAt: Date()
        )
        let eventItem = WatchedStoreItem(
            meta: eventMeta,
            watchedAt: event.watchedAt,
            sources: [TraktWatchProgressSource.nuvioSync.rawValue],
            watchCountsBySource: [TraktWatchProgressSource.nuvioSync.rawValue: 2],
            pendingPlaybackCompletions: [event]
        )
        WatchedStore.replaceAll([eventItem], profileId: profileId)
        let countlessRemote = WatchedStoreItem(
            meta: eventMeta,
            watchedAt: event.watchedAt.addingTimeInterval(1),
            sources: [TraktWatchProgressSource.trakt.rawValue]
        )
        XCTAssertTrue(WatchedStore.mergeRemote([countlessRemote], profileId: profileId))
        XCTAssertTrue(WatchedStore.reconcileNuvioSnapshot([], syncStartedAt: Date().addingTimeInterval(1), profileId: profileId))
        let retained = try! XCTUnwrap(WatchedStore.items(profileId: profileId).first { $0.meta.id == eventMeta.id })
        XCTAssertEqual(retained.pendingPlaybackCompletions, [event])
        XCTAssertEqual(retained.watchCountsBySource[TraktWatchProgressSource.nuvioSync.rawValue], 2)
    }

    func testTraktAndWeTrakrSnapshotsReplaceOnlyTheirOwnAuthoritativeCounts() {
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let profileId = "authoritative-watch-counts-\(UUID().uuidString)"
        let previousProfileId = WatchedStore.activeProfileId
        WatchedStore.eraseProfile(profileId)
        WatchedStore.setActiveProfile(profileId)
        defer {
            WatchedStore.eraseProfile(profileId)
            WatchedStore.setActiveProfile(previousProfileId)
            restoreRemoteSettings()
        }

        let now = Date()
        let traktMeta = NuvioMeta(id: "tt-authoritative-trakt-\(UUID().uuidString)", name: "Trakt count", type: "movie")
        let localTrakt = WatchedStoreItem(
            meta: traktMeta,
            watchedAt: now.addingTimeInterval(-120),
            sources: [TraktWatchProgressSource.trakt.rawValue, TraktWatchProgressSource.nuvioSync.rawValue],
            watchCountsBySource: [
                TraktWatchProgressSource.trakt.rawValue: 5,
                TraktWatchProgressSource.nuvioSync.rawValue: 2
            ]
        )
        WatchedStore.replaceAll([localTrakt])
        let traktSnapshot = WatchedStoreItem(
            meta: traktMeta,
            watchedAt: now.addingTimeInterval(-60),
            sources: [TraktWatchProgressSource.trakt.rawValue],
            watchCountsBySource: [TraktWatchProgressSource.trakt.rawValue: 2]
        )
        XCTAssertTrue(WatchedStore.reconcileTraktSnapshot(
            [traktSnapshot],
            syncStartedAt: now,
            currentAccountID: "trakt-account"
        ))
        var storedTrakt = try! XCTUnwrap(WatchedStore.items().first { $0.meta.id == traktMeta.id })
        XCTAssertEqual(storedTrakt.watchCountsBySource[TraktWatchProgressSource.trakt.rawValue], 2)
        XCTAssertEqual(storedTrakt.watchCountsBySource[TraktWatchProgressSource.nuvioSync.rawValue], 2)

        let traktDeduplicatedSnapshot = WatchedStoreItem(
            meta: traktMeta,
            watchedAt: now.addingTimeInterval(1),
            sources: [TraktWatchProgressSource.trakt.rawValue],
            watchCountsBySource: [TraktWatchProgressSource.trakt.rawValue: 1]
        )
        XCTAssertTrue(WatchedStore.reconcileTraktSnapshot(
            [traktDeduplicatedSnapshot],
            syncStartedAt: now.addingTimeInterval(2),
            currentAccountID: "trakt-account"
        ))
        storedTrakt = try! XCTUnwrap(WatchedStore.items().first { $0.meta.id == traktMeta.id })
        XCTAssertEqual(storedTrakt.watchCountsBySource[TraktWatchProgressSource.trakt.rawValue], 1)

        let weMeta = NuvioMeta(id: "tt-authoritative-we-\(UUID().uuidString)", name: "We count", type: "movie")
        WatchedStore.replaceAll([
            storedTrakt,
            WatchedStoreItem(
                meta: weMeta,
                watchedAt: now.addingTimeInterval(-120),
                sources: [TraktWatchProgressSource.wetrakr.rawValue, TraktWatchProgressSource.trakt.rawValue],
                watchCountsBySource: [
                    TraktWatchProgressSource.wetrakr.rawValue: 4,
                    TraktWatchProgressSource.trakt.rawValue: 3
                ]
            )
        ])
        let weSnapshot = WatchedStoreItem(
            meta: weMeta,
            watchedAt: now.addingTimeInterval(-60),
            sources: [TraktWatchProgressSource.wetrakr.rawValue],
            watchCountsBySource: [TraktWatchProgressSource.wetrakr.rawValue: 1]
        )
        XCTAssertTrue(WatchedStore.reconcileWeTrakrSnapshot(
            [weSnapshot],
            previousRemoteItems: [],
            syncStartedAt: now,
            currentAccountID: "we-account"
        ))
        let storedWe = try! XCTUnwrap(WatchedStore.items().first { $0.meta.id == weMeta.id })
        XCTAssertEqual(storedWe.watchCountsBySource[TraktWatchProgressSource.wetrakr.rawValue], 1)
        XCTAssertEqual(storedWe.watchCountsBySource[TraktWatchProgressSource.trakt.rawValue], 3)

        let newerLocal = WatchedStoreItem(
            meta: weMeta,
            watchedAt: now.addingTimeInterval(60),
            sources: [TraktWatchProgressSource.wetrakr.rawValue],
            watchCountsBySource: [TraktWatchProgressSource.wetrakr.rawValue: 6]
        )
        WatchedStore.replaceAll([storedTrakt, newerLocal])
        XCTAssertTrue(WatchedStore.reconcileWeTrakrSnapshot(
            [weSnapshot],
            previousRemoteItems: [],
            syncStartedAt: now,
            currentAccountID: "we-account"
        ))
        XCTAssertEqual(
            WatchedStore.items().first { $0.meta.id == weMeta.id }?.watchCountsBySource[TraktWatchProgressSource.wetrakr.rawValue],
            6,
            "A local count written after the pull began wins over the older provider snapshot"
        )
    }

    func testCurrentAccountAbsenceRemovesItsBadgeButKeepsOlderAccountEventsHidden() {
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let profileId = "account-scoped-absence-\(UUID().uuidString)"
        let previousProfileId = WatchedStore.activeProfileId
        WatchedStore.eraseProfile(profileId)
        WatchedStore.setActiveProfile(profileId)
        defer {
            WatchedStore.eraseProfile(profileId)
            WatchedStore.setActiveProfile(previousProfileId)
            restoreRemoteSettings()
        }

        let now = Date()
        let traktMeta = NuvioMeta(id: "tt-old-trakt-account-\(UUID().uuidString)", name: "Old Trakt", type: "movie")
        let weMeta = NuvioMeta(id: "tt-old-we-account-\(UUID().uuidString)", name: "Old WeTrakr", type: "movie")
        let oldTraktEvent = WatchedPlaybackCompletionUpload(
            completionID: "trakt-account-a-play",
            provider: .trakt,
            accountID: "trakt-account-a",
            meta: traktMeta,
            season: nil,
            episode: nil,
            watchedAt: now.addingTimeInterval(-60)
        )
        let oldWeEvent = WatchedPlaybackCompletionUpload(
            completionID: "we-account-a-play",
            provider: .wetrakr,
            accountID: "we-account-a",
            meta: weMeta,
            season: nil,
            episode: nil,
            watchedAt: now.addingTimeInterval(-60)
        )
        let traktItem = WatchedStoreItem(
            meta: traktMeta,
            watchedAt: now.addingTimeInterval(-120),
            sources: [TraktWatchProgressSource.trakt.rawValue],
            watchCountsBySource: [TraktWatchProgressSource.trakt.rawValue: 5],
            lastCountedPlaybackIDsBySource: [TraktWatchProgressSource.trakt.rawValue: "trakt-account-a-play"],
            pendingPlaybackCompletions: [oldTraktEvent]
        )
        let weItem = WatchedStoreItem(
            meta: weMeta,
            watchedAt: now.addingTimeInterval(-120),
            sources: [TraktWatchProgressSource.wetrakr.rawValue],
            watchCountsBySource: [TraktWatchProgressSource.wetrakr.rawValue: 4],
            lastCountedPlaybackIDsBySource: [TraktWatchProgressSource.wetrakr.rawValue: "we-account-a-play"],
            pendingPlaybackCompletions: [oldWeEvent]
        )
        WatchedStore.replaceAll([traktItem, weItem])

        XCTAssertTrue(WatchedStore.reconcileTraktSnapshot(
            [],
            syncStartedAt: now,
            currentAccountID: "trakt-account-b"
        ))
        XCTAssertTrue(WatchedStore.reconcileWeTrakrSnapshot(
            [],
            previousRemoteItems: [weItem],
            syncStartedAt: now,
            currentAccountID: "we-account-b"
        ))

        let storedTrakt = try! XCTUnwrap(WatchedStore.items().first { $0.meta.id == traktMeta.id })
        XCTAssertTrue(storedTrakt.sources.isEmpty)
        XCTAssertNil(storedTrakt.watchCountsBySource[TraktWatchProgressSource.trakt.rawValue])
        XCTAssertNil(storedTrakt.lastCountedPlaybackIDsBySource[TraktWatchProgressSource.trakt.rawValue])
        XCTAssertEqual(storedTrakt.pendingPlaybackCompletions, [oldTraktEvent])

        let storedWe = try! XCTUnwrap(WatchedStore.items().first { $0.meta.id == weMeta.id })
        XCTAssertTrue(storedWe.sources.isEmpty)
        XCTAssertNil(storedWe.watchCountsBySource[TraktWatchProgressSource.wetrakr.rawValue])
        XCTAssertNil(storedWe.lastCountedPlaybackIDsBySource[TraktWatchProgressSource.wetrakr.rawValue])
        XCTAssertEqual(storedWe.pendingPlaybackCompletions, [oldWeEvent])
        XCTAssertFalse(WatchedStore.visibleItems().contains { $0.meta.id == traktMeta.id || $0.meta.id == weMeta.id })
    }

    func testStaleHigherTraktSnapshotCannotReplacePendingCurrentAccountCount() {
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let profileId = "account-scoped-count-\(UUID().uuidString)"
        let previousProfileId = WatchedStore.activeProfileId
        WatchedStore.eraseProfile(profileId)
        WatchedStore.setActiveProfile(profileId)
        defer {
            WatchedStore.eraseProfile(profileId)
            WatchedStore.setActiveProfile(previousProfileId)
            restoreRemoteSettings()
        }

        let now = Date()
        let meta = NuvioMeta(id: "tt-reset-then-play-\(UUID().uuidString)", name: "Reset then play", type: "movie")
        let localCompletion = WatchedPlaybackCompletionUpload(
            completionID: "account-b-fresh-play",
            provider: .trakt,
            accountID: "trakt-account-b",
            meta: meta,
            season: nil,
            episode: nil,
            watchedAt: now.addingTimeInterval(30)
        )
        WatchedStore.replaceAll([
            WatchedStoreItem(
                meta: meta,
                watchedAt: localCompletion.watchedAt,
                sources: [TraktWatchProgressSource.trakt.rawValue],
                watchCountsBySource: [TraktWatchProgressSource.trakt.rawValue: 1],
                lastCountedPlaybackIDsBySource: [TraktWatchProgressSource.trakt.rawValue: localCompletion.completionID],
                pendingPlaybackCompletions: [localCompletion]
            )
        ])
        let staleSnapshot = WatchedStoreItem(
            meta: meta,
            watchedAt: now.addingTimeInterval(-30),
            sources: [TraktWatchProgressSource.trakt.rawValue],
            watchCountsBySource: [TraktWatchProgressSource.trakt.rawValue: 5]
        )

        XCTAssertTrue(WatchedStore.reconcileTraktSnapshot(
            [staleSnapshot],
            syncStartedAt: now,
            currentAccountID: "trakt-account-b"
        ))
        let stored = try! XCTUnwrap(WatchedStore.items().first { $0.meta.id == meta.id })
        XCTAssertEqual(stored.watchCountsBySource[TraktWatchProgressSource.trakt.rawValue], 1)
        XCTAssertEqual(stored.pendingPlaybackCompletions, [localCompletion])
    }

    func testTraktWatchedMovieAndEpisodePlayCountsImportPerSource() throws {
        let decoder = JSONDecoder()
        let movieData = Data(
            #"{"last_watched_at":"2024-01-02T00:00:00Z","plays":3,"movie":{"title":"Count Movie","year":2020,"ids":{"imdb":"tt-trakt-count-movie"}}}"#.utf8
        )
        let movieDTO = try decoder.decode(TraktWatchedMovieDTO.self, from: movieData)
        let movie = try XCTUnwrap(TraktHistoryService.watchedMovie(movieDTO))
        XCTAssertEqual(movie.watchCountsBySource[TraktWatchProgressSource.trakt.rawValue], 3)

        let legacyMovieData = Data(
            #"{"last_watched_at":"2024-01-02T00:00:00Z","movie":{"title":"Legacy Movie","ids":{"imdb":"tt-trakt-legacy-movie"}}}"#.utf8
        )
        let legacyMovieDTO = try decoder.decode(TraktWatchedMovieDTO.self, from: legacyMovieData)
        let legacyMovie = try XCTUnwrap(TraktHistoryService.watchedMovie(legacyMovieDTO))
        XCTAssertEqual(legacyMovie.watchCountsBySource[TraktWatchProgressSource.trakt.rawValue], 1)

        let showData = Data(
            #"{"last_watched_at":"2024-01-02T00:00:00Z","show":{"title":"Count Show","year":2020,"ids":{"imdb":"tt-trakt-count-show"}},"seasons":[{"number":1,"episodes":[{"number":2,"plays":4,"last_watched_at":"2024-01-02T00:00:00Z"}]}]}"#.utf8
        )
        let showDTO = try decoder.decode(TraktWatchedShowDTO.self, from: showData)
        let watchedEpisodes = try XCTUnwrap(TraktHistoryService.watchedEpisodes(showDTO))
        XCTAssertEqual(watchedEpisodes.first?.watchCountsBySource[TraktWatchProgressSource.trakt.rawValue], 4)
    }

    func testOlderWatchedMarkDoesNotTurnNewerPartialRewatchIntoSeed() {
        let contentId = "tt-cw-rewatch-seed-\(UUID().uuidString)"
        let profileId = "cw-rewatch-seed-\(UUID().uuidString)"
        let previousWatchedProfileId = WatchedStore.activeProfileId
        let previousProgressProfileId = WatchProgressLedger.activeProfileId
        WatchedStore.setActiveProfile(profileId)
        WatchProgressLedger.setActiveProfile(profileId)
        defer {
            WatchedStore.eraseProfile(profileId)
            WatchProgressLedger.eraseProfile(profileId)
            WatchedStore.setActiveProfile(previousWatchedProfileId)
            WatchProgressLedger.setActiveProfile(previousProgressProfileId)
        }

        let meta = NuvioMeta(id: contentId, name: "Rewatch seed", type: "series")
        let watchedAt = Date().addingTimeInterval(-60)
        WatchedStore.replaceAll([
            WatchedStoreItem(
                meta: meta,
                watchedAt: watchedAt,
                season: 1,
                episode: 8
            )
        ])
        guard let persistedWatchedAt = WatchedStore.watchedAt(
            metaId: contentId,
            season: 1,
            episode: 8
        ) else {
            XCTFail("The watched episode should be readable from the isolated profile")
            return
        }
        let rewatch = makeEpisodeProgress(
            contentId: contentId,
            season: 1,
            episode: 8,
            position: 300,
            lastWatchedAt: persistedWatchedAt.addingTimeInterval(30)
        )
        _ = WatchProgressLedger.upsert(rewatch)

        let candidates = WatchProgressLedger.continueWatchingCandidates()
        XCTAssertEqual(candidates.first { $0.contentId == contentId }?.progressKey, rewatch.progressKey)
        XCTAssertFalse(WatchProgressLedger.upNextSeeds().contains { $0.progressKey == rewatch.progressKey })
        let plan = ContinueWatchingBuilder.planEntries(
            candidates: candidates,
            seeds: WatchProgressLedger.upNextSeeds()
        )
        XCTAssertEqual(plan.count, 1)
        XCTAssertEqual(plan.first?.record.progressKey, rewatch.progressKey)
        XCTAssertEqual(plan.first?.isSeed, false)

        let equalTimestampProgress = makeEpisodeProgress(
            contentId: contentId,
            season: 1,
            episode: 8,
            position: 300,
            lastWatchedAt: persistedWatchedAt
        )
        _ = WatchProgressLedger.upsert(equalTimestampProgress)
        XCTAssertTrue(
            WatchProgressLedger.upNextSeeds().contains { $0.progressKey == equalTimestampProgress.progressKey },
            "A watched mark at the same timestamp still seeds the completed episode"
        )
    }

    func testPlanEntriesPreferNewerWatchedOnlySeedOverOlderEpisodeResume() {
        let contentId = "tt-cw-watched-only-seed-\(UUID().uuidString)"
        let profileId = "cw-watched-only-seed-\(UUID().uuidString)"
        let previousProfileId = WatchedStore.activeProfileId
        defer {
            WatchedStore.eraseProfile(profileId)
            WatchedStore.setActiveProfile(previousProfileId)
        }

        let meta = NuvioMeta(id: contentId, name: "Watched only seed", type: "series")
        let watchedAt = Date()
        WatchedStore.replaceAll([
            WatchedStoreItem(
                meta: meta,
                watchedAt: watchedAt,
                season: 1,
                episode: 10
            )
        ], profileId: profileId)
        WatchedStore.setActiveProfile(profileId)

        let olderResume = makeEpisodeProgress(
            contentId: contentId,
            season: 1,
            episode: 8,
            position: 300,
            lastWatchedAt: watchedAt.addingTimeInterval(-60)
        )
        let watchedOnlySeed = ContinueWatchingBuilder.watchedHistorySeeds()
            .first { $0.contentId == contentId }
        XCTAssertEqual(watchedOnlySeed?.episode, 10)
        guard let watchedOnlySeed else {
            XCTFail("The WatchedStore-only episode should produce a history seed")
            return
        }

        let plan = ContinueWatchingBuilder.planEntries(
            candidates: [olderResume],
            seeds: [watchedOnlySeed]
        )
        XCTAssertEqual(plan.count, 1)
        XCTAssertEqual(plan.first?.record.episode, 10)
        XCTAssertEqual(plan.first?.isSeed, true)

        let equalTimestampPlan = ContinueWatchingBuilder.planEntries(
            candidates: [makeEpisodeProgress(
                contentId: contentId,
                season: 1,
                episode: 8,
                position: 300,
                lastWatchedAt: watchedAt
            )],
            seeds: [watchedOnlySeed]
        )
        XCTAssertEqual(equalTimestampPlan.first?.isSeed, true)
    }

    func testResolvedSeedKeepsCachedUpNextOnlyWhenItIsAfterCurrentEpisode() {
        let meta = NuvioMeta(id: "tt-cw-cached-up-next-\(UUID().uuidString)", name: "Cached Up Next", type: "series")
        let staleCachedFinale = ContinueWatchingItem(
            meta: meta,
            streamUrl: "",
            position: 1,
            duration: 1_800,
            lastWatchedAt: Date(),
            season: 1,
            episode: 8,
            isUpNext: true
        )
        let futureCachedEpisode = ContinueWatchingItem(
            meta: meta,
            streamUrl: "",
            position: 1,
            duration: 1_800,
            lastWatchedAt: Date(),
            season: 1,
            episode: 11,
            isUpNext: true
        )

        XCTAssertFalse(
            ContinueWatchingBuilder.shouldKeepCachedUpNext(staleCachedFinale, after: (season: 1, episode: 10)),
            "A cached suggestion at or before the resolved seed must be discarded"
        )
        XCTAssertTrue(
            ContinueWatchingBuilder.shouldKeepCachedUpNext(futureCachedEpisode, after: (season: 1, episode: 10)),
            "A cached episode beyond the resolved seed remains a valid fallback"
        )
        XCTAssertFalse(ContinueWatchingBuilder.shouldKeepCachedUpNext(futureCachedEpisode, after: nil))
    }

    func testHomeMergeExcludesRemovedPersistedItemAndLetsStoreWin() {
        let now = Date()
        let persistedMeta = NuvioMeta(id: "tt-cw-persisted-\(UUID().uuidString)", name: "Persisted", type: "series")
        let updatedMeta = NuvioMeta(id: "tt-cw-updated-\(UUID().uuidString)", name: "Updated", type: "series")
        let memoryOnlyMeta = NuvioMeta(id: "tt-cw-memory-only-\(UUID().uuidString)", name: "Memory only", type: "series")
        let originallyPersisted = ContinueWatchingItem(
            meta: persistedMeta,
            streamUrl: "",
            position: 300,
            duration: 1_000,
            lastWatchedAt: now.addingTimeInterval(-10 * 24 * 60 * 60),
            season: 1,
            episode: 8
        )
        let staleMemoryOnlyValue = ContinueWatchingItem(
            meta: updatedMeta,
            streamUrl: "",
            position: 300,
            duration: 1_000,
            lastWatchedAt: now.addingTimeInterval(-3 * 24 * 60 * 60),
            season: 1,
            episode: 8
        )
        let currentStoreValue = ContinueWatchingItem(
            meta: updatedMeta,
            streamUrl: "",
            position: 400,
            duration: 1_000,
            lastWatchedAt: now,
            season: 1,
            episode: 9
        )
        let releaseFormatter = DateFormatter()
        releaseFormatter.calendar = Calendar(identifier: .gregorian)
        releaseFormatter.timeZone = .current
        releaseFormatter.dateFormat = "yyyy-MM-dd"
        let recentRelease = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        let highRecencyMemoryOnly = ContinueWatchingItem(
            meta: memoryOnlyMeta,
            streamUrl: "",
            position: 1,
            duration: 1_800,
            lastWatchedAt: now.addingTimeInterval(-30 * 24 * 60 * 60),
            season: 1,
            episode: 2,
            released: releaseFormatter.string(from: recentRelease),
            isUpNext: true,
            upNextSeedSeason: 1
        )

        let memoryOnlyItems = ContinueWatchingBuilder.memoryOnlyItems(
            from: [originallyPersisted, staleMemoryOnlyValue, highRecencyMemoryOnly],
            persistedItemIDs: [persistedMeta.id]
        )
        XCTAssertFalse(memoryOnlyItems.contains { $0.meta.id == persistedMeta.id })
        XCTAssertGreaterThan(highRecencyMemoryOnly.recencySortDate, originallyPersisted.recencySortDate)

        let merged = ContinueWatchingBuilder.mergeMemoryOnlyItems(
            memoryOnlyItems,
            with: [currentStoreValue]
        )
        XCTAssertFalse(merged.contains { $0.meta.id == persistedMeta.id }, "A removed first-page card must not reappear from memory")
        XCTAssertEqual(merged.first { $0.meta.id == updatedMeta.id }?.episode, 9, "The current store value must override a stale memory-only card")
        XCTAssertTrue(merged.contains { $0.meta.id == memoryOnlyMeta.id }, "A later page remains visible even when recency sorting changes its position")
    }

    // MARK: - Issue #138 Autoplay and Unmark Regressions

    func testUnmarkingEpisodeRetiresCompletedLedgerRowsAndPreservesPartialResume() {
        let seriesMeta = NuvioMeta(
            id: "tt9999001",
            name: "Unmark Series",
            description: nil,
            posterUrl: nil,
            backgroundUrl: nil,
            logoUrl: nil,
            imdbId: "tt9999001",
            tmdbId: 401,
            type: "series",
            year: 2024,
            genres: nil,
            rating: nil,
            releaseInfo: nil,
            runtime: nil,
            cast: nil,
            director: nil,
            writer: nil,
            certification: nil,
            country: nil,
            released: nil,
            videos: [
                NuvioVideo(id: "tt9999001:1:1", title: "E1", season: 1, episode: 1),
                NuvioVideo(id: "tt9999001:1:2", title: "E2", season: 1, episode: 2),
                NuvioVideo(id: "tt9999001:1:3", title: "E3", season: 1, episode: 3)
            ]
        )

        let ep1Key = WatchProgressLedger.progressKey(contentId: seriesMeta.id, season: 1, episode: 1)
        let ep2Key = WatchProgressLedger.progressKey(contentId: seriesMeta.id, season: 1, episode: 2)

        defer {
            _ = WatchProgressLedger.remove(keys: [ep1Key, ep2Key])
            _ = WatchedStore.removeEpisode(meta: seriesMeta, season: 1, episode: 1)
            _ = WatchedStore.removeEpisode(meta: seriesMeta, season: 1, episode: 2)
        }

        // Ep 1 is completed (>= 90% progress)
        let ep1CompletedRecord = WatchProgressRecord(
            progressKey: ep1Key,
            contentId: seriesMeta.id,
            contentType: seriesMeta.type,
            videoId: "tt9999001:1:1",
            season: 1,
            episode: 1,
            position: 950,
            duration: 1000,
            lastWatchedAt: Date().addingTimeInterval(-100),
            isPendingPush: false
        )
        _ = WatchProgressLedger.upsert(ep1CompletedRecord)
        XCTAssertTrue(WatchProgressLedger.isComplete(ep1CompletedRecord))

        // Ep 2 is partial (< 90% progress)
        let ep2PartialRecord = WatchProgressRecord(
            progressKey: ep2Key,
            contentId: seriesMeta.id,
            contentType: seriesMeta.type,
            videoId: "tt9999001:1:2",
            season: 1,
            episode: 2,
            position: 300,
            duration: 1000,
            lastWatchedAt: Date().addingTimeInterval(-50),
            isPendingPush: false
        )
        _ = WatchProgressLedger.upsert(ep2PartialRecord)
        XCTAssertFalse(WatchProgressLedger.isComplete(ep2PartialRecord))

        // Mark Ep 1 watched in WatchedStore
        XCTAssertTrue(WatchedStore.markWatched(seriesMeta, season: 1, episode: 1))
        XCTAssertTrue(WatchedStore.containsEpisode(meta: seriesMeta, season: 1, episode: 1))

        // Ep 1 is a seed for Next Up
        let seedsBefore = WatchProgressLedger.upNextSeeds()
        XCTAssertTrue(seedsBefore.contains { $0.contentId == seriesMeta.id && $0.season == 1 && $0.episode == 1 })

        // Now unmark Ep 1
        XCTAssertTrue(WatchedStore.removeEpisode(meta: seriesMeta, season: 1, episode: 1))
        XCTAssertFalse(WatchedStore.containsEpisode(meta: seriesMeta, season: 1, episode: 1))

        // Ep 1's completed record should be retired from the ledger
        let ep1RecordAfter = WatchProgressLedger.record(forKey: ep1Key)
        XCTAssertNil(ep1RecordAfter, "Completed ledger row should be retired when unmarking episode")

        // Ep 2's partial resume record must be preserved
        let ep2RecordAfter = WatchProgressLedger.record(forKey: ep2Key)
        XCTAssertNotNil(ep2RecordAfter, "Partial resume record must be preserved when unmarking episode")
        XCTAssertEqual(ep2RecordAfter?.position, 300)

        // Ep 1 should no longer be an upNextSeed
        let seedsAfter = WatchProgressLedger.upNextSeeds()
        XCTAssertFalse(seedsAfter.contains { $0.contentId == seriesMeta.id && $0.season == 1 && $0.episode == 1 }, "Unmarked episode must not remain an upNextSeed")
    }

    @MainActor
    func testAetherPlaybackControllerAwaitingEngineLoadReportsZeroClockAndNoFirstFrame() {
        guard let controller = AetherPlaybackController() else {
            return
        }
        defer { controller.destroyPlayer() }

        let request = PlaybackLoadRequest(
            videoURL: URL(string: "http://example.com/video.mp4")!,
            streamName: "Test Episode",
            streamDescription: "S1:E2"
        )

        controller.load(request, generation: 1)

        // Immediately after load() is initiated, controller must report loading with zero clock and no first frame
        XCTAssertTrue(controller.isPlayerLoading)
        XCTAssertFalse(controller.isPlayerEnded)
        XCTAssertFalse(controller.isAtEndOfFile)
        XCTAssertFalse(controller.hasFirstFrameReadyForDisplay)
        XCTAssertFalse(controller.isTransportPlaying)
        XCTAssertEqual(controller.positionMs, 0)
        XCTAssertEqual(controller.durationMs, 0)
        XCTAssertFalse(controller.hasCoherentTimeSample)

        // refreshPlaybackState() while awaiting load must also keep loading and zero clock
        controller.refreshPlaybackState()
        XCTAssertTrue(controller.isPlayerLoading)
        XCTAssertFalse(controller.isPlayerEnded)
        XCTAssertFalse(controller.hasFirstFrameReadyForDisplay)
        XCTAssertEqual(controller.positionMs, 0)
    }

    func testDelayedSyncForProfileACannotModifyProfileBAfterProfileSwitch() {
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let profileA = "profile-a-\(UUID().uuidString)"
        let profileB = "profile-b-\(UUID().uuidString)"
        let previousWatchedProfile = WatchedStore.activeProfileId
        let previousProgressProfile = WatchProgressLedger.activeProfileId
        let unscopedWatchedBefore = WatchedStore.items(profileId: nil)
        defer {
            WatchedStore.eraseProfile(profileA)
            WatchedStore.eraseProfile(profileB)
            WatchProgressLedger.eraseProfile(profileA)
            WatchProgressLedger.eraseProfile(profileB)
            WatchedStore.setActiveProfile(previousWatchedProfile)
            WatchedStore.replaceAll(unscopedWatchedBefore, profileId: nil)
            WatchProgressLedger.setActiveProfile(previousProgressProfile)
            restoreRemoteSettings()
        }

        // Set up Profile B as active
        WatchedStore.setActiveProfile(profileB)
        WatchProgressLedger.setActiveProfile(profileB)

        let metaB = NuvioMeta(id: "tt_item_b_\(UUID().uuidString)", name: "Movie B", type: "movie")
        _ = WatchedStore.markWatched(metaB)

        let recordB = WatchProgressRecord(
            progressKey: metaB.id,
            contentId: metaB.id,
            contentType: "movie",
            videoId: metaB.id,
            season: nil,
            episode: nil,
            position: 500,
            duration: 1000,
            lastWatchedAt: Date(),
            isPendingPush: false
        )
        _ = WatchProgressLedger.upsert(recordB)

        XCTAssertEqual(WatchedStore.items().map(\.meta.id), [metaB.id])
        XCTAssertEqual(WatchedStore.items(profileId: profileB).map(\.meta.id), [metaB.id])
        XCTAssertEqual(WatchProgressLedger.records().map(\.contentId), [metaB.id])

        // Simulate delayed sync for Profile A finishing while Profile B is active
        let syncStartedAt = Date().addingTimeInterval(-10)
        let metaA = NuvioMeta(id: "tt_item_a_\(UUID().uuidString)", name: "Movie A", type: "movie")
        let itemA = WatchedStoreItem(
            meta: metaA,
            watchedAt: syncStartedAt,
            sources: [TraktWatchProgressSource.nuvioSync.rawValue]
        )
        let recordA = WatchProgressRecord(
            progressKey: metaA.id,
            contentId: metaA.id,
            contentType: "movie",
            videoId: metaA.id,
            season: nil,
            episode: nil,
            position: 250,
            duration: 1000,
            lastWatchedAt: syncStartedAt,
            isPendingPush: false
        )

        // Perform reconcile with profileId: profileA
        let watchedResult = WatchedStore.reconcileNuvioSnapshot([itemA], syncStartedAt: syncStartedAt, profileId: profileA)
        XCTAssertTrue(watchedResult)

        let progressResult = WatchProgressLedger.reconcileRemote([recordA], syncStartedAt: syncStartedAt, profileId: profileA)
        XCTAssertTrue(progressResult.saved)

        // Verify Profile B remains completely untouched
        XCTAssertEqual(WatchedStore.items().map(\.meta.id), [metaB.id])
        XCTAssertEqual(WatchedStore.items(profileId: profileB).map(\.meta.id), [metaB.id])
        XCTAssertEqual(WatchProgressLedger.records().map(\.contentId), [metaB.id])

        // Verify Profile A received its synced items
        XCTAssertEqual(WatchedStore.items(profileId: profileA).map(\.meta.id), [metaA.id])
        XCTAssertEqual(WatchProgressLedger.records(profileId: profileA).map(\.contentId), [metaA.id])
    }

    func testImplicitWatchedOperationsUseActiveProfileAndKeepExplicitNilUnscoped() {
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let profileA = "watched-implicit-a-\(UUID().uuidString)"
        let profileB = "watched-implicit-b-\(UUID().uuidString)"
        let previousProfile = WatchedStore.activeProfileId
        let unscopedItemsBefore = WatchedStore.items(profileId: nil)
        let unscopedTombstonesBefore = WatchedStore.tombstones(profileId: nil)
        defer {
            WatchedStore.eraseProfile(profileA)
            WatchedStore.eraseProfile(profileB)
            WatchedStore.setActiveProfile(previousProfile)
            WatchedStore.replaceAll(unscopedItemsBefore, profileId: nil)
            restoreRemoteSettings()
        }

        let existingB = NuvioMeta(id: "tt_existing_b_\(UUID().uuidString)", name: "Existing B", type: "movie")
        WatchedStore.replaceAll([
            WatchedStoreItem(meta: existingB, watchedAt: Date(), sources: [])
        ], profileId: profileB)
        WatchedStore.setActiveProfile(profileA)

        let markedA = NuvioMeta(id: "tt_marked_a_\(UUID().uuidString)", name: "Marked A", type: "movie")
        XCTAssertTrue(WatchedStore.markWatched(markedA))
        XCTAssertEqual(WatchedStore.items().map(\.meta.id), [markedA.id])
        XCTAssertEqual(WatchedStore.items(profileId: profileA).map(\.meta.id), [markedA.id])
        XCTAssertEqual(WatchedStore.items(profileId: profileB).map(\.meta.id), [existingB.id])
        XCTAssertEqual(WatchedStore.items(profileId: nil), unscopedItemsBefore)
        XCTAssertTrue(WatchedStore.currentSnapshot().contains(metaId: markedA.id, type: markedA.canonicalType))

        let removedA = NuvioMeta(id: "tt_removed_a_\(UUID().uuidString)", name: "Removed A", type: "movie")
        XCTAssertTrue(WatchedStore.markWatched(removedA))
        XCTAssertTrue(WatchedStore.remove(meta: removedA))
        XCTAssertTrue(WatchedStore.tombstones().contains { $0.metaId == removedA.id })
        XCTAssertTrue(WatchedStore.tombstones(profileId: profileA).contains { $0.metaId == removedA.id })
        XCTAssertEqual(WatchedStore.tombstones(profileId: nil), unscopedTombstonesBefore)
        XCTAssertEqual(WatchedStore.items(profileId: profileB).map(\.meta.id), [existingB.id])
    }

    func testBackgroundWatchedReconciliationAllowsMainQueueObserverReentry() async {
        let profile = "watched-observer-\(UUID().uuidString)"
        let previousProfile = WatchedStore.activeProfileId
        WatchedStore.eraseProfile(profile)
        WatchedStore.setActiveProfile(profile)
        let probe = WatchedStoreReconciliationProbe()
        let reconciliationCompleted = expectation(description: "watched reconciliation completes")
        let observerCompleted = expectation(description: "main queue observer reenters WatchedStore")
        let observer = NotificationCenter.default.addObserver(
            forName: WatchedStore.changedNotification,
            object: nil,
            queue: .main
        ) { _ in
            guard probe.beginObserverDelivery() else { return }
            let reentryCompleted = DispatchSemaphore(value: 0)
            DispatchQueue.global(qos: .userInitiated).async {
                _ = WatchedStore.items()
                reentryCompleted.signal()
            }
            // Bound the observer wait: on a lock inversion this lets the
            // notification return, releasing the store lock for the reentry.
            let completed = reentryCompleted.wait(timeout: .now() + .milliseconds(250)) == .success
            probe.recordReentryCompleted(completed)
            observerCompleted.fulfill()
        }
        defer {
            NotificationCenter.default.removeObserver(observer)
            WatchedStore.eraseProfile(profile)
            WatchedStore.setActiveProfile(previousProfile)
        }

        let item = WatchedStoreItem(
            meta: NuvioMeta(id: "tt_observer_\(UUID().uuidString)", name: "Observer", type: "movie"),
            watchedAt: Date(),
            sources: []
        )
        DispatchQueue.global(qos: .userInitiated).async {
            probe.recordReconciliationSucceeded(
                WatchedStore.reconcileNuvioSnapshot([item], syncStartedAt: Date())
            )
            reconciliationCompleted.fulfill()
        }

        await fulfillment(of: [reconciliationCompleted, observerCompleted], timeout: 2.0)
        XCTAssertTrue(probe.reconciliationSucceeded)
        XCTAssertTrue(probe.reentryCompleted, "The observer should read the store after reconciliation releases its cache lock")
    }

    @MainActor
    func testWatchedProfileAReconciliationCannotRemoveProfileBContinueWatching() async throws {
        let restoreRemoteSettings = disableRemoteWatchedSyncForTest()
        let profileA = "watched-cw-a-\(UUID().uuidString)"
        let profileB = "watched-cw-b-\(UUID().uuidString)"
        let previousWatchedProfile = WatchedStore.activeProfileId
        let previousContinueWatchingProfile = ContinueWatchingStore.activeProfileId
        let previousProgressProfile = WatchProgressLedger.activeProfileId
        ContinueWatchingBuilder.cancelScheduledRebuild()
        defer {
            ContinueWatchingBuilder.cancelScheduledRebuild()
            ContinueWatchingStore.eraseProfile(profileA)
            ContinueWatchingStore.eraseProfile(profileB)
            WatchedStore.eraseProfile(profileA)
            WatchedStore.eraseProfile(profileB)
            ContinueWatchingStore.setActiveProfile(previousContinueWatchingProfile)
            WatchedStore.setActiveProfile(previousWatchedProfile)
            WatchProgressLedger.setActiveProfile(previousProgressProfile)
            restoreRemoteSettings()
        }

        // Profile switching updates Continue Watching before WatchedStore.
        ContinueWatchingStore.setActiveProfile(profileB)
        WatchedStore.setActiveProfile(profileA)
        let sharedTitle = NuvioMeta(
            id: "tt_shared_cw_\(UUID().uuidString)",
            name: "Shared title",
            type: "movie"
        )
        ContinueWatchingStore.save(
            meta: sharedTitle,
            streamUrl: "test://profile-b",
            position: 120,
            duration: 1_800
        )
        let profileBLedgerBefore = WatchProgressLedger.records(profileId: profileB)
            .filter { $0.contentId == sharedTitle.id }
        XCTAssertEqual(ContinueWatchingStore.items().map(\.meta.id), [sharedTitle.id])
        XCTAssertEqual(profileBLedgerBefore.count, 1)

        let remoteA = WatchedStoreItem(
            meta: sharedTitle,
            watchedAt: Date().addingTimeInterval(30),
            sources: [TraktWatchProgressSource.nuvioSync.rawValue]
        )
        XCTAssertTrue(WatchedStore.reconcileNuvioSnapshot(
            [remoteA],
            syncStartedAt: Date().addingTimeInterval(60),
            profileId: profileA
        ))
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(WatchedStore.items(profileId: profileA).map(\.meta.id), [sharedTitle.id])
        XCTAssertEqual(ContinueWatchingStore.activeProfileId, profileB)
        XCTAssertEqual(ContinueWatchingStore.items().map(\.meta.id), [sharedTitle.id])
        XCTAssertEqual(
            WatchProgressLedger.records(profileId: profileB).filter { $0.contentId == sharedTitle.id },
            profileBLedgerBefore
        )

        // The removal/retirement path has the same split active-profile window.
        // No completed Profile A ledger row is needed to exercise its CW cleanup.
        WatchedStore.retireCompletedLedgerRows(meta: sharedTitle, profileId: profileA)
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(ContinueWatchingStore.items().map(\.meta.id), [sharedTitle.id])
        XCTAssertEqual(
            WatchProgressLedger.records(profileId: profileB).filter { $0.contentId == sharedTitle.id },
            profileBLedgerBefore
        )
    }

    func testConcurrentPlaybackSavesSurviveReconciliation() async {
        let testProfile = "profile-concurrent-\(UUID().uuidString)"
        defer {
            WatchedStore.eraseProfile(testProfile)
            WatchProgressLedger.eraseProfile(testProfile)
            WatchedStore.setActiveProfile(previousDismissalProfileId)
            WatchProgressLedger.setActiveProfile(previousDismissalProfileId)
        }

        WatchedStore.setActiveProfile(testProfile)
        WatchProgressLedger.setActiveProfile(testProfile)

        // Seed initial progress
        let initialRecord = WatchProgressRecord(
            progressKey: "tt_base",
            contentId: "tt_base",
            contentType: "movie",
            videoId: "tt_base",
            season: nil,
            episode: nil,
            position: 100,
            duration: 1000,
            lastWatchedAt: Date().addingTimeInterval(-60),
            isPendingPush: false
        )
        _ = WatchProgressLedger.upsert(initialRecord, profileId: testProfile)

        let syncStartedAt = Date()

        // Run concurrent reconciliation and playback saves
        await withTaskGroup(of: Void.self) { group in
            // Reconcile task
            group.addTask {
                for i in 0..<10 {
                    let remoteItem = WatchProgressRecord(
                        progressKey: "tt_remote_\(i)",
                        contentId: "tt_remote_\(i)",
                        contentType: "movie",
                        videoId: "tt_remote_\(i)",
                        season: nil,
                        episode: nil,
                        position: 300,
                        duration: 1000,
                        lastWatchedAt: syncStartedAt.addingTimeInterval(Double(-i)),
                        isPendingPush: false
                    )
                    _ = WatchProgressLedger.reconcileRemote([remoteItem], syncStartedAt: syncStartedAt, profileId: testProfile)
                }
            }

            // Playback save task (newer progress)
            group.addTask {
                for i in 0..<10 {
                    let playbackRecord = WatchProgressRecord(
                        progressKey: "tt_playback_\(i)",
                        contentId: "tt_playback_\(i)",
                        contentType: "movie",
                        videoId: "tt_playback_\(i)",
                        season: nil,
                        episode: nil,
                        position: 800,
                        duration: 1000,
                        lastWatchedAt: Date(),
                        isPendingPush: true
                    )
                    _ = WatchProgressLedger.upsert(playbackRecord, profileId: testProfile)
                }
            }
        }

        let finalRecords = WatchProgressLedger.records(profileId: testProfile)
        // All playback records must survive
        for i in 0..<10 {
            let key = "tt_playback_\(i)"
            XCTAssertTrue(finalRecords.contains { $0.progressKey == key }, "Playback record \(key) must survive concurrent reconciliation")
        }
    }

    func testLibraryMutationTargetsOnlyCheckedScrobbleProviders() throws {
        let profileId = dismissalTestProfileId
        let store = ProfileSettings.current
        store.set(TraktLibrarySourceMode.local.rawValue, forKey: SettingsKey.traktLibrarySourceMode)
        store.set("trakt-test-client", forKey: SettingsKey.traktClientID)
        store.set("trakt-test-secret", forKey: SettingsKey.traktClientSecret)
        store.set("trakt-test-client", forKey: "nuvio.tv.trakt.auth.credentialClientID")
        store.set("trakt-access-token", forKey: "nuvio.tv.trakt.auth.accessToken")
        store.set("trakt-refresh-token", forKey: "nuvio.tv.trakt.auth.refreshToken")
        store.set("trakt-test-user", forKey: "nuvio.tv.trakt.auth.userSlug")
        store.set(true, forKey: SettingsKey.traktConnected)
        store.set(false, forKey: SettingsKey.traktScrobbleEnabled)

        let disabledContext = try XCTUnwrap(
            WatchedStore.captureLibraryMutationContext(for: .local, profileId: profileId)
        )
        XCTAssertEqual(disabledContext.targets.map(\.provider), [.nuvioSync])

        store.set(true, forKey: SettingsKey.traktScrobbleEnabled)
        let enabledContext = try XCTUnwrap(
            WatchedStore.captureLibraryMutationContext(for: .local, profileId: profileId)
        )
        XCTAssertEqual(Set(enabledContext.targets.map(\.provider)), [.nuvioSync, .trakt])
        XCTAssertEqual(
            enabledContext.targets.first(where: { $0.provider == .trakt })?.accountID,
            "trakt-test-user"
        )
        XCTAssertNotEqual(disabledContext, enabledContext)
    }
}
