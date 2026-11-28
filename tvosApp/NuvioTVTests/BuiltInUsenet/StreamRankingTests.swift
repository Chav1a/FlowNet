import Foundation
import XCTest
@testable import NuvioTV

// Fork (Chav1a/NuvioTVOS): cases ported from official NuvioTV's StreamRankingEngineTest.kt, plus
// the JSON exchange with Android TV.
final class StreamRankingTests: XCTestCase {
    private func candidate(_ title: String, _ sizeGb: Double? = nil, reliability: Int = 1) -> StreamRankingCandidate<String> {
        var facts = StreamRankingFacts.parse(title)
        facts.sizeBytes = sizeGb.map { Int64($0 * StreamRankingEngine.gib) }
        return StreamRankingCandidate(value: title, facts: facts, key: title, reliability: reliability)
    }

    private func sorted(_ preset: StreamRankingPreset, _ values: StreamRankingCandidate<String>...) throws -> [String] {
        try StreamRankingEngine(profile: StreamRankingPresets.profile(preset)).rank(values).map(\.candidate.value)
    }

    func testEveryPresetIsValidAndSurvivesJSONRoundtrip() throws {
        for preset in [StreamRankingPreset.BALANCED, .BEST_QUALITY, .SMALLER_FILES, .HD_SDR] {
            let profile = StreamRankingPresets.profile(preset)
            XCTAssertNoThrow(try profile.validate(), "\(preset)")
            let settings = StreamRankingSettings(preset: preset, custom: profile)
            let decoded = try JSONDecoder().decode(StreamRankingSettings.self, from: JSONEncoder().encode(settings))
            XCTAssertEqual(decoded, settings)
        }
        XCTAssertNil(StreamRankingSettings().profile())
        XCTAssertThrowsError(try StreamRankingSettings(preset: .CUSTOM).validate())
    }

    func testReleaseFactsRecognizeSourceCodecGroupHDRAudioAndLanguage() {
        let facts = StreamRankingFacts.parse("Film.2025.2160p.UHD.BluRay.REMUX.HEVC.DV.HDR10+.TrueHD.Atmos.English-FraMeSToR.mkv")
        XCTAssertEqual(facts.resolution, 2160)
        XCTAssertEqual(facts.quality, .REMUX)
        XCTAssertEqual(facts.codec, "HEVC")
        XCTAssertEqual(facts.group, "FraMeSToR")
        XCTAssertTrue(facts.visual.isSuperset(of: ["HDR_DV", "HDR10_PLUS"]))
        XCTAssertFalse(facts.visual.contains("DV_ONLY"))
        XCTAssertTrue(facts.audio.isSuperset(of: ["TRUEHD", "ATMOS"]))
        XCTAssertEqual(facts.languages, ["en"])
        XCTAssertEqual(StreamRankingFacts.parse("Film.1080p.BluRay.x264-D-Z0N3").group, "D-Z0N3")
        XCTAssertEqual(StreamRankingFacts.parse("[SubsPlease] Show - 01 (1080p) [AABB1122]").group, "SubsPlease")
        XCTAssertEqual(StreamRankingFacts.parse("Film.WEB-DL-NTb").group, "NTb")
        XCTAssertTrue(StreamRankingFacts.parse("Film.2160p.WEB-DL.DV-FLUX").visual.contains("DV_ONLY"))
        XCTAssertEqual(StreamRankingFacts.parse("obfuscated.release").quality, .UNKNOWN)
    }

    func testBestQualityPrefers1080pRemuxAbove4KWebAnd4KRemuxAboveBoth() throws {
        let web = candidate("Film.2160p.WEB-DL-FLUX", 15)
        let fhd = candidate("Film.1080p.BluRay.REMUX-CiNEPHiLES", 25)
        let uhd = candidate("Film.2160p.BluRay.REMUX-FraMeSToR", 70)
        XCTAssertEqual(try sorted(.BEST_QUALITY, web, fhd, uhd), [uhd.value, fhd.value, web.value])
    }

    func testBalancedSizePreferencesKeepLargeAlternativesBelow() throws {
        let large = candidate("Film.2160p.BluRay.REMUX-FraMeSToR", 70)
        let web = candidate("Film.2160p.WEB-DL-FLUX", 15)
        let unknown = candidate("Unlabelled release")
        let ranked = try sorted(.BALANCED, large, unknown, web)
        XCTAssertEqual(ranked.first, web.value)
        XCTAssertTrue(ranked.contains(large.value))
        XCTAssertTrue(ranked.contains(unknown.value))
    }

    func testKnownFailuresStayLastEvenWithHugeScoresAndVarietyLimits() throws {
        let a = candidate("Film.1080p.WEB-DL-A")
        let b = candidate("Film.1080p.WEB-DL-B")
        let failed = candidate("Film.2160p.BluRay.REMUX-Preferred", reliability: 2)
        let profile = StreamRankingProfile(topPerBucket: 1, rules: [StreamRankingRule("boost", score: 10000,
                                                                                       conditions: [StreamRankingCondition(.GROUP, .IS, "Preferred")])])
        let results = try StreamRankingEngine(profile: profile).rank([failed, b, a])
        XCTAssertEqual(results.last?.candidate.value, failed.value)
        XCTAssertEqual(results.count, 3)
        XCTAssertEqual(results.first { $0.candidate.value == b.value }?.overflow, true)
    }

