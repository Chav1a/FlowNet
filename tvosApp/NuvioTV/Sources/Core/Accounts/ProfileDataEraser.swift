import Foundation

/// Fork (FlowNet TV): removes everything this Apple TV keeps for one profile, when the profile is
/// deleted. Each store erases only that profile's data; other profiles are untouched. Profile ids
/// are never reused, so this is also what keeps abandoned credentials from lingering.
enum ProfileDataEraser {
    static func erase(profileID id: String) {
        // Watch state: Continue Watching (with its progress ledger, removals and collection
        // origins), watched marks, library, collections.
        ContinueWatchingStore.eraseProfile(id)
        WatchedStore.eraseProfile(id)
        LibraryStore.eraseProfile(id)
        CollectionsStore.eraseProfile(id)
        CalendarManualFollowStore.clear(profileID: id)
        // Sources and their credentials.
        IPTVSourceStore.removeProfile(id)
        BuiltInUsenetStore.removeProfile(id)
        ProfileAccountLogins.remove(for: id)
        // Settings last: the stores above may read the profile's settings while erasing.
        ProfileSettings.eraseProfile(id)
    }
}
