import Foundation

// Fork addition (Chav1a/NuvioTVOS): a Swift port of official NuvioTV's native sorting profiles
// (core/streams/StreamRanking.kt and StreamRankingPresets.kt, NuvioMedia/NuvioTV `dev`).
// The JSON shape and enum names match kotlinx.serialization's, so profiles exported from
// Android TV (`nuvio.stream-ranking`) import here and back. Fields absent from a document take
// their defaults, as kotlinx's do (it omits default values when it encodes).

enum StreamRankingError: LocalizedError, Equatable {
    case invalid(String)
    var errorDescription: String? {
        if case .invalid(let message) = self { return message }
        return nil
    }
}

private func require(_ condition: Bool, _ message: @autoclosure () -> String) throws {
    if !condition { throw StreamRankingError.invalid(message()) }
}

enum StreamRankingKey: String, Codable, CaseIterable, Sendable { case TIER, SCORE, LANGUAGE, RESOLUTION, QUALITY, SIZE, AGE, INDEXER, SIZE_PREFERENCE }
enum StreamReleaseQuality: String, Codable, CaseIterable, Sendable { case REMUX, BLURAY, WEB_DL, WEBRIP, HDTV, DVD, CAM, UNKNOWN }
enum StreamRankingField: String, Codable, CaseIterable, Sendable { case TITLE, GROUP, QUALITY, RESOLUTION, CODEC, VISUAL, AUDIO, LANGUAGE, INDEXER, SIZE_GB, AGE_DAYS, MEDIA_TYPE }
enum StreamRankingOperator: String, Codable, CaseIterable, Sendable { case IS, IS_NOT, CONTAINS, MATCHES, AT_LEAST, AT_MOST }
enum StreamRankingAction: String, Codable, CaseIterable, Sendable { case BOOST, EXCLUDE, REQUIRE }
enum StreamRankingPreset: String, Codable, CaseIterable, Sendable { case ORIGINAL, BALANCED, BEST_QUALITY, SMALLER_FILES, HD_SDR, CUSTOM }

private extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, _ fallback: T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? fallback
    }
}

struct StreamRankingTier: Codable, Hashable, Sendable {
    var name: String
    var resolutions: [Int] = []
    var qualities: [StreamReleaseQuality] = []

    init(name: String, resolutions: [Int] = [], qualities: [StreamReleaseQuality] = []) {
        self.name = name
        self.resolutions = resolutions
        self.qualities = qualities
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        resolutions = try c.value(.resolutions, [])
        qualities = try c.value(.qualities, [])
    }
}

struct StreamRankingSort: Codable, Hashable, Sendable {
    var key: StreamRankingKey
    var descending: Bool = true

    init(_ key: StreamRankingKey, descending: Bool = true) {
        self.key = key
        self.descending = descending
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(StreamRankingKey.self, forKey: .key)
        descending = try c.value(.descending, true)
    }
}

struct StreamRankingCondition: Codable, Hashable, Sendable {
    var field: StreamRankingField = .TITLE
    var `operator`: StreamRankingOperator = .CONTAINS
    var value: String = ""

    init(_ field: StreamRankingField = .TITLE, _ op: StreamRankingOperator = .CONTAINS, _ value: String = "") {
        self.field = field
        self.operator = op
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        field = try c.value(.field, .TITLE)
        `operator` = try c.value(.operator, .CONTAINS)
        value = try c.value(.value, "")
    }

    static let numericFields: Set<StreamRankingField> = [.SIZE_GB, .AGE_DAYS, .RESOLUTION]

    func validate() throws {
        try require(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.count <= 512,
                    "Conditions need a value of at most 512 characters")
        let numeric = Self.numericFields.contains(field)
        try require(numeric ? [.IS, .IS_NOT, .AT_LEAST, .AT_MOST].contains(`operator`)
                            : ![.AT_LEAST, .AT_MOST].contains(`operator`), "Operator is not supported for this field")
        if numeric {
            try require(Double(value).map { $0.isFinite && $0 >= 0 } == true, "Enter a positive number or zero")
        }
        if `operator` == .MATCHES {
            try require(value.count <= 256, "Regex patterns may contain at most 256 characters")
            try require(Self.isPortablePattern(value), "Invalid regex. Use regular expressions without lookaround or backreferences")
        }
    }

