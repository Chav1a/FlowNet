import Foundation

/// Fork (FlowNet TV): the account this Apple TV uses, chosen on the welcome screen.
///
/// - `nuvio`: signed in to a Nuvio Account. Profiles, add-ons, library and watch state sync with
///   the account, exactly as before.
/// - `local`: Local Account, without signing in. Every feature works from this Apple TV's own
///   storage; Nuvio Account sync never runs.
/// - `nil`: nothing chosen yet, so the welcome screen shows.
///
/// `AuthManager` keeps the stored value in line with the session: a session means `nuvio`, the
/// existing "continue without account" choice (`nuvio.auth.skippedLogin`) means `local`. It lives in
/// the standard defaults, outside profiles, settings sync and iCloud, so it can be read from any
/// thread (source labels, iCloud settings sync, Nuvio sync guards).
enum FlowNetAccountMode: String, Sendable {
    case nuvio
    case local

    static let key = "flownet.account.mode"

    static var current: FlowNetAccountMode? {
        get { current(in: .standard) }
        set { set(newValue, in: .standard) }
    }

    static func current(in defaults: UserDefaults) -> FlowNetAccountMode? {
        FlowNetAccountMode(rawValue: defaults.string(forKey: key) ?? "")
    }

    static func set(_ mode: FlowNetAccountMode?, in defaults: UserDefaults) {
        if let mode {
            defaults.set(mode.rawValue, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    /// Local Account: Nuvio Account sync must not run, and account-backed sources show as Local.
    static var isLocal: Bool { current == .local }

    /// The mode the restored state implies: a session is a Nuvio Account, the remembered
    /// "continue without account" choice is a Local Account, anything else is unchosen.
    static func resolved(hasSession: Bool, skippedLogin: Bool) -> FlowNetAccountMode? {
        if hasSession { return .nuvio }
        return skippedLogin ? .local : nil
    }

    var title: String {
        switch self {
        case .nuvio: return L10n.string("flownet_account_nuvio", fallback: "Nuvio Account")
        case .local: return L10n.string("flownet_account_local", fallback: "Local Account")
        }
    }

    /// Label of the account-backed Continue Watching and Library sources in Local Account mode:
    /// the same local stores, which a Nuvio Account would otherwise sync.
    static let localSourceLabel = "Local"
}

/// Fork (FlowNet TV): a counter that moves whenever the account or the active profile changes (a
/// profile switch, a sign-in or sign-out, Change Account). Work bound to one profile of one account,
/// such as an open Newznab phone page, records it when it starts and stops serving once it moves.
enum FlowNetAccountContext {
    static let changedNotification = Notification.Name("flownet.accountContext.changed")

    private static let lock = NSLock()
    nonisolated(unsafe) private static var value: UInt64 = 0

    static var generation: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    static func advance() {
        lock.lock()
        value &+= 1
        lock.unlock()
        NotificationCenter.default.post(name: changedNotification, object: nil)
    }
}
