import Foundation

// Fork addition (Chav1a/NuvioTVOS): built-in Usenet, ported from official NuvioTV
// (app/src/main/java/com/nuvio/tv/core/usenet). See FORK.md.

/// A compiled ICU pattern with the few operations the Kotlin port needs. The patterns are the
/// official ones, verbatim; ICU reads `(?i)`, `\p{L}`, bounded lookbehind and `\z` the same way.
struct BuiltInRegex: @unchecked Sendable {
    let pattern: String
    private let regex: NSRegularExpression
    /// The same pattern anchored at both ends, for Kotlin's `Regex.matches` (the whole text).
    private let whole: NSRegularExpression

    init(_ pattern: String, caseInsensitive: Bool = false) {
        // The patterns are constants; a typo is a programming error caught by the unit tests.
        self.init(compiling: pattern, caseInsensitive: caseInsensitive)!
    }

    /// Nil when [pattern] does not compile (user-written rules).
    init?(compiling pattern: String, caseInsensitive: Bool) {
        let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options),
              let whole = try? NSRegularExpression(pattern: "\\A(?:\(pattern))\\z", options: options) else {
            return nil
        }
        self.pattern = pattern
        self.regex = regex
        self.whole = whole
    }

    struct Match {
        /// Group 0 is the whole match; an unmatched group is nil.
        let groups: [String?]
        /// The whole match's range in the searched string.
        let range: Range<String.Index>
        let groupRanges: [Range<String.Index>?]

        func group(_ index: Int) -> String { (index < groups.count ? groups[index] : nil) ?? "" }
    }

    private func match(_ result: NSTextCheckingResult, in text: String) -> Match? {
        guard let whole = Range(result.range, in: text) else { return nil }
        var groups: [String?] = []
        var ranges: [Range<String.Index>?] = []
        for index in 0..<result.numberOfRanges {
            let range = Range(result.range(at: index), in: text)
            ranges.append(range)
            groups.append(range.map { String(text[$0]) })
        }
        return Match(groups: groups, range: whole, groupRanges: ranges)
    }

    func contains(_ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    func first(_ text: String) -> Match? {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)).flatMap { match($0, in: text) }
    }

    func all(_ text: String) -> [Match] {
        regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match($0, in: text) }
    }

    /// Whether the whole of [text] matches (Kotlin `Regex.matches`).
    func matchesWhole(_ text: String) -> Bool {
        whole.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    func replacing(_ text: String, with template: String) -> String {
        regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }

    func replacingFirst(_ text: String, with replacement: String) -> String {
        guard let found = first(text) else { return text }
        var copy = text
        copy.replaceSubrange(found.range, with: replacement)
        return copy
    }
}