    /// Android compiles rule patterns with RE2J, which has no lookaround or backreferences. The same
    /// limits apply here, so a profile that validates on one device validates on the other.
    static func isPortablePattern(_ pattern: String) -> Bool {
        let unsupported = BuiltInRegex(#"\(\?<?[=!]|\\[1-9]|\\k<"#)
        return !unsupported.contains(pattern) && !hasNestedQuantifier(pattern)
            && BuiltInRegex(compiling: pattern, caseInsensitive: true) != nil
    }

    /// RE2J matches in linear time; ICU backtracks, so `(a+)+b` on a long title could stall the app.
    /// A quantified group that holds a quantifier is refused here (the one difference from Android).
    static func hasNestedQuantifier(_ pattern: String) -> Bool {
        let chars = Array(pattern)
        var stack: [Bool] = []
        var current = false
        var inClass = false
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\" { i += 2; continue }
            if inClass {
                if c == "]" { inClass = false }
                i += 1
                continue
            }
            switch c {
            case "[": inClass = true
            case "(":
                stack.append(current)
                current = false
            case ")":
                let inner = current
                current = stack.popLast() ?? false
                let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
                let quantified = next == "+" || next == "*" || next == "{"
                if quantified && inner { return true }
                if inner || quantified { current = true }
            case "+", "*", "{": current = true
            default: break
            }
            i += 1
        }
        return false
    }
}

struct StreamRankingRule: Codable, Hashable, Sendable {
    var name: String = "New rule"
    var enabled: Bool = true
    var action: StreamRankingAction = .BOOST
    var score: Int = 100
    var matchAny: Bool = false
    var conditions: [StreamRankingCondition] = []
    /// Filters are only applied if this many candidates would remain; 0 means a strict filter.
    var minimumRemaining: Int = 0

    init(_ name: String = "New rule", enabled: Bool = true, action: StreamRankingAction = .BOOST, score: Int = 100,
         matchAny: Bool = false, minimumRemaining: Int = 0, conditions: [StreamRankingCondition] = []) {
        self.name = name
        self.enabled = enabled
        self.action = action
        self.score = score
        self.matchAny = matchAny
        self.conditions = conditions
        self.minimumRemaining = minimumRemaining
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.value(.name, "New rule")
        enabled = try c.value(.enabled, true)
        action = try c.value(.action, .BOOST)
        score = try c.value(.score, 100)
        matchAny = try c.value(.matchAny, false)
        conditions = try c.value(.conditions, [])
        minimumRemaining = try c.value(.minimumRemaining, 0)
    }

    func validate() throws {
        try require(!name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.count <= 80,
                    "Each rule needs a name of at most 80 characters")
        try require((-10000...10000).contains(score), "Rule scores must be between -10000 and 10000")
        try require((1...8).contains(conditions.count), "Each rule needs 1–8 conditions")
        try require((0...200).contains(minimumRemaining), "Minimum remaining results must be between 0 and 200")
        for condition in conditions { try condition.validate() }
    }
}

/// A versioned native profile. It contains data, never executable scripts or remote dependencies.
struct StreamRankingProfile: Codable, Hashable, Sendable {
    static let defaultSort: [StreamRankingSort] = [
        StreamRankingSort(.SIZE_PREFERENCE), StreamRankingSort(.TIER), StreamRankingSort(.SCORE),
        StreamRankingSort(.LANGUAGE), StreamRankingSort(.SIZE, descending: false),
    ]

    var version: Int = 1
    var name: String = "My profile"
    var tiers: [StreamRankingTier] = []
    var sort: [StreamRankingSort] = Self.defaultSort
    var preferredLanguages: [String] = []
    var preferredMovieSizeGb: Double = 0
    var preferredEpisodeSizeGb: Double = 0
    /// Soft diversity limit: extra releases follow the first N from each resolution/quality bucket.
    var topPerBucket: Int = 3
    var rules: [StreamRankingRule] = []

    init(version: Int = 1, name: String = "My profile", tiers: [StreamRankingTier] = [],
         sort: [StreamRankingSort] = StreamRankingProfile.defaultSort, preferredLanguages: [String] = [],
         preferredMovieSizeGb: Double = 0, preferredEpisodeSizeGb: Double = 0, topPerBucket: Int = 3,
         rules: [StreamRankingRule] = []) {
        self.version = version
        self.name = name
        self.tiers = tiers
        self.sort = sort
        self.preferredLanguages = preferredLanguages
        self.preferredMovieSizeGb = preferredMovieSizeGb
        self.preferredEpisodeSizeGb = preferredEpisodeSizeGb
        self.topPerBucket = topPerBucket
        self.rules = rules
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.value(.version, 1)
        name = try c.value(.name, "My profile")
        tiers = try c.value(.tiers, [])
        sort = try c.value(.sort, Self.defaultSort)
        preferredLanguages = try c.value(.preferredLanguages, [])
        preferredMovieSizeGb = try c.value(.preferredMovieSizeGb, 0)
        preferredEpisodeSizeGb = try c.value(.preferredEpisodeSizeGb, 0)
        topPerBucket = try c.value(.topPerBucket, 3)
        rules = try c.value(.rules, [])
    }

    /// The first tier [facts] belong to, by position; -1 when none.
    func tierOf(_ facts: StreamRankingFacts) -> Int {
        tiers.firstIndex {
            ($0.resolutions.isEmpty || $0.resolutions.contains(facts.resolution)) &&
                ($0.qualities.isEmpty || $0.qualities.contains(facts.quality))
        } ?? -1
    }

