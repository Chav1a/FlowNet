import XCTest
@testable import NuvioTV

/// `DebridVideo`'s sample detection, which Usenet releases use (`UsenetRelease`). Fork (FlowNet TV):
/// the debrid file selection these assertions came from is removed with the debrid integrations.
final class DebridVideoTests: XCTestCase {
    func testWordsContainingSampleAreNotSamples() {
        XCTAssertFalse(DebridVideo.isSample("Samples.Of.Life.S01E01.mkv"))
        XCTAssertFalse(DebridVideo.isSample("Resampled.Audio.mkv"))
        XCTAssertTrue(DebridVideo.isSample("show.s01e01.SAMPLE.mkv"))
    }

    func testSampleInEpisodeTitleDoesNotHideTheFullFile() {
        XCTAssertFalse(DebridVideo.isSample("Sample.of.Life/Sample.of.Life.S01E05.1080p.mkv"))
        XCTAssertTrue(DebridVideo.isSample("Sample.of.Life/Sample.of.Life.S01E05.sample.mkv"))
        XCTAssertTrue(DebridVideo.isSample("Sample/Show.S01E05.mkv"))
        XCTAssertTrue(DebridVideo.isSample("Show.S01E05.1080p-GRP-sample.mkv"))
    }

    func testPlayableExtensions() {
        XCTAssertTrue(DebridVideo.isPlayable("Movie.2160p.Remux.mkv"))
        XCTAssertTrue(DebridVideo.isPlayable("Disc.IMG"))
        XCTAssertFalse(DebridVideo.isPlayable("Movie.nfo"))
    }
}
