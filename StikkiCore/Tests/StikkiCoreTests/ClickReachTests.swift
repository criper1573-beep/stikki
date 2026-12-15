import XCTest
@testable import StikkiCore

/// Levels measured on macOS and the ones `StickerController.applyLevel` already uses.
/// Desktop icons and a normal sticker: -2147483603. Wallpaper sits lower.
/// A normal application window is 0. Stay-on-top, above-windows, and peek use the status bar, 25.
final class ClickReachTests: XCTestCase {
    private let desktopIconLevel = -2_147_483_603
    private let wallpaperLevel = -2_147_483_625
    private let normalWindowLevel = 0
    private let statusBarLevel = 25
    private let sticker = 500
    private let finderDesktop = 33
    private let wallpaper = 41757
    private let telegram = 36086

    func testOpenDesktopClickReachesWhenTheHitIsTheFinderDesktop() {
        XCTAssertNotEqual(finderDesktop, wallpaper)
        XCTAssertNotEqual(finderDesktop, sticker)
        XCTAssertLessThan(wallpaperLevel, desktopIconLevel)
        XCTAssertTrue(StickerClick.reaches(
            stickerWindowID: sticker,
            stickerLevel: desktopIconLevel,
            topHit: finderDesktop,
            topHitLevel: desktopIconLevel
        ))
    }

    func testNormalWindowAboveTheDesktopStickerDoesNotReach() {
        XCTAssertGreaterThan(normalWindowLevel, desktopIconLevel)
        XCTAssertFalse(StickerClick.reaches(
            stickerWindowID: sticker,
            stickerLevel: desktopIconLevel,
            topHit: telegram,
            topHitLevel: normalWindowLevel
        ))
    }

    func testRaisedStickerReceivesAClickOverANormalWindow() {
        XCTAssertGreaterThan(statusBarLevel, normalWindowLevel)
        XCTAssertTrue(StickerClick.reaches(
            stickerWindowID: sticker,
            stickerLevel: statusBarLevel,
            topHit: telegram,
            topHitLevel: normalWindowLevel
        ))
    }

    func testClickOnTheStickerItselfReaches() {
        XCTAssertTrue(StickerClick.reaches(
            stickerWindowID: sticker,
            stickerLevel: desktopIconLevel,
            topHit: sticker,
            topHitLevel: desktopIconLevel
        ))
    }

    func testNothingElseHitStillReachesTheSticker() {
        XCTAssertTrue(StickerClick.reaches(
            stickerWindowID: sticker,
            stickerLevel: desktopIconLevel,
            topHit: 0,
            topHitLevel: 0
        ))
    }

    func testWallpaperBehindTheDesktopDoesNotBlock() {
        XCTAssertTrue(StickerClick.reaches(
            stickerWindowID: sticker,
            stickerLevel: desktopIconLevel,
            topHit: wallpaper,
            topHitLevel: wallpaperLevel
        ))
    }

    func testStickerMissingFromTheWindowServerDoesNotReceiveTheClick() {
        XCTAssertFalse(StickerClick.reaches(
            stickerWindowID: 0,
            stickerLevel: desktopIconLevel,
            topHit: finderDesktop,
            topHitLevel: desktopIconLevel
        ))
    }
}
