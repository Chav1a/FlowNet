import Combine
import Foundation

/// Fork (FlowNet TV): the versions Home keys its loads on. The catalog rows load again when the
/// active profile's add-ons, plugin catalogs or Home catalog settings change; the collection rows
/// when the collections change. These counters used to live in the removed Nuvio sync manager.
@MainActor
final class HomeContentRevision: ObservableObject {
    static let shared = HomeContentRevision()

    @Published private(set) var catalogs: UInt = 0
    @Published private(set) var collections: UInt = 0
    private var observers: [NSObjectProtocol] = []

    private init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: CinemetaCatalogRepository.addonsChangedNotification,
            object: nil,
            queue: .main
        ) { notification in
            let profileID = notification.userInfo?[CinemetaCatalogRepository.editedProfileIDKey] as? String
            Task { @MainActor in
                // An edit of a profile that is no longer active leaves this Home alone.
                guard profileID == ProfileSettings.activeProfileID else { return }
                HomeContentRevision.shared.catalogs &+= 1
            }
        })
        observers.append(center.addObserver(
            forName: PluginStore.catalogsChangedNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in HomeContentRevision.shared.catalogs &+= 1 }
        })
        observers.append(center.addObserver(
            forName: CollectionsStore.changedNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in HomeContentRevision.shared.collections &+= 1 }
        })
    }

    /// Settings → Home Catalogs changed which rows Home shows: the mounted Home loads them again
    /// instead of waiting for the next launch.
    func noteCatalogSettingsChanged() {
        catalogs &+= 1
    }
}
