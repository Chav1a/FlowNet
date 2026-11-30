import XCTest
import UIKit
@testable import NuvioTV

/// A live request on MPV must start once and play. Starting playback calls
/// `playPlayback()`; when that reloaded every live stream, a channel restarted
/// its load hundreds of times and never played.
@MainActor
final class MPVLiveStreamStartupTests: XCTestCase {
    func testLiveRequestStartsPlayingInsteadOfReloading() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("nuvio-mpv-live-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent("live.mp4")
        try XCTUnwrap(Data(base64Encoded: Self.fixture, options: .ignoreUnknownCharacters)).write(to: fileURL)

        let controller = MPVPlayerViewController()
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer {
            controller.destroyPlayer()
            window.isHidden = true
            window.rootViewController = nil
            try? FileManager.default.removeItem(at: directory)
        }

        controller.load(PlaybackLoadRequest(videoURL: fileURL, isLiveStream: true, autoplay: true))

        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline, !controller.isPlayerPlaying {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertTrue(controller.isPlayerPlaying, "The live request should play, not reload on start")
    }

    func testLiveStreamGetsItsVideoBackAfterTheBackground() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("nuvio-mpv-live-wake-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent("live.mp4")
        try XCTUnwrap(Data(base64Encoded: Self.fixture, options: .ignoreUnknownCharacters)).write(to: fileURL)

        let controller = MPVPlayerViewController()
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer {
            controller.destroyPlayer()
            window.isHidden = true
            window.rootViewController = nil
            try? FileManager.default.removeItem(at: directory)
        }

        controller.load(PlaybackLoadRequest(videoURL: fileURL, isLiveStream: true, autoplay: true))
        var deadline = Date().addingTimeInterval(5)
        while Date() < deadline, !controller.isPlayerPlaying { try? await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertTrue(controller.isPlayerPlaying)

        let center = NotificationCenter.default
        center.post(name: UIApplication.willResignActiveNotification, object: nil)
        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        try? await Task.sleep(nanoseconds: 500_000_000)
        print("[LiveWake] vid in background: \(controller.videoTrackSelectionForTesting ?? "nil")")
        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)

        deadline = Date().addingTimeInterval(5)
        while Date() < deadline { try? await Task.sleep(nanoseconds: 100_000_000) }
        let vid = controller.videoTrackSelectionForTesting
        print("[LiveWake] vid after return: \(vid ?? "nil") playing=\(controller.isPlayerPlaying)")
        XCTAssertNotEqual(vid, "no", "Video must be re-enabled after returning from the background")
    }

    // FlowNet TV: cover overlapping player teardown and the next player's suspension.
    func testLivePlayerHandoffAcrossBackgroundRestoresVideo() async throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("live-handoff-\(UUID().uuidString).mp4")
        try XCTUnwrap(Data(base64Encoded: Self.fixture, options: .ignoreUnknownCharacters)).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        let request = PlaybackLoadRequest(videoURL: file, isLiveStream: true, autoplay: true)
        // Diagnostics only (FlowNet, CI timing investigation): when each step happened, recorded as
        // XCTest activities the result bundle keeps for passing and failing runs alike. The waits
        // and assertions below are unchanged.
        func start(_ controller: MPVPlayerViewController, in window: UIWindow, label: String,
                   createdAt: Date, expecting description: String = "First live video frame",
                   timeout: TimeInterval = 5) async {
            let timeline = MPVStartupTimeline(label: label, createdAt: createdAt)
            let ready = expectation(description: description)
            controller.onFirstFrameReady = { timeline.firstFrameAt = Date(); ready.fulfill() }
            window.rootViewController = controller
            window.makeKeyAndVisible()
            timeline.loadAt = Date()
            controller.load(request)
            let watcher = timeline.watch(controller)
            await fulfillment(of: [ready], timeout: timeout)
            watcher.cancel()
            controller.onFirstFrameReady = nil
            timeline.record(controller)
        }

        // Cold renderer warm-up, measured on its own. The process's first MPV start also sets up
        // the renderer (MoltenVK/Vulkan device, libplacebo, shader compilation into Metal): on CI it
        // took about 2.6 s, against 0.36 s warm and 0.23 s for the restore (run 46366806963), and
        // sometimes passed 5 s. The handoff below is about teardown and background restoration, so
        // it runs on a warm renderer with its original 5 s deadlines. 20 s for the cold start is
        // about 7.5 times that measurement: it absorbs slow shared CI machines, and a renderer that
        // never produces a frame still fails here.
        do {
            let warmUpCreatedAt = Date()
            let warmUp = MPVPlayerViewController()
            let warmUpWindow = UIWindow(frame: UIScreen.main.bounds)
            await start(warmUp, in: warmUpWindow, label: "warm-up", createdAt: warmUpCreatedAt,
                        expecting: "Cold renderer warm-up first frame", timeout: 20)
            // Gone before the handoff: no player, layer or observer of it is left to react to the
            // background and foreground notifications below.
            warmUp.destroyPlayer()
            warmUpWindow.isHidden = true
            warmUpWindow.rootViewController = nil
        }

        let previousCreatedAt = Date()
        let previous = MPVPlayerViewController()
        let previousWindow = UIWindow(frame: UIScreen.main.bounds)
        let currentCreatedAt = Date()
        let current = MPVPlayerViewController()
        let currentWindow = UIWindow(frame: UIScreen.main.bounds)
        defer {
            current.destroyPlayer()
            currentWindow.isHidden = true
            currentWindow.rootViewController = nil
        }
        await start(previous, in: previousWindow, label: "previous", createdAt: previousCreatedAt)
        await start(current, in: currentWindow, label: "current", createdAt: currentCreatedAt)
        previous.destroyPlayer()
        previousWindow.isHidden = true
        previousWindow.rootViewController = nil

        let center = NotificationCenter.default
        center.post(name: UIApplication.willResignActiveNotification, object: nil)
        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertEqual(current.videoTrackSelectionForTesting, "no")

        let restoreTimeline = MPVStartupTimeline(label: "current-after-foreground", createdAt: currentCreatedAt)
        let restored = expectation(description: "Live video frame after foreground reload")
        current.onFirstFrameReady = { restoreTimeline.firstFrameAt = Date(); restored.fulfill() }
        restoreTimeline.loadAt = Date()
        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        let restoreWatcher = restoreTimeline.watch(current)
        await fulfillment(of: [restored], timeout: 5)
        restoreWatcher.cancel()
        current.onFirstFrameReady = nil
        restoreTimeline.record(current)
        XCTAssertNotEqual(try XCTUnwrap(current.videoTrackSelectionForTesting), "no")
    }