    func testPresetsRetainScarceCompressedReleasesButPreferAlternativesWhenEnoughRemain() throws {
        let compressed = candidate("Film.1080p.WEB-DL-YTS")
        let alternatives = (1...5).map { candidate("Film.\($0).1080p.WEB-DL-NTb") }
        let engine = try StreamRankingEngine(profile: StreamRankingPresets.profile(.BEST_QUALITY))
        XCTAssertEqual(engine.rank(Array(alternatives.prefix(4)) + [compressed]).last?.candidate.value, compressed.value)
        XCTAssertFalse(engine.rank(alternatives + [compressed]).contains { $0.candidate.value == compressed.value })
    }

    func testUnsafeRegexAndUnsupportedOperatorsAreRejected() {
        for regex in ["(?<=x)y", "(x)\\1", "[", "(a+)+b", "(?:a*)*"] {
            let profile = StreamRankingProfile(rules: [StreamRankingRule(conditions: [StreamRankingCondition(.TITLE, .MATCHES, regex)])])
            XCTAssertThrowsError(try profile.validate(), regex)
        }
        XCTAssertNoThrow(try StreamRankingCondition(.TITLE, .MATCHES, "(?:^|[ ._-])(?:repack[0-9]*|proper[0-9]*)(?:$|[ ._-])").validate())
        XCTAssertThrowsError(try StreamRankingCondition(.SIZE_GB, .AT_LEAST, "NaN").validate())
        XCTAssertThrowsError(try StreamRankingCondition(.TITLE, .AT_LEAST, "3").validate())
        XCTAssertThrowsError(try StreamRankingProfile(sort: [StreamRankingSort(.SIZE), StreamRankingSort(.SIZE)]).validate())
        XCTAssertThrowsError(try StreamRankingProfile(rules: Array(repeating: StreamRankingRule(), count: 81)).validate())
    }

    func testQuickLanguagePreferenceLeadsTheSort() throws {
        let settings = StreamRankingSettings(preset: .BALANCED, preferredLanguage: "de")
        let profile = try XCTUnwrap(settings.profile())
        XCTAssertEqual(profile.preferredLanguages, ["de"])
        XCTAssertEqual(profile.sort.first?.key, .LANGUAGE)
        let german = candidate("Film.2020.German.1080p.WEB-DL-GRP", 5)
        let english = candidate("Film.2020.1080p.BluRay.REMUX-FraMeSToR", 25)
        XCTAssertEqual(try StreamRankingEngine(profile: profile).rank([english, german]).first?.candidate.value, german.value)
    }

    /// A profile as official NuvioTV exports it: kotlinx.serialization leaves out default values.
    func testImportsAnAndroidExportWithOmittedDefaults() throws {
        let json = """
        {"format":"nuvio.stream-ranking","version":1,"profile":{"name":"Living room",
         "tiers":[{"name":"4K remux","resolutions":[2160],"qualities":["REMUX"]},{"name":"Any 1080p","resolutions":[1080]}],
         "sort":[{"key":"TIER"},{"key":"SIZE","descending":false}],
         "preferredLanguages":["en","nl"],"topPerBucket":0,
         "rules":[{"name":"No CAM","action":"EXCLUDE","conditions":[{"field":"QUALITY","value":"CAM"}]},
                  {"name":"FLUX","score":250,"conditions":[{"field":"GROUP","operator":"IS","value":"FLUX"}]}]}}
        """
        let profile = try StreamRankingExchange.importProfile(Data(json.utf8))
        XCTAssertEqual(profile.name, "Living room")
        XCTAssertEqual(profile.version, 1)
        XCTAssertEqual(profile.tiers[1].qualities, [])
        XCTAssertEqual(profile.sort, [StreamRankingSort(.TIER), StreamRankingSort(.SIZE, descending: false)])
        XCTAssertEqual(profile.preferredMovieSizeGb, 0)
        XCTAssertEqual(profile.rules[0].action, .EXCLUDE)
        XCTAssertEqual(profile.rules[0].conditions[0].operator, .CONTAINS)
        XCTAssertEqual(profile.rules[0].score, 100)
        XCTAssertTrue(profile.rules[1].enabled)
        // Export is read back the same, and keeps official NuvioTV's envelope.
        let exported = try StreamRankingExchange.export(profile)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: exported) as? [String: Any])
        XCTAssertEqual(object["format"] as? String, "nuvio.stream-ranking")
        XCTAssertEqual(object["version"] as? Int, 1)
        XCTAssertEqual(try StreamRankingExchange.importProfile(exported), profile)
        XCTAssertThrowsError(try StreamRankingExchange.importProfile(Data(#"{"format":"other","version":1,"profile":{}}"#.utf8)))
    }

    func testRankedArrangeUsesTheProfileAndTheResultLimit() {
        var config = BuiltInUsenetConfiguration()
        config.indexers = [UsenetIndexer(id: "i", name: "I", apiUrl: "https://i.test")]
        config.ranking = StreamRankingSettings(preset: .BEST_QUALITY)
        config.maxResults = 2
        let releases = [
            BuiltInUsenetRelease(title: "Film.2020.2160p.WEB-DL-FLUX", nzbUrl: "a", size: 15_000_000_000, indexerId: "i"),
            BuiltInUsenetRelease(title: "Film.2020.2160p.BluRay.REMUX-FraMeSToR", nzbUrl: "b", size: 70_000_000_000, indexerId: "i"),
            BuiltInUsenetRelease(title: "Film.2020.1080p.BluRay.REMUX-CiNEPHiLES", nzbUrl: "c", size: 25_000_000_000, indexerId: "i"),
        ]
        XCTAssertEqual(NewznabProtocol.arrange(releases, config, series: false).map(\.nzbUrl), ["b", "c"])
    }
}
