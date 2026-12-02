import Network
import UIKit
import XCTest
@testable import NuvioTV

/// Fork (FlowNet TV): the Newznab QR phone page's protections (`BuiltInUsenetPhonePage`): a fresh
/// secret key per session, home network only, and an end to the session when the profile or
/// account changes. That a real phone is refused from another network needs a device.
final class FlowNetPhonePageSecurityTests: XCTestCase {
    func testEachSessionGetsItsOwnUnguessableKey() throws {
        let keys = try (0..<50).map { _ in try XCTUnwrap(BuiltInUsenetPhonePage.makeKey()) }
        XCTAssertEqual(Set(keys).count, keys.count, "never shared or repeated")
        let alphabet = Set("abcdefghjkmnpqrstuvwxyz23456789")
        for key in keys {
            XCTAssertEqual(key.count, 16)
            XCTAssertTrue(key.allSatisfy(alphabet.contains))
        }
    }

    func testOnlyTheHomeNetworkIsServed() {
        let local = ["192.168.1.20", "10.0.0.7", "172.16.4.2", "172.31.255.1", "169.254.10.1",
                     "127.0.0.1", "100.64.1.1", "fe80::1", "fd12:3456::1", "::1", "::ffff:192.168.0.9"]
        let remote = ["8.8.8.8", "172.32.0.1", "100.128.0.1", "192.169.1.1", "11.0.0.1",
                      "2001:4860:4860::8888", "::ffff:8.8.8.8"]
        for address in local {
            XCTAssertTrue(BuiltInUsenetPhonePage.isLocalNetworkPeer(NWEndpoint.Host(address)), address)
        }
        for address in remote {
            XCTAssertFalse(BuiltInUsenetPhonePage.isLocalNetworkPeer(NWEndpoint.Host(address)), address)
        }
        XCTAssertFalse(BuiltInUsenetPhonePage.isLocalNetworkPeer(NWEndpoint.Host("example.com")))
    }

    func testAProfileOrAccountChangeMovesTheContext() {
        let before = ProfileContextGeneration.generation
        let observed = expectation(forNotification: ProfileContextGeneration.changedNotification, object: nil)
        ProfileContextGeneration.advance()
        wait(for: [observed], timeout: 1)
        XCTAssertNotEqual(ProfileContextGeneration.generation, before)
    }

    func testTheKeyIsComparedInConstantTimeAndExactly() {
        XCTAssertTrue(BuiltInUsenetPhonePage.constantTimeEqual("abcdefghjkmnpqrs", "abcdefghjkmnpqrs"))
        XCTAssertFalse(BuiltInUsenetPhonePage.constantTimeEqual("abcdefghjkmnpqrs", "abcdefghjkmnpqrt"))
        XCTAssertFalse(BuiltInUsenetPhonePage.constantTimeEqual("abc", "abcdefghjkmnpqrs"))
        XCTAssertFalse(BuiltInUsenetPhonePage.constantTimeEqual("", "abcdefghjkmnpqrs"))
    }

    // MARK: Ending a session
    //
    // A started page reports `.starting`, then `.ready` or `.failed` (no network interface in the
    // test runner), and keeps its screen's callback either way, so each way of ending a session is
    // checked the same in both cases. The page's 30-minute expiry isn't covered: it can't be
    // shortened without changing the type.

    func testStoppingEndsTheSessionAndTellsTheScreenOnce() {
        let page = BuiltInUsenetPhonePage()
        let screen = StateLog()
        page.start(profileScope: Self.scope(), changed: { screen.record($0) })
        let stopped = screen.expect(.stopped, in: self)
        page.stop()
        wait(for: [stopped], timeout: 2)

        page.stop()
        drainQueue(of: page)
        XCTAssertEqual(screen.count(of: .stopped), 1, "a second stop has no screen to tell")
        XCTAssertEqual(screen.states.first, .starting)
    }

    func testLeavingTheAppEndsTheSession() {
        let page = BuiltInUsenetPhonePage()
        let screen = StateLog()
        page.start(profileScope: Self.scope(), changed: { screen.record($0) })
        let stopped = screen.expect(.stopped, in: self)
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        wait(for: [stopped], timeout: 2)
        XCTAssertEqual(screen.count(of: .stopped), 1)
    }

    func testAnAccountOrProfileChangeEndsTheSession() {
        let page = BuiltInUsenetPhonePage()
        let screen = StateLog()
        page.start(profileScope: Self.scope(), changed: { screen.record($0) })
        let stopped = screen.expect(.stopped, in: self)
        ProfileContextGeneration.advance()
        wait(for: [stopped], timeout: 2)
        XCTAssertEqual(screen.count(of: .stopped), 1)
    }

    func testStartingAgainReplacesTheSessionWithoutTellingTheEarlierScreen() {
        let page = BuiltInUsenetPhonePage()
        let earlier = StateLog(), later = StateLog()
        page.start(profileScope: Self.scope(), changed: { earlier.record($0) })
        let started = later.expect(.starting, in: self)
        page.start(profileScope: Self.scope(), changed: { later.record($0) })
        wait(for: [started], timeout: 2)

        let stopped = later.expect(.stopped, in: self)
        page.stop()
        wait(for: [stopped], timeout: 2)
        XCTAssertEqual(earlier.count(of: .stopped), 0, "the replaced session's screen is not told it stopped")
        XCTAssertEqual(later.count(of: .stopped), 1)
    }

    private static func scope() -> String { "phone-page-\(UUID().uuidString)" }

    /// Waits until the page's queue has run everything sent to it so far: a new session reports
    /// `.starting` from that queue, after the earlier work. The new session is stopped again.
    private func drainQueue(of page: BuiltInUsenetPhonePage) {
        let barrier = StateLog()
        let started = barrier.expect(.starting, in: self)
        page.start(profileScope: Self.scope(), changed: { barrier.record($0) })
        wait(for: [started], timeout: 2)
        let stopped = barrier.expect(.stopped, in: self)
        page.stop()
        wait(for: [stopped], timeout: 2)
    }

    /// The states a page reported to one screen. The page calls it on its own queue; the lock
    /// guards `recorded` and `waiting`.
    private final class StateLog: @unchecked Sendable {
        private let lock = NSLock()
        private var recorded: [BuiltInUsenetPhonePage.State] = []
        private var waiting: [(state: BuiltInUsenetPhonePage.State, expectation: XCTestExpectation)] = []

        var states: [BuiltInUsenetPhonePage.State] { lock.withLock { recorded } }

        func count(of state: BuiltInUsenetPhonePage.State) -> Int { states.filter { $0 == state }.count }

        /// An expectation fulfilled the first time [state] is reported after this call.
        func expect(_ state: BuiltInUsenetPhonePage.State, in test: XCTestCase) -> XCTestExpectation {
            let expectation = test.expectation(description: "\(state)")
            lock.withLock { waiting.append((state, expectation)) }
            return expectation
        }

        func record(_ state: BuiltInUsenetPhonePage.State) {
            let reached = lock.withLock {
                recorded.append(state)
                let reached = waiting.filter { $0.state == state }.map(\.expectation)
                waiting.removeAll { $0.state == state }
                return reached
            }
            reached.forEach { $0.fulfill() }
        }
    }
}