    func validate() throws {
        try require(version == 1, "Unsupported profile version")
        try require(!name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.count <= 80,
                    "Profile name must contain 1–80 characters")
        try require(tiers.count <= 24, "Use at most 24 quality tiers")
        let allowed: Set<Int> = [0, 360, 480, 576, 720, 1080, 1440, 2160]
        for tier in tiers {
            try require(!tier.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && tier.name.count <= 80,
                        "Each tier needs a short name")
            try require(tier.resolutions.count <= 10 && tier.resolutions.allSatisfy(allowed.contains), "Invalid tier resolution")
            try require(Set(tier.qualities).count == tier.qualities.count, "A quality appears twice in a tier")
        }
        try require(!sort.isEmpty && sort.count <= StreamRankingKey.allCases.count && Set(sort.map(\.key)).count == sort.count,
                    "Choose distinct sorting priorities")
        let language = BuiltInRegex("[a-z]{2,8}")
        try require(preferredLanguages.count <= 24 && preferredLanguages.allSatisfy(language.matchesWhole),
                    "Languages must use lowercase codes such as en, ja or multi")
        try require(preferredMovieSizeGb.isFinite && (0...1000).contains(preferredMovieSizeGb) &&
                        preferredEpisodeSizeGb.isFinite && (0...1000).contains(preferredEpisodeSizeGb),
                    "Preferred sizes must be between 0 and 1000 GB")
        try require((0...20).contains(topPerBucket), "Results per category must be between 0 and 20; 0 disables the limit")
        try require(rules.count <= 80, "Use at most 80 rules")
        for (index, rule) in rules.enumerated() {
            do { try rule.validate() } catch StreamRankingError.invalid(let message) {
                throw StreamRankingError.invalid("Rule \(index + 1) (\(rule.name.prefix(80))): \(message)")
            }
        }
    }
}

struct StreamRankingSettings: Codable, Hashable, Sendable {
    var preset: StreamRankingPreset = .ORIGINAL
    var custom: StreamRankingProfile? = nil
    /// A quick preference for built-in presets; custom profiles keep their own language priorities.
    var preferredLanguage: String = ""

    init(preset: StreamRankingPreset = .ORIGINAL, custom: StreamRankingProfile? = nil, preferredLanguage: String = "") {
        self.preset = preset
        self.custom = custom
        self.preferredLanguage = preferredLanguage
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        preset = try c.value(.preset, .ORIGINAL)
        custom = try c.decodeIfPresent(StreamRankingProfile.self, forKey: .custom)
        preferredLanguage = try c.value(.preferredLanguage, "")
    }

    func validate() throws {
        try custom?.validate()
        try require(preferredLanguage.isEmpty || StreamRankingPresets.languages.contains(preferredLanguage), "Choose a supported language")
        try require(preset != .CUSTOM || custom != nil, "Save a custom profile before selecting it")
    }

    func profile() -> StreamRankingProfile? {
        switch preset {
        case .ORIGINAL: return nil
        case .CUSTOM: return custom
        default:
            var profile = StreamRankingPresets.profile(preset)
            guard !preferredLanguage.isEmpty else { return profile }
            profile.preferredLanguages = [preferredLanguage]
            profile.sort = [StreamRankingSort(.LANGUAGE)] + profile.sort.filter { $0.key != .LANGUAGE }
            return profile
        }
    }
}

/// The `nuvio.stream-ranking` file official NuvioTV's phone editor exports and imports.
enum StreamRankingExchange {
    static let format = "nuvio.stream-ranking"
    static let maxBytes = 60_000

    private struct Envelope: Codable {
        var format: String
        var version: Int
        var profile: StreamRankingProfile
    }

    static func export(_ profile: StreamRankingProfile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(Envelope(format: format, version: 1, profile: profile))
    }

    /// The profile of an exported file, validated. Also accepts a bare profile object.
    static func importProfile(_ data: Data) throws -> StreamRankingProfile {
        guard data.count <= maxBytes else { throw StreamRankingError.invalid("The sorting profile file is too large") }
        let decoder = JSONDecoder()
        let profile: StreamRankingProfile
        if let envelope = try? decoder.decode(Envelope.self, from: data) {
            guard envelope.format == format, envelope.version == 1 else {
                throw StreamRankingError.invalid("This is not a Nuvio sorting profile")
            }
            profile = envelope.profile
        } else if let bare = try? decoder.decode(StreamRankingProfile.self, from: data),
                  (try? JSONSerialization.jsonObject(with: data)) is [String: Any] {
            profile = bare
        } else {
            throw StreamRankingError.invalid("This is not a Nuvio sorting profile")
        }
        try profile.validate()
        return profile
    }
}

/// Facts are independent of preferences and parsed once for each incoming release.
struct StreamRankingFacts: Hashable, Sendable {
    var title: String
    var resolution: Int
    var quality: StreamReleaseQuality
    var codec: String
    var visual: Set<String>
    var audio: Set<String>
    var knownLanguages: Set<String>? = nil
    var group: String
    var sizeBytes: Int64? = nil
    var publishedAt: Int64? = nil
    var indexer: String = ""
    var mediaType: String = "movie"

