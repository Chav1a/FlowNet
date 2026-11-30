import Foundation

// Fork addition (Chav1a/NuvioTVOS): the search of official NuvioTV's BuiltInUsenetService.kt.
// Indexers are searched by IMDb, TVDB or TMDB id (falling back to the title), checked against the
// title's names and years, deduplicated, filtered and sorted, and listed as one stream group whose
// streams are ordinary Stremio Usenet streams (`nzbUrl`), which the existing Swift NNTP engine
// plays with the servers of Settings → Usenet. Not ported (Android-only or out of scope for now):
// anime catalog id mapping through Simkl, per-release play history badges, source statistics and
// the phone setup page. See FORK.md.

/// One update of the built-in group while its search runs.
struct BuiltInUsenetUpdate: Sendable {
    var streams: [NuvioStream]
    /// Per indexer, never raw errors: they could contain keys.
    var failures: [String]
    var finished: Bool
}

enum BuiltInUsenetService {
    static let groupID = "fork.builtin-usenet"
    static let groupName = "Built-in Usenet"
    static let userAgent: String = {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return "Nuvio/" + (version.isEmpty ? "dev" : version)
    }()
    static let types: Set<String> = ["movie", "series", "tv", "show"]
    /// How long a search waits for every indexer before it shows what came.
    static let completeResultsWait: Duration = .seconds(5)
    /// How long a movie's ID results wait for its metadata before they are listed unchecked.
    static let idCheckWait: Duration = .seconds(3)

    /// The group as it first shows in the stream list, before any indexer answered.
    static var loadingGroup: AddonStreamGroup {
        AddonStreamGroup(addonId: groupID, displayName: groupName, streams: [], isLoading: true, error: nil)
    }

    /// What a stream list's search runs with, captured for the active profile when the list starts
    /// (upstream's profile-binding rule): nil when built-in Usenet isn't ready for [type].
    struct Session: Sendable {
        let config: BuiltInUsenetConfiguration
        let tmdbKey: String?
    }

    static func session(type: String, store: UserDefaults = ProfileSettings.current,
                        profileScope: String = ProfileSettings.activeProfileScope) -> Session? {
        let config = BuiltInUsenetStore.configuration(profileScope: profileScope)
        guard types.contains(type.lowercased()),
              config.ready(hasProviders: hasEnabledProviders(store: store)) else { return nil }
        return Session(config: config, tmdbKey: TmdbDetailsService.currentApiKey)
    }

    /// At least one enabled server under Settings → Usenet: what search needs, and what Settings checks.
    static func hasEnabledProviders(store: UserDefaults = ProfileSettings.current) -> Bool {
        UsenetSettings.servers(store: store).contains { $0.isEnabled }
    }

    /// Fork (FlowNet): why built-in Usenet doesn't search this title though it is set up (an indexer
    /// is saved). Nil when it searches, isn't set up, or doesn't search this type. The stream list
    /// shows it instead of an add-on message, since built-in Usenet never needs a stream add-on.
    static func notReadyReason(type: String, store: UserDefaults = ProfileSettings.current,
                               profileScope: String = ProfileSettings.activeProfileScope) -> BuiltInUsenetReadiness? {
        guard types.contains(type.lowercased()) else { return nil }
        let config = BuiltInUsenetStore.configuration(profileScope: profileScope)
        let readiness = config.readiness(hasProviders: hasEnabledProviders(store: store))
        guard readiness != .ready, config.isSetUp else { return nil }
        return readiness
    }

