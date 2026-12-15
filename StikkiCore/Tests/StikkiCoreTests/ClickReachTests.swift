import XCTest
@testable import StikkiCore

/// Desktop stickers sit at the desktop-icon level, behind normal windows such as Finder.
/// Stay-on-top, stickers-above-windows, and peek raise the sticker to the status-bar level,
/// in front of those windows. The window server encodes that order; these cases are the
/// hit-test results it would report. Window levels themselves are not decided here.
final class ClickReachTests: XCTestCase {
    private let sticker = 5
    private let finder = 80
    private let desktop = 2

    func testCoveredStickerDoesNotReceiveTheClick() {
        XCTAssertFalse(StickerClick.reaches(stickerWindowID: sticker, topHit: finder, hitBelowSticker: desktop))
    }

    func testUncoveredStickerReceivesTheClick() {
        XCTAssertTrue(StickerClick.reaches(stickerWindowID: sticker, topHit: sticker, hitBelowSticker: desktop))
    }

    func testClickThatFallsThroughToTheDesktopStillReachesTheSticker() {
        XCTAssertTrue(StickerClick.reaches(stickerWindowID: sticker, topHit: desktop, hitBelowSticker: desktop))
    }

    func testStickerAboveWindowsReceivesTheClick() {
        XCTAssertTrue(StickerClick.reaches(stickerWindowID: sticker, topHit: sticker, hitBelowSticker: finder))
    }

    func testStickerAboveWindowsReceivesAClickReportedOnTheWindowBelow() {
        XCTAssertTrue(StickerClick.reaches(stickerWindowID: sticker, topHit: finder, hitBelowSticker: finder))
    }

    func testNothingElseHitStillReachesTheSticker() {
        XCTAssertTrue(StickerClick.reaches(stickerWindowID: sticker, topHit: 0, hitBelowSticker: 0))
    }

    func testStickerMissingFromTheWindowServerDoesNotReceiveTheClick() {
        XCTAssertFalse(StickerClick.reaches(stickerWindowID: 0, topHit: finder, hitBelowSticker: desktop))
    }

    func testCoveredStickerWithNothingBehindItDoesNotReceiveTheClick() {
        XCTAssertFalse(StickerClick.reaches(stickerWindowID: sticker, topHit: finder, hitBelowSticker: 0))
    }
}