    var languages: Set<String> { knownLanguages ?? StreamReleaseParser.languages(title) }

    static func parse(_ title: String) -> StreamRankingFacts { StreamReleaseParser.parse(title) }
    /// The languages [text] names, as codes such as en, ja or multi.
    static func languagesOf(_ text: String) -> Set<String> { StreamReleaseParser.languages(text) }
}

private enum StreamReleaseParser {
    static func pattern(_ value: String) -> BuiltInRegex { BuiltInRegex(value, caseInsensitive: true) }
    static func token(_ value: String) -> BuiltInRegex { pattern("(?:^|[^a-z0-9])(?:\(value))(?:\\z|[^a-z0-9])") }
    static let resolution = pattern("(?:^|[^0-9])(2160|1440|1080|720|576|480|360)p?(?:\\z|[^0-9])")
    static let uhd = token("4k|uhd")
    static let remux = token("remux")
    static let bluray = token("blu[ ._-]?ray|b[dr]rip|bdremux|b[dr]mv")
    static let webDl = token("web[ ._-]?dl|webdl")
    static let web = token("web")
    static let webRip = token("web[ ._-]?rip")
    static let hdtv = token("hdtv")
    static let dvd = token("dvd|dvdrip|dvdremux")
    static let cam = token("cam|hdcam|telesync|telecine|hdts|ts|tc|scr|dvdscr")
    static let hevc = token("hevc|[xh][ ._-]?265|h265")
    static let avc = token("avc|[xh][ ._-]?264|h264")
    static let av1 = token("av1")
    static let dv = token("dv|dovi|dolby[ ._-]?vision")
    static let hdr = token("hdr|hdr10|hdr10plus|hdr10\\+|hlg")
    static let hdrPlus = token("hdr10plus|hdr10\\+")
    static let sdr = token("sdr")
    static let atmos = token("atmos")
    static let trueHd = token("true[ ._-]?hd")
    static let dtsHd = token("dts[ ._-]?(?:hd|x)")
    static let ddp = token("ddp|e[ ._-]?ac3|dd\\+")
    static let aac = token("aac")
    static let group = pattern("-((?:D-Z0N3)|[a-z0-9][a-z0-9._]{1,31})\\z")
    static let animeGroup = pattern("^\\[([a-z][a-z0-9 _-]{1,30})\\]")
    static let fileExtension = pattern("\\.(?:mkv|mp4|m2ts|ts|nzb)\\z")
    static let languagePatterns: [(String, BuiltInRegex)] = [
        ("en", token("english|eng|en")), ("ja", token("japanese|jpn|ja")), ("de", token("german|ger|deu|de")),
        ("fr", token("french|fre|fra|vff|vfq|truefrench|fr")), ("nl", token("dutch|nld|nederlands|nl")),
        ("es", token("spanish|spa|castellano|es")), ("it", token("italian|ita|it")), ("pt", token("portuguese|por|ptbr|pt")),
        ("ko", token("korean|kor|ko")), ("zh", token("chinese|chi|zho|mandarin|zh")), ("hi", token("hindi|hin|hi")),
        ("ru", token("russian|rus|ru")), ("uk", token("ukrainian|ukr")), ("ar", token("arabic|ara")), ("he", token("hebrew|heb")),
        ("pl", token("polish|pol")), ("tr", token("turkish|tur")), ("multi", token("multi|multi[ ._-]?audio")),
        ("dual", token("dual|dual[ ._-]?audio")),
    ]

    static func languages(_ title: String) -> Set<String> {
        Set(languagePatterns.filter { $0.1.contains(title) }.map(\.0))
    }

    static func parse(_ title: String) -> StreamRankingFacts {
        // Bound custom/indexer input before applying even linear-time matchers.
        let bounded = String(title.prefix(2048))
        let text = fileExtension.replacingFirst(bounded, with: "")
        let pixels = resolution.first(text).flatMap { Int($0.group(1)) } ?? (uhd.contains(text) ? 2160 : 0)
        let quality: StreamReleaseQuality
        if cam.contains(text) { quality = .CAM }
        else if remux.contains(text) { quality = .REMUX }
        else if bluray.contains(text) { quality = .BLURAY }
        else if webRip.contains(text) { quality = .WEBRIP }
        else if webDl.contains(text) { quality = .WEB_DL }
        else if hdtv.contains(text) { quality = .HDTV }
        else if dvd.contains(text) { quality = .DVD }
        else if web.contains(text) { quality = .WEB_DL }
        else { quality = .UNKNOWN }
        let hasDv = dv.contains(text)
        let hasHdr = hdr.contains(text)
        var visual = Set<String>()
        if hasDv { visual.insert(hasHdr ? "HDR_DV" : "DV_ONLY"); visual.insert("DV") }
        if hasHdr { visual.insert("HDR") }
        if hdrPlus.contains(text) { visual.insert("HDR10_PLUS") }
        if sdr.contains(text) { visual.insert("SDR") }
        if !hasDv && !hasHdr { visual.insert("NO_HDR_LABEL") }
        var audio = Set<String>()
        if atmos.contains(text) { audio.insert("ATMOS") }
        if trueHd.contains(text) { audio.insert("TRUEHD") }
        if dtsHd.contains(text) { audio.insert("DTS_HD") }
        if ddp.contains(text) { audio.insert("DDP") }
        if aac.contains(text) { audio.insert("AAC") }
        let releaseGroup = group.first(text)?.group(1) ?? animeGroup.first(text)?.group(1) ?? ""
        let codec: String
        if hevc.contains(text) { codec = "HEVC" }
        else if av1.contains(text) { codec = "AV1" }
        else if avc.contains(text) { codec = "AVC" }
        else { codec = "UNKNOWN" }
        return StreamRankingFacts(title: bounded, resolution: pixels, quality: quality, codec: codec,
                                  visual: visual, audio: audio, group: releaseGroup)
    }
}

