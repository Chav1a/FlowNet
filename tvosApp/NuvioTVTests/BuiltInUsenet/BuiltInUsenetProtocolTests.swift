import Foundation
import XCTest
@testable import NuvioTV

// Fork (Chav1a/NuvioTVOS): cases ported from official NuvioTV's NewznabProtocolTest.kt, so the
// Swift port is held to Android TV's results.
final class BuiltInUsenetProtocolTests: XCTestCase {
    private let indexer = UsenetIndexer(id: "i", name: "Indexer", apiUrl: "https://indexer.test", apiKey: "secret", apiPath: "/api")

    private func release(_ title: String, _ url: String = "url", size: Int64 = 0, indexerId: String = "i",
                         passworded: Bool = false) -> BuiltInUsenetRelease {
        BuiltInUsenetRelease(title: title, nzbUrl: url, size: size, indexerId: indexerId, passworded: passworded)
    }

    private func query(_ url: URL, _ name: String) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }

    func testSeasonPacksAreToldFromEpisodes() {
        XCTAssertEqual(NewznabProtocol.packSeasons("Slow.Horses.S01.1080p.ATVP.WEB-DL-NTb"), [1])
        XCTAssertEqual(NewznabProtocol.packSeasons("Show Season 2 Complete 2160p"), [2])
        XCTAssertEqual(NewznabProtocol.packSeasons("Show.S01-S03.1080p"), [1, 2, 3])
        XCTAssertEqual(NewznabProtocol.packSeasons("Show.S01-03.1080p"), [1, 2, 3])
        XCTAssertEqual(NewznabProtocol.packSeasons("Show Season 1-3 1080p"), [1, 2, 3])
        XCTAssertEqual(NewznabProtocol.packSeasons("Show.S01.S03.1080p"), [1, 3])
        XCTAssertEqual(NewznabProtocol.packSeasons("Show.S02-720p"), [2])
        XCTAssertTrue(NewznabProtocol.packSeasons("Slow.Horses.S01E03.1080p").isEmpty)
        XCTAssertTrue(NewznabProtocol.packSeasons("Show.1x03.720p").isEmpty)
        XCTAssertTrue(NewznabProtocol.packSeasons("Movie.2020.2160p").isEmpty)
    }

    func testTvSearchesUseTvdbWhenImdbIsUnsupportedAndSeasonSearchesDropOnlyTheEpisode() throws {
        let caps = NewznabCapabilities(tvParams: ["q", "tvdbid", "season", "ep"])
        let episode = UsenetSearchRequest(imdbId: "tt1", tvdbId: "121361", season: 1, episode: 2, series: true)
        let url = try XCTUnwrap(NewznabProtocol.searchURL(indexer, episode, caps))
        XCTAssertEqual(query(url, "tvdbid"), "121361")
        XCTAssertNil(query(url, "imdbid"))
        XCTAssertEqual(query(url, "t"), "tvsearch")
        XCTAssertEqual(query(url, "apikey"), "secret")
        XCTAssertEqual(url.path, "/api")
        let season = try XCTUnwrap(NewznabProtocol.searchURL(indexer, episode, caps, wholeSeason: true))
        XCTAssertEqual(query(season, "tvdbid"), "121361")
        XCTAssertEqual(query(season, "season"), "1")
        XCTAssertNil(query(season, "ep"))
        var text = episode
        text.tvdbId = nil
        text.title = "A Show"
        XCTAssertNil(NewznabProtocol.searchURL(indexer, text, caps, wholeSeason: true))
        XCTAssertNil(NewznabProtocol.searchURL(indexer, UsenetSearchRequest(imdbId: "tt1"), NewznabCapabilities(), wholeSeason: true))
        XCTAssertNil(NewznabProtocol.searchURL(indexer, UsenetSearchRequest(tvdbId: "1"), NewznabCapabilities(movieParams: ["tvdbid"])))
        let obfuscated = release("a8f3k2b9")
        XCTAssertTrue(NewznabProtocol.matches(obfuscated, episode, idSearch: true))
        XCTAssertFalse(NewznabProtocol.matches(obfuscated, episode, idSearch: true, requireNumbering: true))
    }

    func testImdbSearchStripsThePrefix() throws {
        let url = try XCTUnwrap(NewznabProtocol.searchURL(indexer, UsenetSearchRequest(imdbId: "tt0133093"), NewznabCapabilities()))
        XCTAssertEqual(query(url, "imdbid"), "0133093")
        XCTAssertEqual(query(url, "t"), "movie")
        XCTAssertEqual(query(url, "cat"), "2000")
    }

    func testCapabilitiesSelectTmdbSearchesAndRespectDisabledSearchTypes() throws {
        let caps = try NewznabProtocol.capabilities(#"<caps><limits max="50"/><searching><movie-search available="yes" supportedParams="q,tmdbid,year"/><tv-search available="no"/><search available="yes"/></searching></caps>"#)
        XCTAssertEqual(caps.limit, 50)
        XCTAssertEqual(caps.movieParams, ["q", "tmdbid", "year"])
        XCTAssertTrue(caps.tvParams.isEmpty)
        let url = try XCTUnwrap(NewznabProtocol.searchURL(indexer, UsenetSearchRequest(imdbId: "tt1", tmdbId: "20"), caps))
        XCTAssertEqual(query(url, "tmdbid"), "20")
        XCTAssertNil(query(url, "imdbid"))
    }

    func testNamespacedRssYieldsPlayableReleases() throws {
        let page = try NewznabProtocol.releases("""
            <rss xmlns:newznab="http://www.newznab.com/DTD/2010/feeds/attributes/"><channel>
            <newznab:response offset="0" total="8"/>
            <item><title>Movie.2020.2160p</title><pubDate>Fri, 09 Oct 2026 12:00:00 +0000</pubDate>
            <enclosure type="application/x-nzb" url="/get?id=1&amp;apikey=secret" length="1000"/>
            <newznab:attr name="size" value="2000"/><newznab:attr name="password" value="1"/></item>
            <item><title>Not.An.Nzb</title><enclosure type="video/mp4" url="/x.mp4"/></item>
            </channel></rss>
            """, indexer: indexer)
        XCTAssertEqual(page.releases.count, 1)
        let release = try XCTUnwrap(page.releases.first)
        XCTAssertEqual(page.total, 8)
        XCTAssertEqual(page.items, 2)
        XCTAssertEqual(release.size, 2000)
        XCTAssertEqual(release.resolution, 2160)
        XCTAssertTrue(release.passworded)
        XCTAssertGreaterThan(release.publishedAt, 0)
        XCTAssertEqual(release.nzbUrl, "https://indexer.test/get?id=1&apikey=secret")
    }

    func testEntityDeclarationsAndErrorsAreRejected() {
        XCTAssertThrowsError(try NewznabProtocol.releases(#"<!DOCTYPE x [<!ENTITY e SYSTEM "file:///etc/passwd">]><rss>&e;</rss>"#, indexer: indexer))
        XCTAssertThrowsError(try NewznabProtocol.capabilities(#"<error code="100" description="Incorrect user credentials"/>"#)) {
            XCTAssertTrue($0 is NewznabAuthError)
        }
        XCTAssertThrowsError(try NewznabProtocol.capabilities(#"<error code="429" description="Request limit reached"/>"#)) {
            XCTAssertTrue($0 is NewznabQuotaError)
        }
        XCTAssertNoThrow(try NewznabProtocol.requireSearchAnswer(#"<error code="201" description="Incorrect parameter"/>"#))
        XCTAssertThrowsError(try NewznabProtocol.requireSearchAnswer("<html><body>Login</body></html>"))
    }

    func testTextFallbackRejectsWrongTitleYearAndEpisodeButAllowsSeasonPacks() {
        let movie = UsenetSearchRequest(title: "The Movie", year: 2020)
        XCTAssertTrue(NewznabProtocol.matches(release("The.Movie.2020.1080p"), movie, idSearch: false))
        XCTAssertTrue(NewznabProtocol.matches(release("The.Movie.2021.1080p"), movie, idSearch: false))
        XCTAssertFalse(NewznabProtocol.matches(release("The.Movie.2022.1080p"), movie, idSearch: false))
        XCTAssertFalse(NewznabProtocol.matches(release("Another.Movie.2020.1080p"), movie, idSearch: false))
        XCTAssertTrue(NewznabProtocol.matches(release("The.Movie.(2020).1080p"), movie, idSearch: false))
        let sequel = UsenetSearchRequest(title: "Blade Runner 2049", year: 2017)
        XCTAssertTrue(NewznabProtocol.matches(release("Blade.Runner.2049.2017.2160p"), sequel, idSearch: false))
        XCTAssertTrue(NewznabProtocol.matches(release("Blade.Runner.2049.1080p"), sequel, idSearch: false))
        XCTAssertFalse(NewznabProtocol.matches(release("Blade.Runner.2049.2019.1080p"), sequel, idSearch: false))
        XCTAssertTrue(NewznabProtocol.matches(release("1917.2019.1080p"), UsenetSearchRequest(title: "1917", year: 2019), idSearch: false))
        let series = UsenetSearchRequest(title: "A Show", season: 1, episode: 5, series: true)
        XCTAssertFalse(NewznabProtocol.matches(release("A.Show.S01E04.1080p"), series, idSearch: true))
        XCTAssertFalse(NewznabProtocol.matches(release("A.Show.1x04.1080p"), series, idSearch: true))
        XCTAssertTrue(NewznabProtocol.matches(release("A.Show.S01E01-E10"), series, idSearch: false))
        func episode(_ title: String, _ number: Int) -> Bool {
            var request = series
            request.episode = number
            return NewznabProtocol.matches(release(title), request, idSearch: true)
        }
        XCTAssertTrue(episode("A.Show.S01E01-05.1080p", 3))
        XCTAssertTrue(episode("A.Show.S01E04E05E06.1080p", 6))
        XCTAssertTrue(episode("A.Show.S01E04E05E06.1080p", 5))
        XCTAssertFalse(episode("A.Show.S01E04E06.1080p", 5))
        XCTAssertTrue(episode("A.Show.S01E04E06.1080p", 6))
        XCTAssertTrue(episode("A.Show.S01E01E02-E04.1080p", 3))
        XCTAssertTrue(episode("A.Show.1x04-06.1080p", 5))
        XCTAssertFalse(episode("A.Show.S01E04-1080p", 5))
        XCTAssertTrue(NewznabProtocol.matches(release("A.Show.S01.Complete"), series, idSearch: false))
        XCTAssertFalse(NewznabProtocol.matches(release("A.Show.S02.Complete"), series, idSearch: true))
    }

    func testEpisodeNamesThatTellTheTimeNumberNoOtherEpisode() {
        func names(_ title: String, _ episode: Int) -> Bool {
            NewznabProtocol.matches(release(title), UsenetSearchRequest(imdbId: "tt1", season: 1, episode: episode, series: true), idSearch: true)
        }
        let e02 = "The.Pitt.2025-S01E02-8-00.A.M.WEB-DL-2160p.DV.HDR10.EAC3.Atmos5.1.EN+FR.x265.-FRESH"
        let e08 = "The.Pitt.2025-S01E08-2-00.P.M.WEB-DL-2160p.DV.HDR10.EAC3.Atmos5.1.EN+FR.x265.-FRESH"
        XCTAssertTrue(names(e02, 2))
        XCTAssertFalse(names(e02, 5))
        XCTAssertTrue(names(e08, 8))
        XCTAssertFalse(names(e08, 2))
        let e04 = "The.Pitt.2025-S01E04-10-00.A.M.WEB-DL-2160p.DV.HDR10.EAC3.Atmos5.1.EN+FR.x265.-FRESH"
        XCTAssertTrue(names(e04, 4))
        XCTAssertFalse(names(e04, 5))
        XCTAssertFalse(names(e04, 10))
        XCTAssertTrue(names("Show.S01E01-03.1080p", 2))
        XCTAssertTrue(names("Show.S01E01-E03.1080p", 2))
        XCTAssertTrue(names("Show.S01E9-10.1080p", 10))
        XCTAssertTrue(names("Show.S01E01E02.1080p", 2))
        XCTAssertFalse(names("Show.S01E01E03.1080p", 2))
        XCTAssertEqual(NewznabProtocol.episodeTemplate(e02.lowercased())?.0, NewznabProtocol.episodeTemplate(e08.lowercased())?.0)
        XCTAssertEqual(NewznabProtocol.episodeTemplate(e08)?.1, 8)
    }

    func testTitlesMatchReleaseSpellingsWithoutAccentsApostrophesOrAmpersands() {
        func matches(_ title: String, _ name: String, _ year: Int? = nil) -> Bool {
            NewznabProtocol.matches(release(name), UsenetSearchRequest(title: title, year: year), idSearch: false)
        }
        XCTAssertTrue(matches("Amélie", "Amelie.2001.1080p", 2001))
        XCTAssertTrue(matches("Der König der Löwen", "Der.Koenig.der.Loewen.2019.German.1080p", 2019))
        XCTAssertTrue(matches("Der König der Löwen", "Der.Konig.der.Lowen.2019.1080p", 2019))
        XCTAssertTrue(matches("Marvel's The Avengers", "Marvels.The.Avengers.2012.1080p", 2012))
        XCTAssertTrue(matches("Marvel’s The Avengers", "Marvel's.The.Avengers.2012.1080p", 2012))
        XCTAssertTrue(matches("Fast & Furious", "Fast.and.Furious.2009.1080p", 2009))
        XCTAssertTrue(matches("Fast and Furious", "Fast.&.Furious.2009.1080p", 2009))
        XCTAssertTrue(matches("Straße", "Strasse.2020.1080p"))
        XCTAssertFalse(matches("Amélie", "Amelia.2001.1080p", 2001))
    }

    func testRepeatedReleasesKeepTheHighestPriorityCopyThatPassesTheFilters() {
        var low = indexer
        low.id = "low"
        low.priority = 2
        var config = BuiltInUsenetConfiguration()
        config.indexers = [indexer, low]
        let preferred = release("Show.S01E01.1080p-GRP", "https://a/1")
        let repeated = release("show s01e01 1080p grp", "https://b/1", indexerId: "low")
        let other = release("Show.S01E01.720p-GRP", "https://b/2", indexerId: "low")
        XCTAssertEqual(NewznabProtocol.withoutDuplicates([repeated, preferred, other], config).map(\.nzbUrl), [preferred.nzbUrl, other.nzbUrl])
        let hidden = release("Show.S01E01.1080p-GRP", "https://a/1", passworded: true)
        XCTAssertEqual(NewznabProtocol.withoutDuplicates([hidden, repeated, other], config).map(\.nzbUrl), [repeated.nzbUrl, other.nzbUrl])
    }

    func testFiltersAndPlainSortModes() {
        var config = BuiltInUsenetConfiguration()
        config.indexers = [indexer]
        let small = release("Movie.2020.720p.WEB-DL", "https://a/1", size: 1_000_000_000)
        let large = release("Movie.2020.2160p.WEB-DL", "https://a/2", size: 30_000_000_000)
        let cam = release("Movie.2020.HDCAM", "https://a/3", size: 500_000_000)
        let locked = release("Movie.2020.1080p.WEB-DL", "https://a/4", size: 5_000_000_000, passworded: true)
        let all = [small, large, cam, locked]
        XCTAssertEqual(NewznabProtocol.arrange(all, config).map(\.nzbUrl), [large.nzbUrl, small.nzbUrl])
        config.sort = .SMALLEST
        XCTAssertEqual(NewznabProtocol.arrange(all, config).map(\.nzbUrl), [small.nzbUrl, large.nzbUrl])
        config.maxSizeGb = 10
        XCTAssertEqual(NewznabProtocol.arrange(all, config).map(\.nzbUrl), [small.nzbUrl])
        config.maxSizeGb = 0
        config.minResolution = 1080
        XCTAssertEqual(NewznabProtocol.arrange(all, config).map(\.nzbUrl), [large.nzbUrl])
    }

    func testSeasonPackSizePerEpisode() {
        let pack = release("Show.S01.1080p.WEB-DL", size: 10_000)
        XCTAssertEqual(pack.episodeSize([1: 10]), 1_000)
        XCTAssertEqual(pack.episodeSize(nil), 10_000)
        XCTAssertEqual(pack.episodeSize([2: 10]), 10_000)
    }

    func testFullDiscsAreRecognisedAndLabelled() {
        XCTAssertTrue(release("Movie.2020.COMPLETE.UHD.BLURAY-GRP").fullDisc)
        XCTAssertEqual(release("Movie.2020.COMPLETE.UHD.BLURAY-GRP").blurayLabel, "UHD BLU-RAY")
        XCTAssertEqual(release("Movie.2020.1080p.BD50.ISO-GRP").blurayLabel, "BLU-RAY ISO")
        XCTAssertFalse(release("Movie.2020.1080p.BluRay.REMUX.AVC-GRP").fullDisc)
        XCTAssertNil(release("Movie.2020.DVD9-GRP").blurayLabel)
    }

    func testReleaseLabels() {
        let labels = UsenetReleaseLabels.parse("Movie.2024.2160p.AMZN.WEB-DL.DDP5.1.Atmos.DV.HDR10.H.265-FLUX")
        XCTAssertEqual(labels.service, "Prime")
        XCTAssertEqual(labels.audio, "DD+ 5.1 Atmos")
        XCTAssertEqual(labels.group, "FLUX")
        XCTAssertEqual(UsenetReleaseLabels.group("Movie.2024.BDRip.x264-ROEN-xpost"), "ROEN")
        XCTAssertNil(UsenetReleaseLabels.group("Movie.2024.1080p.WEB-DL"))
        XCTAssertEqual(UsenetReleaseLabels.languages(["EN", "DE"]), "EN+DE")
        XCTAssertEqual(UsenetReleaseLabels.languages(["EN", "JA", "DE"]), "EN+JA +1")
    }

    func testIndexerEndpointKeepsPastedEndpointsAndValidates() throws {
        XCTAssertEqual(UsenetIndexer(apiUrl: "https://x.test", apiPath: "/api").endpoint, "https://x.test/api")
        XCTAssertEqual(UsenetIndexer(apiUrl: "https://x.test/api", apiPath: "/api").endpoint, "https://x.test/api")
        XCTAssertEqual(UsenetIndexer(apiUrl: "https://x.test/nzb/api?x=1", apiPath: "").endpoint, "https://x.test/nzb/api?x=1")
        XCTAssertThrowsError(try UsenetIndexer(name: "A", apiUrl: "ftp://x.test").validate())
        XCTAssertThrowsError(try UsenetIndexer(name: "A", apiUrl: "https://user:pw@x.test").validate())
        XCTAssertNoThrow(try UsenetIndexer(name: "A", apiUrl: "https://x.test").validate())
    }

    /// An indexer's own fetch limit: none (the global setting), or 0 (every page) to the maximum.
    func testIndexerFetchLimitIsNoneOrWithinRange() {
        for limit in [nil, 0, 1, BuiltInUsenetConfiguration.maxIndexerResults] {
            XCTAssertNoThrow(try UsenetIndexer(name: "A", apiUrl: "https://x.test", fetchResultsLimit: limit).validate(), "\(String(describing: limit))")
        }
        for limit in [-1, BuiltInUsenetConfiguration.maxIndexerResults + 1] {
            XCTAssertThrowsError(try UsenetIndexer(name: "A", apiUrl: "https://x.test", fetchResultsLimit: limit).validate(), "\(limit)")
        }
    }

    func testPhonePageKeysAreLongRandomAndUnambiguous() throws {
        var keys = Set<String>()
        for _ in 0..<200 {
            let key = try XCTUnwrap(BuiltInUsenetPhonePage.makeKey())
            XCTAssertEqual(key.count, 16)
            XCTAssertTrue(key.allSatisfy { "abcdefghjkmnpqrstuvwxyz23456789".contains($0) })
            keys.insert(key)
        }
        XCTAssertEqual(keys.count, 200)
    }

    func testEpisodeNumbersAndPackFilePattern() {
        XCTAssertEqual(BuiltInUsenetService.episodeNumbers("tt123:1:2").0, 1)
        XCTAssertEqual(BuiltInUsenetService.episodeNumbers("tmdb:10:3:4").1, 4)
        XCTAssertNil(BuiltInUsenetService.episodeNumbers("tmdb:10:3").0)
        let pattern = BuiltInRegex(BuiltInUsenetService.episodePattern(season: 1, episode: 5), caseInsensitive: true)
        XCTAssertTrue(pattern.contains("Show.S01E05.1080p.mkv"))
        XCTAssertTrue(pattern.contains("show - 1x05.mkv"))
        XCTAssertFalse(pattern.contains("Show.S01E50.mkv"))
        XCTAssertFalse(pattern.contains("Show.S11E05.mkv"))
    }
}
