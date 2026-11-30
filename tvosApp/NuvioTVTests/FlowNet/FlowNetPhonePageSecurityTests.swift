import Network
import XCTest
@testable import NuvioTV

/// Fork (FlowNet): the Newznab QR phone page's protections (`BuiltInUsenetPhonePage`): a fresh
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
        let before = FlowNetAccountContext.generation
        let observed = expectation(forNotification: FlowNetAccountContext.changedNotification, object: nil)
        FlowNetAccountContext.advance()
        wait(for: [observed], timeout: 1)
        XCTAssertNotEqual(FlowNetAccountContext.generation, before)
    }

    func testTheKeyIsComparedInConstantTimeAndExactly() {
        XCTAssertTrue(BuiltInUsenetPhonePage.constantTimeEqual("abcdefghjkmnpqrs", "abcdefghjkmnpqrs"))
        XCTAssertFalse(BuiltInUsenetPhonePage.constantTimeEqual("abcdefghjkmnpqrs", "abcdefghjkmnpqrt"))
        XCTAssertFalse(BuiltInUsenetPhonePage.constantTimeEqual("abc", "abcdefghjkmnpqrs"))
        XCTAssertFalse(BuiltInUsenetPhonePage.constantTimeEqual("", "abcdefghjkmnpqrs"))
    }
}