struct StreamRankingCandidate<T> {
    var value: T
    var facts: StreamRankingFacts
    var key: String
    var reliability: Int = 1
    var indexerOrder: Int = 0
}

struct StreamRankingResult<T> {
    var candidate: StreamRankingCandidate<T>
    var score: Int
    var tier: String?
    var matches: [String]
    var overflow: Bool = false
}

/// The variety limit's category: releases of one reliability, resolution and quality.
private struct StreamRankingBucket: Hashable {
    let reliability: Int
    let resolution: Int
    let quality: StreamReleaseQuality
}

/// Compiled once per profile, never inside a comparison.
final class StreamRankingEngine: @unchecked Sendable {
    static let gib = 1_073_741_824.0
    private static let qualityValues: [StreamReleaseQuality: Int] = [
        .REMUX: 7, .BLURAY: 6, .WEB_DL: 5, .WEBRIP: 4, .HDTV: 3, .DVD: 2, .CAM: 1,
    ]

    private struct Condition {
        let source: StreamRankingCondition
        let regex: BuiltInRegex?
        let values: Set<String>

        init(_ source: StreamRankingCondition) {
            self.source = source
            regex = source.operator == .MATCHES ? BuiltInRegex(compiling: source.value, caseInsensitive: true) : nil
            values = Set(source.value.split(separator: ",", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces).lowercased() })
        }