    /// The whole search as a stream group, for StreamsRepository: partial lists while indexers
    /// answer, then the final one. Errors are per indexer and never raw.
    static func fetchGroup(session: Session, type: String, videoId: String,
                           onPartial: @escaping @Sendable (AddonStreamGroup) async -> Void) async -> AddonStreamGroup {
        let final = FinalBox()
        let key = session.tmdbKey
        await search(config: session.config, type: type, videoId: videoId,
                     metadataLookup: { await BuiltInUsenetMetadata.lookup($0, apiKey: key) }) { update in
            let failure = update.streams.isEmpty && !update.failures.isEmpty ? update.failures.joined(separator: "\n") : nil
            let group = AddonStreamGroup(addonId: groupID, displayName: groupName, streams: update.streams,
                                         isLoading: !update.finished, error: update.finished ? failure : nil)
            if update.finished { await final.set(group) } else { await onPartial(group) }
        }
        return await final.group ?? AddonStreamGroup(addonId: groupID, displayName: groupName, streams: [], isLoading: false, error: nil)
    }

    private actor FinalBox {
        var group: AddonStreamGroup?
        func set(_ value: AddonStreamGroup) { group = value }
    }

    /// Season and episode from an episode video id (tt123:1:2, tmdb:10:1:2).
    static func episodeNumbers(_ videoId: String) -> (Int?, Int?) {
        let parts = videoId.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= (videoId.hasPrefix("tmdb:") ? 4 : 3) else { return (nil, nil) }
        return (Int(parts[parts.count - 2]), Int(parts[parts.count - 1]))
    }

    /// Searches with [config] alone: it never reads the active profile, and every indexer request,
    /// child tasks included, sends [config]'s User-Agent. [metadataLookup] brings its own TMDB key.
    static func search(config: BuiltInUsenetConfiguration, type: String, videoId: String,
                       client: NewznabClient = .shared,
                       metadataLookup: @escaping @Sendable (UsenetSearchRequest) async -> BuiltInUsenetMetadata? = { _ in nil },
                       onUpdate: @escaping @Sendable (BuiltInUsenetUpdate) async -> Void) async {
        await NewznabClient.$agent.withValue(config.searchAgent) {
            await searchBound(config: config, type: type, videoId: videoId, client: client,
                              metadataLookup: metadataLookup, onUpdate: onUpdate)
        }
    }

    private static func searchBound(config: BuiltInUsenetConfiguration, type: String, videoId: String,
                                    client: NewznabClient,
                                    metadataLookup: @escaping @Sendable (UsenetSearchRequest) async -> BuiltInUsenetMetadata?,
                                    onUpdate: @escaping @Sendable (BuiltInUsenetUpdate) async -> Void) async {
        let series = type.lowercased() != "movie"
        let (season, episode) = episodeNumbers(videoId)
        let base = videoId.split(separator: ":").first.map(String.init) ?? videoId
        let imdb = BuiltInRegex("tt\\d+").matchesWhole(base) ? base : nil
        let tmdb: String? = videoId.hasPrefix("tmdb:")
            ? videoId.dropFirst(5).split(separator: ":").first.map(String.init).flatMap { Int($0) != nil ? $0 : nil } : nil
        if series && (season == nil || season! < 0 || episode == nil || episode! < 1) {
            await onUpdate(BuiltInUsenetUpdate(streams: [], failures: [], finished: true))
            return
        }
        guard imdb != nil || tmdb != nil else {
            await onUpdate(BuiltInUsenetUpdate(streams: [], failures: [], finished: true))
            return
        }
        let request = UsenetSearchRequest(imdbId: imdb, tmdbId: tmdb, season: season, episode: episode, series: series)
        let collector = Collector()
        // The title's names, years and season episode counts: asked for alongside the indexers. The
        // list never waits for them; it is arranged with them once they came.
        let metadata = Task { () -> BuiltInUsenetMetadata? in
            let facts = await metadataLookup(request)
            await collector.setFacts(facts)
            return facts
        }
        defer { metadata.cancel() }
        let enabled = config.indexers.filter(\.enabled)
        // Every indexer at once unless priority fallback is on: then equal priorities together, and
        // lower ones only when nothing was listed.
        let tiers: [[UsenetIndexer]] = config.indexerFallback
            ? Dictionary(grouping: enabled, by: \.priority).sorted { $0.key < $1.key }.map(\.value)
            : [enabled]
        var listed: [NuvioStream] = []
        func show(finished: Bool) async {
            let found = await collector.releases
            let facts = await collector.facts
            listed = arranged(found, config: config, series: series, facts: facts).compactMap {
                stream(for: $0, config: config, series: series, request: request, seasonEpisodes: facts?.seasonEpisodes)
            }
            await onUpdate(BuiltInUsenetUpdate(streams: listed, failures: await collector.failures, finished: finished))
        }
        enum Event: Sendable { case answered, waitOver }
        for (tierIndex, tier) in tiers.enumerated() {
            // Like other sources, the list appears whole once every indexer answered, unless one is
            // slow: after a short wait it shows what came and fills in from there.
            var waiting = !config.progressiveResults
            await withTaskGroup(of: Event.self) { group in
                for indexer in tier {
                    group.addTask {
                        switch await searchIndexer(indexer, request: request, config: config, client: client, metadata: metadata) {
                        case .success(let found): await collector.add(found)
                        case .failure(let error): await collector.fail(Self.failureText(indexer, error))
                        }
                        return .answered
                    }
                }
                if waiting {
                    group.addTask {
                        try? await Task.sleep(for: completeResultsWait)
                        return .waitOver
                    }
                }
                var remaining = tier.count
                while let event = await group.next() {
                    if Task.isCancelled { break }
                    switch event {
                    case .waitOver: waiting = false
                    case .answered: remaining -= 1
                    }
                    if remaining == 0 { break }
                    if !waiting { await show(finished: false) }
                }
                group.cancelAll()
            }
            if Task.isCancelled { return }
            let last = tierIndex == tiers.count - 1
            await show(finished: last)
            // A lower priority is searched only when this one listed nothing.
            if !listed.isEmpty {
                if !last { await show(finished: true) }
                return
            }
        }
        if tiers.isEmpty { await onUpdate(BuiltInUsenetUpdate(streams: [], failures: [], finished: true)) }
    }

