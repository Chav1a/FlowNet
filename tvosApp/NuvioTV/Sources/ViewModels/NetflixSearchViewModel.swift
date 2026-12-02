import Foundation

/// The view model of the Netflix-style search (`NetflixSearchView`). Its `searchText` binding is
/// shared directly with the tvOS `.searchable` host that view uses.
///
/// Fork (FlowNet TV): it was a line-for-line copy of `SearchViewModel` (same search, debounce,
/// cache, enrichment and per-profile recent searches). A subclass keeps it a separate instance
/// with its own state, as before, without a second copy of the code.
@MainActor
final class NetflixSearchViewModel: SearchViewModel {}