        func matches(_ facts: StreamRankingFacts, now: Int64) -> Bool {
            if StreamRankingCondition.numericFields.contains(source.field) {
                let numeric: Double?
                switch source.field {
                case .RESOLUTION: numeric = Double(facts.resolution)
                case .SIZE_GB: numeric = facts.sizeBytes.map { Double($0) / StreamRankingEngine.gib }
                case .AGE_DAYS: numeric = facts.publishedAt.map { Double(max(0, now - $0)) / 86_400_000 }
                default: numeric = nil
                }
                guard let numeric, let requested = Double(source.value) else { return false }
                switch source.operator {
                case .IS: return numeric == requested
                case .IS_NOT: return numeric != requested
                case .AT_LEAST: return numeric >= requested
                case .AT_MOST: return numeric <= requested
                default: return false
                }
            }
            let actual: [String]
            switch source.field {
            case .TITLE: actual = [facts.title]
            case .GROUP: actual = facts.group.isEmpty ? [] : [facts.group]
            case .QUALITY: actual = [facts.quality.rawValue]
            case .CODEC: actual = [facts.codec]
            case .VISUAL: actual = Array(facts.visual)
            case .AUDIO: actual = Array(facts.audio)
            case .LANGUAGE: actual = Array(facts.languages)
            case .INDEXER: actual = facts.indexer.isEmpty ? [] : [facts.indexer]
            case .MEDIA_TYPE: actual = [facts.mediaType]
            default: actual = []
            }
            guard !actual.isEmpty else { return false }
            switch source.operator {
            case .IS: return actual.contains { values.contains($0.lowercased()) }
            case .IS_NOT: return !actual.contains { values.contains($0.lowercased()) }
            case .CONTAINS: return actual.contains { $0.range(of: source.value, options: .caseInsensitive) != nil }
            case .MATCHES: return regex.map { r in actual.contains(where: r.contains) } ?? false
            default: return false
            }
        }
    }

    private struct Rule {
        let source: StreamRankingRule
        let conditions: [Condition]
        init(_ source: StreamRankingRule) {
            self.source = source
            conditions = source.conditions.map(Condition.init)
        }
        func matches(_ facts: StreamRankingFacts, now: Int64) -> Bool {
            source.matchAny ? conditions.contains { $0.matches(facts, now: now) } : conditions.allSatisfy { $0.matches(facts, now: now) }
        }
    }

    let profile: StreamRankingProfile
    private let scoring: [Rule]
    private let filtering: [Rule]

    init(profile: StreamRankingProfile) throws {
        try profile.validate()
        self.profile = profile
        let rules = profile.rules.filter(\.enabled).map(Rule.init)
        scoring = rules.filter { $0.source.action == .BOOST }
        filtering = rules.filter { $0.source.action != .BOOST }
    }

    func rank<T>(_ candidates: [StreamRankingCandidate<T>], now: Int64 = BuiltInClock.nowMs()) -> [StreamRankingResult<T>] {
        var accepted = candidates
        for rule in filtering {
            let keep = rule.source.action == .REQUIRE
            let filtered = accepted.filter { rule.matches($0.facts, now: now) == keep }
            if rule.source.minimumRemaining == 0 || filtered.filter({ $0.reliability < 2 }).count >= rule.source.minimumRemaining {
                accepted = filtered
            }
        }
        let ranked: [(result: StreamRankingResult<T>, keys: [StreamRankingKey: Double?])] = accepted.map { candidate in
            let facts = candidate.facts
            let matching = scoring.filter { $0.matches(facts, now: now) }
            let score = matching.reduce(0) { $0 + $1.source.score }
            let tier = profile.tierOf(facts)
            let language = profile.preferredLanguages.firstIndex { facts.languages.contains($0) } ?? -1
            let preferredSize = facts.mediaType == "series" ? profile.preferredEpisodeSizeGb : profile.preferredMovieSizeGb
            let overSize = preferredSize > 0 && facts.sizeBytes.map { Double($0) > preferredSize * Self.gib } == true
            let keys: [StreamRankingKey: Double?] = [
                .TIER: Double(tier < 0 ? 0 : profile.tiers.count - tier),
                .SCORE: Double(score),
                .LANGUAGE: Double(language < 0 ? 0 : profile.preferredLanguages.count - language),
                .SIZE_PREFERENCE: overSize ? 0 : 1,
                .RESOLUTION: facts.resolution > 0 ? Double(facts.resolution) : nil,
                .QUALITY: Self.qualityValues[facts.quality].map(Double.init),
                .SIZE: facts.sizeBytes.map(Double.init),
                .AGE: facts.publishedAt.map(Double.init),
                .INDEXER: -Double(candidate.indexerOrder),
            ]
            let tierName = tier >= 0 && tier < profile.tiers.count ? profile.tiers[tier].name : nil
            return (result: StreamRankingResult(candidate: candidate, score: score, tier: tierName,
                                                matches: matching.map(\.source.name)), keys: keys)
        }
        let sorts = profile.sort
        let ordered = ranked.sorted { left, right in
            Self.compare(left.result.candidate, left.keys, right.result.candidate, right.keys, sorts) < 0
        }.map { $0.result }
        guard profile.topPerBucket > 0 else { return ordered }
        var counts: [StreamRankingBucket: Int] = [:]
        var leaders: [StreamRankingResult<T>] = []
        var overflow: [StreamRankingResult<T>] = []
        for result in ordered {
            let bucket = StreamRankingBucket(reliability: result.candidate.reliability, resolution: result.candidate.facts.resolution,
                                             quality: result.candidate.facts.quality)
            let count = counts[bucket, default: 0]
            counts[bucket] = count + 1
            if count < profile.topPerBucket { leaders.append(result) } else {
                var copy = result
                copy.overflow = true
                overflow.append(copy)
            }
        }
        // Reliability is authoritative even when adding variety; known dead releases cannot jump the queue.
        return BuiltInSort.stable(leaders + overflow) { $0.candidate.reliability < $1.candidate.reliability }
    }

    private static func compare<T>(_ a: StreamRankingCandidate<T>, _ aKeys: [StreamRankingKey: Double?],
                                   _ b: StreamRankingCandidate<T>, _ bKeys: [StreamRankingKey: Double?],
                                   _ sorts: [StreamRankingSort]) -> Int {
        if a.reliability != b.reliability { return a.reliability < b.reliability ? -1 : 1 }
        for sort in sorts {
            let left = aKeys[sort.key] ?? nil
            let right = bKeys[sort.key] ?? nil
            // Missing metadata stays last in both directions, without pretending unknown means zero.
            switch (left, right) {
            case (nil, nil): continue
            case (nil, _): return 1
            case (_, nil): return -1
            case let (l?, r?):
                if l == r { continue }
                return (l < r ? -1 : 1) * (sort.descending ? -1 : 1)
            }
        }
        switch a.facts.title.caseInsensitiveCompare(b.facts.title) {
        case .orderedAscending: return -1
        case .orderedDescending: return 1
        case .orderedSame: return a.key == b.key ? 0 : (a.key < b.key ? -1 : 1)
        }
    }
}

/// A small cache, so a list re-arranged as each indexer answers does not recompile its rules.
enum StreamRankingEngines {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var engines: [StreamRankingProfile: StreamRankingEngine] = [:]