    /// One indexer's results: by id, checked against the title's names; by title when nothing came.
    private static func searchIndexer(_ indexer: UsenetIndexer, request: UsenetSearchRequest, config: BuiltInUsenetConfiguration,
                                      client: NewznabClient, metadata: Task<BuiltInUsenetMetadata?, Never>) async -> Result<[BuiltInUsenetRelease], Error> {
        do {
            let caps = try await client.capabilities(indexer)
            let canSearchId = NewznabProtocol.searchURL(indexer, request, caps) != nil
            var search = request
            if !canSearchId {
                guard let facts = await metadata.value else { throw NewznabResponseError() }
                search = facts.request
            }
            let limit = config.indexerResults(indexer)
            var found = try await client.search(indexer, search, caps, results: limit)
            if request.series {
                if let facts = await metadata.value { found = NewznabProtocol.seriesResultsOf(facts.request, found) }
            } else if canSearchId, !found.isEmpty, let facts = await value(of: metadata, within: idCheckWait) {
                found = NewznabProtocol.idResultsOf(facts.request, found)
            }
            if found.isEmpty, let again = try await askAgain(indexer, search, caps, limit, client: client, metadata: metadata) {
                found = again
            }
            return .success(found)
        } catch {
            return .failure(error)
        }
    }

    /// Asks again when a search found nothing: by title after an ID search, then by the original title.
    private static func askAgain(_ indexer: UsenetIndexer, _ searched: UsenetSearchRequest, _ caps: NewznabCapabilities, _ results: Int,
                                 client: NewznabClient, metadata: Task<BuiltInUsenetMetadata?, Never>) async throws -> [BuiltInUsenetRelease]? {
        guard let url = NewznabProtocol.searchURL(indexer, searched, caps), let facts = await metadata.value else { return nil }
        var byTitle = facts.request
        byTitle.imdbId = nil
        byTitle.tmdbId = nil
        byTitle.tvdbId = nil
        var attempts: [UsenetSearchRequest] = []
        if NewznabProtocol.isIdSearch(url) { attempts.append(byTitle) }
        // Indexers search Latin text; an original title in another script would find nothing.
        if let original = byTitle.originalTitle, NewznabProtocol.hasLatinLetter(original) {
            var swapped = byTitle
            swapped.title = original
            swapped.originalTitle = byTitle.title
            attempts.append(swapped)
        }
        for attempt in attempts where NewznabProtocol.searchURL(indexer, attempt, caps) != nil {
            do {
                var found = try await client.search(indexer, attempt, caps, results: results)
                if attempt.series { found = NewznabProtocol.seriesResultsOf(facts.request, found) }
                if !found.isEmpty { return found }
            } catch let error as IndexerCooldownError {
                throw error
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                continue
            }
        }
        return nil
    }

