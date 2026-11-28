import Foundation

/// Fork (FlowNet TV): the built-in AIOStreams is removed, so FlowNet TV no longer syncs its
/// settings or configuration. The account's copy (the "tvos_aio_settings" feature, which other
/// Nuvio apps may use) is passed through unchanged: never imported, never rewritten, never
/// deleted. Upstream's interface is kept for the shared account sync. See FORK.md.
enum AIOSettingsSync {
    static let featureKey = "tvos_aio_settings"

    /// What an account pull brought (nothing, here).
    struct Imported: Equatable {
        var settings: Bool
        var backup: Bool
    }

    /// No local AIOStreams settings are watched for changes.
    static func observedValues(store: UserDefaults = .standard) -> [String: Any] { [:] }

    /// The account's copy, unchanged.
    static func export(
        store: UserDefaults = .standard,
        existing: [String: Any]?,
        backup: [String: Any]?
    ) -> [String: Any]? {
        existing
    }

    /// Nothing is applied here.
    @discardableResult
    static func importPayload(
        _ remote: [String: Any]?,
        store: UserDefaults = .standard,
        localBackup: [String: Any]?,
        saveBackup: ([String: Any]) -> Bool
    ) -> Imported? {
        nil
    }
}