    static func get(_ profile: StreamRankingProfile) throws -> StreamRankingEngine {
        lock.lock()
        defer { lock.unlock() }
        if let engine = engines[profile] { return engine }
        let engine = try StreamRankingEngine(profile: profile)
        if engines.count >= 8 { engines.removeAll() }
        engines[profile] = engine
        return engine
    }
}

enum BuiltInClock {
    static func nowMs() -> Int64 { Int64((Date().timeIntervalSince1970 * 1000).rounded()) }
}

enum BuiltInSort {
    /// Kotlin's sortedWith/sortedBy are stable; Swift's `sorted` is not guaranteed to be.
    static func stable<T>(_ items: [T], by less: (T, T) -> Bool) -> [T] {
        items.enumerated().sorted { a, b in
            if less(a.element, b.element) { return true }
            if less(b.element, a.element) { return false }
            return a.offset < b.offset
        }.map(\.element)
    }
}

/// Nuvio's own profiles, verbatim from official NuvioTV's StreamRankingPresets.kt. Quality tiers are
/// inspired by Tam-Taro's approach; release-group membership was checked by NuvioTV against TRaSH
/// Guides' Radarr tiers (October 2026). These are source-specific boosts, not guarantees.
enum StreamRankingPresets {
    static let languages = ["en", "ja", "de", "fr", "nl", "es", "it", "pt", "ko", "zh", "hi", "ru", "uk", "ar", "he", "pl", "tr", "multi", "dual"]

    private static func condition(_ field: StreamRankingField, _ value: String) -> StreamRankingCondition {
        StreamRankingCondition(field, .IS, value)
    }

    private static func groups(_ name: String, _ qualities: String, _ names: String, _ score: Int) -> StreamRankingRule {
        StreamRankingRule(name, score: score, conditions: [condition(.QUALITY, qualities), condition(.GROUP, names)])
    }

    private static let groupRules = [
        groups("Remux • leading groups", "REMUX", "3L,ATELiER,BiZKiT,BLURANiUM,BMF,CiNEPHiLES,FraMeSToR,PiRAMiDHEAD,PmP,WiLDCAT,ZQ", 300),
        groups("Remux • established groups", "REMUX", "NCmt,playBD,SiCFoI,SURFINBIRD,TEPES", 200),
        groups("Remux • other recommended groups", "REMUX", "12GaugeShotgun,decibeL,EPSiLON,HiFi,iFT,KRaLiMaRKo,NTb,PTP,SumVision,TOA,TRiToN", 100),
        groups("WEB • leading groups", "WEB_DL,WEBRIP", "ABBIE,AJP69,APEX,PAXA,PEXA,XEPA,BLUTONiUM,BYNDR,CMRG,CRFW,CRUD,FLUX,GNOME,HONE,KiNGS,Kitsune,MADSKY,NOSiViD,NTb,NTG,RAWR,SiC,TEPES,TheFarm,ZoroSenpai", 300),
        groups("WEB • established groups", "WEB_DL,WEBRIP", "dB,Flights,MiU,monkee,MZABI,PHOENiX,playWEB,SbR,SMURF,TOMMY,XEBEC,4KBEC,CEBEX", 200),
        groups("WEB • other recommended groups", "WEB_DL,WEBRIP", "BLOOM,Dooky,GNOMiSSiON,NINJACENTRAL,NPMS,ROCCaT,SiGMA,SLiGNOME,SwAgLaNdEr", 100),
        groups("Blu-ray • leading groups", "BLURAY", "ATELiER,BBQ,BMF,c0kE,Chotab,CRiSC,CtrlHD,D-Z0N3,Dariush,decibeL,DON,EbP,EDPH,Geek,LolHD,NCmt,PTer,TayTO,TDD,TnP,VietHD,ZQ,ZoroSenpai,MainFrame,W4NK3R", 250),
    ]
    private static let compressedGroups = "aXXo,MeGusta,mSD,mHD,nHD,nSD,YIFY,YTS"
    private static let upscalePattern = "(?:^|[ ._-])(?:upscaled?|ai[ ._-]?enhanced|ai[ ._-]?upscale)(?:$|[ ._-])"
    private static let baseRules = groupRules + [
        StreamRankingRule("Avoid heavily compressed groups when alternatives exist", action: .EXCLUDE, minimumRemaining: 5,
                          conditions: [condition(.GROUP, compressedGroups)]),
        StreamRankingRule("Avoid labelled upscales when alternatives exist", action: .EXCLUDE, minimumRemaining: 5,
                          conditions: [StreamRankingCondition(.TITLE, .MATCHES, upscalePattern)]),
        StreamRankingRule("Heavily compressed release group", score: -1000, conditions: [condition(.GROUP, compressedGroups)]),
        StreamRankingRule("Repack / proper", score: 15, conditions: [
            StreamRankingCondition(.TITLE, .MATCHES, "(?:^|[ ._-])(?:repack[0-9]*|proper[0-9]*)(?:$|[ ._-])")]),
        StreamRankingRule("Hybrid HDR / Dolby Vision", score: 10, conditions: [condition(.VISUAL, "HDR_DV")]),
        StreamRankingRule("Lossless / immersive audio", score: 10, conditions: [condition(.AUDIO, "ATMOS,TRUEHD,DTS_HD")]),
        StreamRankingRule("Upscale / AI label", score: -500, conditions: [StreamRankingCondition(.TITLE, .MATCHES, upscalePattern)]),
    ]