    /// FlowNet, diagnostics only: the timeline of one player start (or the foreground restore) in
    /// this test process, so CI shows whether a late first frame is a cold renderer start. Times are
    /// milliseconds from `load` (or from posting the foreground notifications); "none" means not
    /// within the wait. `renderer` is cold for the process's first MPV start, warm afterwards.
    @MainActor
    private final class MPVStartupTimeline {
        private static var startsInProcess = 0

        let label: String
        let createdAt: Date
        let renderer: String
        var loadAt = Date()
        var playingAt: Date?
        var firstFrameAt: Date?

        init(label: String, createdAt: Date) {
            self.label = label
            self.createdAt = createdAt
            renderer = Self.startsInProcess == 0 ? "cold" : "warm"
            Self.startsInProcess += 1
        }

        /// Notes when the player first reports playing, while the test waits.
        func watch(_ controller: MPVPlayerViewController) -> Task<Void, Never> {
            Task { @MainActor in
                while !Task.isCancelled, playingAt == nil {
                    if controller.isPlayerPlaying { playingAt = Date() }
                    try? await Task.sleep(nanoseconds: 25_000_000)
                }
            }
        }

        func record(_ controller: MPVPlayerViewController) {
            func ms(_ date: Date?) -> String {
                date.map { String(Int(($0.timeIntervalSince(loadAt) * 1000).rounded())) } ?? "none"
            }
            let info = controller.playbackDebugInfo
            let size = controller.videoFrameSize
            let summary = "[MPVTiming] \(label) renderer=\(renderer)"
                + " created_to_load_ms=\(Int((loadAt.timeIntervalSince(createdAt) * 1000).rounded()))"
                + " load_to_playing_ms=\(ms(playingAt)) load_to_first_frame_ms=\(ms(firstFrameAt))"
                + " playing=\(controller.isPlayerPlaying) pipeline=\(info.pipeline)"
                + " resolution=\(info.resolution) frame=\(Int(size.width))x\(Int(size.height))"
                + " vid=\(controller.videoTrackSelectionForTesting ?? "nil")"
            print(summary)
            XCTContext.runActivity(named: summary) { _ in }
        }
    }