    /// [task]'s value when it is ready within [limit], nil otherwise. A task group can't do this: it
    /// waits for its children, and a child awaiting [task] ignores cancellation. Upstream's helper can.
    private static func value<T: Sendable>(of task: Task<T?, Never>, within limit: Duration) async -> T? {
        let (seconds, attoseconds) = limit.components
        return await CinemetaCatalogRepository.value(of: task, within: Double(seconds) + Double(attoseconds) / 1e18) ?? nil
    }

    /// Series checks, deduplication, filters, sorting and the result limit.
    static func arranged(_ releases: [BuiltInUsenetRelease], config: BuiltInUsenetConfiguration, series: Bool,
                         facts: BuiltInUsenetMetadata?) -> [BuiltInUsenetRelease] {
        var listed = releases
        if series, let facts {
            listed = NewznabProtocol.withoutNamesakeReleases(facts.request, NewznabProtocol.seriesResultsOf(facts.request, listed))
        }
        let seasonEpisodes = facts?.seasonEpisodes
        if config.hideDuplicates {
            listed = NewznabProtocol.withoutDuplicates(listed, config, seasonEpisodes: seasonEpisodes, series: series)
        }
        return NewznabProtocol.arrange(listed, config, seasonEpisodes: seasonEpisodes, series: series)
    }

    private static func failureText(_ indexer: UsenetIndexer, _ error: Error) -> String {
        if let cooldown = error as? IndexerCooldownError {
            let time = DateFormatter.localizedString(from: Date(timeIntervalSince1970: Double(cooldown.until) / 1000),
                                                     dateStyle: .none, timeStyle: .short)
            return L10n.format("fork_usenet_indexer_paused", fallback: "%@: indexer limit reached, paused until %@.", indexer.name, time)
        }
        return L10n.format("fork_usenet_indexer_failed", fallback: "%@: indexer search failed. Check the API URL, key and limits.", indexer.name)
    }

    // MARK: Streams

    static func gb(_ bytes: Int64) -> String { String(format: "%.2f GB", Double(bytes) / 1_073_741_824) }

