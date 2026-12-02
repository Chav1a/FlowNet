import XCTest
@testable import NuvioTV

/// Remote commands (Siri Remote, Control Center, other apps) resolved against the player's
/// position. Fork (FlowNet TV): their tests lived in the removed Watch Party suites (2026-12-02).
final class PlayerRemoteIntentTests: XCTestCase {
    func testTransportCommands() {
        XCTAssertEqual(PlayerRemoteIntent.play.localIntent(positionMs: 5_000, isPlaying: true), .play)
        XCTAssertEqual(PlayerRemoteIntent.pause.localIntent(positionMs: 5_000, isPlaying: false), .pause)
        XCTAssertEqual(PlayerRemoteIntent.toggle.localIntent(positionMs: 5_000, isPlaying: true), .pause)
        XCTAssertEqual(PlayerRemoteIntent.toggle.localIntent(positionMs: 5_000, isPlaying: false), .play)
    }

    func testSkipsMoveFromTheCurrentPositionAndStopAtTheStart() {
        let forward = PlayerRemoteIntent.skipInterval(10, isForward: true)
        let back = PlayerRemoteIntent.skipInterval(10, isForward: false)
        XCTAssertEqual(forward?.localIntent(positionMs: 60_000, isPlaying: true), .seek(70_000))
        XCTAssertEqual(back?.localIntent(positionMs: 60_000, isPlaying: true), .seek(50_000))
        XCTAssertEqual(back?.localIntent(positionMs: 4_000, isPlaying: true), .seek(0))
        XCTAssertEqual(forward?.localIntent(positionMs: .max - 1, isPlaying: true), .seek(.max), "saturates, never wraps")
        XCTAssertNil(PlayerRemoteIntent.skipInterval(.nan, isForward: true))
        XCTAssertNil(PlayerRemoteIntent.skipInterval(-5, isForward: true))
        XCTAssertNil(PlayerRemoteIntent.skip(.infinity).localIntent(positionMs: 0, isPlaying: true))
    }

    func testAbsolutePositionsAreWholeNonNegativeMilliseconds() {
        XCTAssertEqual(PlayerRemoteIntent.position(12.3456).localIntent(positionMs: 0, isPlaying: true), .seek(12_345))
        XCTAssertEqual(PlayerRemoteIntent.position(-3).localIntent(positionMs: 0, isPlaying: true), .seek(0))
        XCTAssertNil(PlayerRemoteIntent.position(.nan).localIntent(positionMs: 0, isPlaying: true))
        XCTAssertNil(PlayerRemoteIntent.position(.infinity).localIntent(positionMs: 0, isPlaying: true))
        XCTAssertNil(PlayerRemoteIntent.position(1e300).localIntent(positionMs: 0, isPlaying: true))
    }
}