    private static func tier(_ name: String, _ resolution: Int, _ quality: StreamReleaseQuality...) -> StreamRankingTier {
        StreamRankingTier(name: name, resolutions: [resolution], qualities: quality)
    }

    private static let qualityTiers = [
        tier("4K remux", 2160, .REMUX),
        tier("4K Blu-ray encode", 2160, .BLURAY),
        tier("1080p remux", 1080, .REMUX),
        tier("4K WEB-DL", 2160, .WEB_DL),
        tier("4K WEBRip", 2160, .WEBRIP),
        tier("1080p Blu-ray encode", 1080, .BLURAY),
        tier("1080p WEB-DL", 1080, .WEB_DL),
        tier("1080p WEBRip", 1080, .WEBRIP),
        tier("720p and HD", 720, .REMUX, .BLURAY, .WEB_DL, .WEBRIP, .HDTV),
        StreamRankingTier(name: "Other known HD", resolutions: [2160, 1440, 1080], qualities: [.REMUX, .BLURAY, .WEB_DL, .WEBRIP, .HDTV]),
    ]

    private static let balanced = StreamRankingProfile(name: "Balanced", tiers: qualityTiers, preferredMovieSizeGb: 30,
                                                       preferredEpisodeSizeGb: 5, topPerBucket: 3, rules: baseRules)

    private static let best: StreamRankingProfile = {
        var profile = balanced
        profile.name = "Best Quality"
        profile.preferredMovieSizeGb = 0
        profile.preferredEpisodeSizeGb = 0
        profile.topPerBucket = 4
        profile.sort = [StreamRankingSort(.TIER), StreamRankingSort(.SCORE), StreamRankingSort(.LANGUAGE), StreamRankingSort(.SIZE)]
        return profile
    }()

    private static let smaller: StreamRankingProfile = {
        var profile = balanced
        profile.name = "Smaller Files"
        profile.preferredMovieSizeGb = 12
        profile.preferredEpisodeSizeGb = 2
        profile.topPerBucket = 2
        profile.tiers = [
            tier("1080p WEB-DL", 1080, .WEB_DL),
            tier("1080p WEBRip", 1080, .WEBRIP),
            tier("1080p Blu-ray encode", 1080, .BLURAY),
            tier("4K WEB-DL", 2160, .WEB_DL),
            tier("4K WEBRip", 2160, .WEBRIP),
            tier("720p and HD", 720, .REMUX, .BLURAY, .WEB_DL, .WEBRIP, .HDTV),
            tier("1080p remux", 1080, .REMUX),
            tier("4K Blu-ray encode", 2160, .BLURAY),
            tier("4K remux", 2160, .REMUX),
        ]
        profile.rules = baseRules + [StreamRankingRule("Efficient video codec", score: 30, conditions: [condition(.CODEC, "HEVC,AV1")])]
        return profile
    }()

    private static let hdSdr: StreamRankingProfile = {
        var profile = smaller
        profile.name = "1080p / SDR"
        profile.tiers = [
            tier("1080p WEB-DL", 1080, .WEB_DL),
            tier("1080p Blu-ray encode", 1080, .BLURAY),
            tier("1080p WEBRip", 1080, .WEBRIP),
            tier("720p and HD", 720, .WEB_DL, .BLURAY, .WEBRIP, .HDTV),
        ] + qualityTiers
        // Preferences rather than filters: keep alternatives when a release has no SDR label.
        profile.sort = [StreamRankingSort(.SCORE)] + smaller.sort.filter { $0.key != .SCORE }
        profile.rules = baseRules + [
            StreamRankingRule("Prefer HD without HDR or Dolby Vision labels", score: 3000, conditions: [
                StreamRankingCondition(.RESOLUTION, .AT_LEAST, "720"),
                StreamRankingCondition(.RESOLUTION, .AT_MOST, "1080"),
                condition(.VISUAL, "NO_HDR_LABEL")]),
            StreamRankingRule("Prefer AVC video", score: 30, conditions: [condition(.CODEC, "AVC")]),
            StreamRankingRule("Prefer AAC or Dolby Digital Plus audio", score: 20, conditions: [condition(.AUDIO, "AAC,DDP")]),
        ]
        return profile
    }()

    static func profile(_ preset: StreamRankingPreset) -> StreamRankingProfile {
        switch preset {
        case .BEST_QUALITY: return best
        case .SMALLER_FILES: return smaller
        case .HD_SDR: return hdSdr
        default: return balanced
        }
    }
}
