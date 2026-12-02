import Foundation

/// Add-on install from an install link (`nuvio://addon?url=…`, a `stremio://` manifest link).
/// Fork (FlowNet TV): the curated and remote community add-on lists that used to live here had
/// no caller and are removed; installing is what remains.
enum CommunityAddonCatalog {
    /// Installs (or re-enables) a community add-on and notifies account sync.
    @discardableResult
    static func install(manifestURL raw: String) -> Bool {
        let editedProfileId = ProfileSettings.activeProfileID ?? ""
        guard let url = CinemetaCatalogRepository.normalizedManifestURL(from: raw) else {
            return false
        }
        var preferences = CinemetaCatalogRepository.configuredStreamAddonPreferences
        if let index = preferences.firstIndex(where: { $0.url == url.absoluteString }) {
            preferences[index].enabled = true
        } else {
            preferences.append(StreamAddonPreference(url: url.absoluteString, enabled: true))
        }
        CinemetaCatalogRepository.setConfiguredStreamAddonPreferences(preferences)
        NotificationCenter.default.post(
            name: CinemetaCatalogRepository.addonsChangedNotification,
            object: preferences,
            userInfo: [CinemetaCatalogRepository.editedProfileIDKey: editedProfileId]
        )
        return true
    }
}