    /// The stream list entry of a release: an ordinary Stremio Usenet stream (`nzbUrl`, no servers:
    /// the engine uses the servers of Settings → Usenet, in priority order).
    static func stream(for release: BuiltInUsenetRelease, config: BuiltInUsenetConfiguration, series: Bool,
                       request: UsenetSearchRequest, seasonEpisodes: [Int: Int]?) -> NuvioStream? {
        let pack = series && !release.packSeasons.isEmpty
        let episodeShare = pack ? release.episodeSize(seasonEpisodes) : release.size
        let share = pack && episodeShare != release.size ? episodeShare : nil
        let oneSeason = release.packSeasons.count == 1
        var sizeLabel: String?
        if release.size > 0 {
            if !pack { sizeLabel = gb(release.size) }
            else if let share, oneSeason { sizeLabel = "\(gb(release.size)) whole season (~\(gb(share)) per episode)" }
            else if let share { sizeLabel = "\(gb(release.size)) whole pack (~\(gb(share)) per episode)" }
            else if oneSeason { sizeLabel = "\(gb(release.size)) (whole season)" }
            else { sizeLabel = "\(gb(release.size)) (whole pack)" }
        }
        let age = release.publishedAt > 0 ? "\(max(0, (BuiltInClock.nowMs() - release.publishedAt) / 86_400_000))d" : nil
        let facts = release.rankingFacts
        let pixels = facts.resolution > 0 ? facts.resolution : release.resolution
        let resolution = pixels >= 2160 ? "4K" : (pixels > 0 ? "\(pixels)p" : nil)
        let video = [resolution, release.labels.service, UsenetReleaseLabels.quality(facts.quality)].compactMap { $0 }.joined(separator: " ")
        let profile = config.ranking.profile()
        let tier = profile.map { $0.tierOf(facts) }.flatMap { $0 >= 0 ? "T\($0 + 1)" : nil }
        let name = [video.isEmpty ? nil : video, UsenetReleaseLabels.visual(facts.visual), UsenetReleaseLabels.codec(facts.codec), tier]
            .compactMap { $0 }.joined(separator: " • ")
        let badges = [pack ? "SEASON PACK" : nil, release.blurayLabel].compactMap { $0 }
        let details = [badges.isEmpty ? nil : badges.joined(separator: " • "), release.labels.audio,
                       UsenetReleaseLabels.languages(release.labels.languages), sizeLabel, age,
                       release.indexerName.isEmpty ? nil : release.indexerName,
                       config.showReleaseNames ? nil : release.labels.group].compactMap { $0 }.joined(separator: " • ")
        var object: [String: Any] = [
            "name": name.isEmpty ? "Usenet" : name,
            "description": [config.showReleaseNames ? release.title : nil, details.isEmpty ? nil : details]
                .compactMap { $0 }.joined(separator: "\n"),
            "nzbUrl": release.nzbUrl,
        ]
        var hints: [String: Any] = [:]
        let hintSize = share ?? release.size
        if hintSize > 0 { hints["videoSize"] = hintSize }
        if let binge = bingeGroup(release.title, series: series) { hints["bingeGroup"] = binge }
        if !release.title.isEmpty { hints["filename"] = release.title }
        if !hints.isEmpty { object["behaviorHints"] = hints }
        // A pack plays the searched episode's file.
        if pack, let season = request.season, let episode = request.episode {
            object["fileMustInclude"] = [episodePattern(season: season, episode: episode)]
        }
        let dto = (try? JSONSerialization.data(withJSONObject: object))
            .flatMap { try? JSONDecoder().decode(StreamAddonStreamDTO.self, from: $0) }
        return dto?.toNuvioStream(addonName: groupName)
    }

    /// S01E05, 1x05 or S01 - E05 in a file name, not S01E050 or S11E05.
    static func episodePattern(season: Int, episode: Int) -> String {
        "(?<![0-9a-z])s0*\(season)[ ._-]*e0*\(episode)(?![0-9])|(?<![0-9])0*\(season)x0*\(episode)(?![0-9])"
    }

    /// One upload's episodes share a binge group; a season pack is its own group, and so is a movie's release.
    static func bingeGroup(_ title: String?, series: Bool = true) -> String? {
        guard let name = title?.trimmingCharacters(in: .whitespaces).lowercased(), !name.isEmpty else { return nil }
        if !series { return "\(groupName)|\(name)" }
        if let upload = NewznabProtocol.episodeTemplate(name)?.0 { return "\(groupName)|\(upload)" }
        return NewznabProtocol.packSeasons(name).isEmpty ? nil : "\(groupName)|\(name)"
    }

    private actor Collector {
        var releases: [BuiltInUsenetRelease] = []
        var failures: [String] = []
        var facts: BuiltInUsenetMetadata?

        func add(_ found: [BuiltInUsenetRelease]) {
            var seen = Set(releases.map(\.nzbUrl))
            releases += found.filter { seen.insert($0.nzbUrl).inserted }
        }

        func fail(_ text: String) { failures.append(text) }

        func setFacts(_ value: BuiltInUsenetMetadata?) { facts = value }
    }
}
