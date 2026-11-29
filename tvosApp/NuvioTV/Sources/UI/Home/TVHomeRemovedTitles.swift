import Foundation

// Fork (FlowNet TV): a title Home still shows as its hero or backdrop after the row it came from
// left Home (its add-on was deleted or turned off). A removed card reports no blur, and a refresh
// that picks no new hero kept the old one, so the removed title stayed in the background.
enum TVHomeRemovedTitles {
    /// Whether row [sectionID] is no longer on Home at all. A row that is still loading keeps its
    /// id (a placeholder), so it does not count as gone.
    nonisolated static func rowIsGone(_ sectionID: String, from sections: [TVHomeSection]) -> Bool {
        !sections.contains { $0.id == sectionID }
    }

    /// Whether title [metaID] is in none of Home's rows.
    nonisolated static func titleIsGone(_ metaID: String, from sections: [TVHomeSection]) -> Bool {
        !sections.contains { section in section.items.contains { $0.id == metaID } }
    }
}

/// Fork (FlowNet TV): what Home's backdrop loads for: its URL and whether a missing URL clears it
/// (`CrossfadingBackdrop.clearsWithoutURL`).
struct TVBackdropLoadID: Equatable {
    let url: String?
    let clearsWithoutURL: Bool
}