    // 6-second 64x36 H.264/AAC clip, embedded so the test needs no network.
    private static let fixture = """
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
ZXNkcwAAAAADgICAJQACAASAgIAXQBUAAAAAAB9AAAACyQWAgIAFE4hW5QAGgICAAQIAAAAUYnRy
dAAAAAAAAB9AAAACyQAAACBzdHRzAAAAAAAAAAIAAACCAAAEAAAAAAEAAADMAAABAHN0c2MAAAAA
AAAAFAAAAAEAAAABAAAAAQAAAAIAAAADAAAAAQAAAAMAAAACAAAAAQAAAAgAAAADAAAAAQAAAAkA
AAACAAAAAQAAAA8AAAADAAAAAQAAABAAAAACAAAAAQAAABUAAAADAAAAAQAAABYAAAACAAAAAQAA
ABwAAAADAAAAAQAAAB0AAAACAAAAAQAAACIAAAADAAAAAQAAACMAAAACAAAAAQAAACkAAAADAAAA
AQAAACoAAAACAAAAAQAAAC8AAAADAAAAAQAAADAAAAACAAAAAQAAADYAAAADAAAAAQAAADcAAAAC
AAAAAQAAADsAAAAHAAAAAQAAAiBzdHN6AAAAAAAAAAAAAACDAAAAEwAAAAQAAAAEAAAABAAAAAQA
AAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAA
AAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAA
BAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAE
AAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQA
AAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAA
AAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAA
BAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAE
AAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQA
AAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAAEAAAABAAAAAQAAAD8c3RjbwAA
AAAAAAA7AAAPIQAAD0EAAA9aAAAPbwAAD4QAAA+ZAAAPrgAAD8MAAA/cAAAP9wAAEAwAABAhAAAQ
NgAAEEsAABBgAAAQeQAAEI4AABCjAAAQvwAAENQAABDpAAARAgAAERcAABEsAAARQQAAEVYAABFr
AAARiQAAEaIAABG3AAARzAAAEeEAABH2AAASCwAAEiQAABI5AAASWAAAEm0AABKCAAASlwAAEqwA
ABLFAAAS2gAAEu8AABMEAAATJQAAEzoAABNTAAATaAAAE30AABOSAAATpwAAE7wAABPRAAAT+AAA
FA0AABQiAAAUNwAAFEwAAAAac2dwZAEAAAByb2xsAAAAAgAAAAH//wAAABxzYmdwAAAAAHJvbGwA
AAABAAAAgwAAAAEAAABhdWR0YQAAAFltZXRhAAAAAAAAACFoZGxyAAAAAAAAAABtZGlyYXBwbAAA
AAAAAAAAAAAAACxpbHN0AAAAJKl0b28AAAAcZGF0YQAAAAEAAAAATGF2ZjYzLjEuMTAyAAAACGZy
ZWUAAAgnbWRhdAAAAq4GBf//qtxF6b3m2Ui3lizYINkj7u94MjY0IC0gY29yZSAxNjUgcjMyMjIg
YjM1NjA1YSAtIEguMjY0L01QRUctNCBBVkMgY29kZWMgLSBDb3B5bGVmdCAyMDAzLTIwMjUgLSBo
dHRwOi8vd3d3LnZpZGVvbGFuLm9yZy94MjY0Lmh0bWwgLSBvcHRpb25zOiBjYWJhYz0xIHJlZj0x
NiBkZWJsb2NrPTE6MDowIGFuYWx5c2U9MHgzOjB4MTMzIG1lPXVtaCBzdWJtZT0xMCBwc3k9MSBw
c3lfcmQ9MS4wMDowLjAwIG1peGVkX3JlZj0xIG1lX3JhbmdlPTI0IGNocm9tYV9tZT0xIHRyZWxs
aXM9MiA4eDhkY3Q9MSBjcW09MCBkZWFkem9uZT0yMSwxMSBmYXN0X3Bza2lwPTEgY2hyb21hX3Fw
X29mZnNldD0tMiB0aHJlYWRzPTEgbG9va2FoZWFkX3RocmVhZHM9MSBzbGljZWRfdGhyZWFkcz0w
IG5yPTAgZGVjaW1hdGU9MSBpbnRlcmxhY2VkPTAgYmx1cmF5X2NvbXBhdD0wIGNvbnN0cmFpbmVk
X2ludHJhPTAgYmZyYW1lcz04IGJfcHlyYW1pZD0yIGJfYWRhcHQ9MiBiX2JpYXM9MCBkaXJlY3Q9
MyB3ZWlnaHRiPTEgb3Blbl9nb3A9MCB3ZWlnaHRwPTIga2V5aW50PTYwIGtleWludF9taW49NiBz
Y2VuZWN1dD00MCBpbnRyYV9yZWZyZXNoPTAgcmNfbG9va2FoZWFkPTYwIHJjPWNyZiBtYnRyZWU9
MSBjcmY9NDUuMCBxY29tcD0wLjYwIHFwbWluPTAgcXBtYXg9NjkgcXBzdGVwPTQgaXBfcmF0aW89
MS40MCBhcT0xOjEuMDAAgAAAABVliIEAAn/+wGnfx8c3B/Y4TXmckA0AAAAJQZoJLYgn/wQ83ABM
YXZjNjMuMS4xMDIAAjBADgAAAAlBnhCHEEP/YkEBGCAHARggBwEYIAcAAAAJAZ4YJohv/3NAARgg
BwEYIAcAAAAJAZ4YRohv/3NBARggBwEYIAcAAAAJAZ4YZohv/3NBARggBwEYIAcAAAAJAZ4YrUhv
/3NBARggBwEYIAcAAAAJAZ4YzUhv/3NBARggBwEYIAcAAAAJAZ4Y7Uhv/3NAARggBwEYIAcBGCAH
AAAACQGeGQ1Ib/9zQAEYIAcBGCAHAAAAD0GaGkk1AgLRMpgQT/8EPQEYIAcBGCAHAAAACUGeIaXE
EP9iQAEYIAcBGCAHAAAACQGeKUWiG/9zQAEYIAcBGCAHAAAACQGeKWWiG/9zQQEYIAcBGCAHAAAA
CQGeKYWiG/9zQQEYIAcBGCAHAAAACQGeKcySG/9zQQEYIAcBGCAHARggBwAAAAkBninskhv/c0AB
GCAHARggBwAAAAkBnioMkhv/c0ABGCAHARggBwAAAAkBnioskhv/c0EBGCAHARggBwAAABBBmitp
tQIC2tEymAEE/wQ8ARggBwEYIAcAAAAJQZ4yxLEEP2JAARggBwEYIAcAAAAJAZ46ZKiG/3NBARgg
BwEYIAcBGCAHAAAACQGeOoSohv9zQAEYIAcBGCAHAAAACQGeOqSohv9zQQEYIAcBGCAHAAAACQGe
OuzSG/9zQQEYIAcBGCAHAAAACQGeOwzSG/9zQAEYIAcBGCAHAAAACQGeOyzSG/9zQQEYIAcBGCAH
AAAACQGeO0zSG/9zQAEYIAcBGCAHAAAAEkGaPIiNQIC2trRMpgAEEv8F9QEYIAcBGCAHARggBwAA
AAlBnkPk8QQ/YkEBGCAHARggBwAAAAkBnkuE6Ib/c0ABGCAHARggBwAAAAkBnkuk6Ib/c0ABGCAH
ARggBwAAAAkBnkvE6Ib/c0EBGCAHARggBwAAAAkBnkwMRIb/c0ABGCAHARggBwAAAAkBnkwsRIb/
c0EBGCAHARggBwEYIAcAAAAJAZ5MTESG/3NAARggBwEYIAcAAAAJAZ5MbESG/3NBARggBwEYIAcA
AAATQZpNqK1AgLa2trRMpgAAQS8F9QEYIAcBGCAHAAAACUGeVQRMQQ9iQQEYIAcBGCAHAAAACQGe
XKRKIb9zQQEYIAcBGCAHAAAACQGeXMRKIb9zQAEYIAcBGCAHAAAACQGeXORKIb9zQAEYIAcBGCAH
ARggBwAAAAkBnl0sVIb/c0EBGCAHARggBwAAAAkBnl1MVIb/c0ABGCAHARggBwAAAAkBnl1sVIb/
c0ABGCAHARggBwAAAAkBnl2MVIb/c0EBGCAHARggBwAAABVBml7IzUCAtra2trRMpgAABBD/CvkB
GCAHARggBwAAAAlBnmYkXEEPYkEBGCAHARggBwEYIAcAAAAJAZ5txFohv3NAARggBwEYIAcAAAAJ
AZ5t5Fohv3NAARggBwEYIAcAAAAJAZ5uBFohv3NBARggBwEYIAcAAAAJAZ5uTGSG/3NAARggBwEY
IAcAAAAJAZ5ubGSG/3NAARggBwEYIAcAAAAJAZ5ujGSG/3NBARggBwEYIAcAAAAJAZ5urGSG/3NA
ARggBwEYIAcBGCAHAAAAF0Gab2jtQIC2tra2trRMpgAAAwBDfxgRARggBwEYIAcAAAAJQZ53BGxD
/2RBARggBwEYIAcAAAAJAZ5+5Gohv3NAARggBwEYIAcAAAAJAZ5/LHSG/3NBARggBwEYIAcAAAAJ
AZ5/THSG/3NAARggBwEYIAcBGCAHARggBwEYIAcBGCAHARggBw==
"""
}
