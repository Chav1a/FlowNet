import Foundation

/// Fork (FlowNet TV): a counter that moves whenever the active profile changes (a switch, or the
/// profile being deleted). Work bound to one profile, such as an open Newznab phone page, records it
/// when it starts and stops serving once it moves.
enum ProfileContextGeneration {
    static let changedNotification = Notification.Name("flownet.profileContext.changed")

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
