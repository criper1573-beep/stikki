import XCTest
@testable import StikkiCore

final class DesktopFitTests: XCTestCase {
    func testFinderDesktopIconSizeParsesAndFallsBack() {
        let parsed = FinderDesktop.metrics(from: [
            "IconViewSettings": ["iconSize": 64, "textSize": 12, "gridSpacing": 54],
        ])
        XCTAssertEqual(parsed.iconSize, 64)
        XCTAssertEqual(parsed.textSize, 12)

        let asInts = FinderDesktop.metrics(from: [
            "IconViewSettings": ["iconSize": 48, "textSize": 11],
        ])
        XCTAssertEqual(asInts.iconSize, 48)
        XCTAssertEqual(asInts.textSize, 11)

        let missing = FinderDesktop.metrics(from: nil)
        XCTAssertEqual(missing.iconSize, 64)
        XCTAssertEqual(missing.textSize, 12)

        let noIcon = FinderDesktop.metrics(from: ["IconViewSettings": ["gridSpacing": 54]])
        XCTAssertEqual(noIcon.iconSize, 64)
        XCTAssertEqual(noIcon.textSize, 12)

        XCTAssertEqual(DesktopFit.viewportSide(iconSize: 64), 116, accuracy: 0.001)
    }

    func testDesktopSizeMigrationRunsOnce() {
        let legacy = StickerRecord(
            id: "finder",
            bundleIdentifier: "com.apple.finder",
            bookmarkBase64: nil,
            appPath: "/System/Library/CoreServices/Finder.app",
            displayName: "Finder",
            side: 180,
            matchDesktop: false
        )
        let custom = StickerRecord(
            id: "small",
            bundleIdentifier: nil,
            bookmarkBase64: nil,
            appPath: "/Users/a1/Downloads",
            displayName: "Downloads",
            side: 120,
            matchDesktop: false
        )
        var config = StikkiConfig(
            stickers: [legacy, custom],
            defaultSide: 180,
            defaultMatchDesktop: false,
            didMigrateDesktopIconSize: false
        )
        XCTAssertTrue(DesktopSizeMigration.apply(&config))
        XCTAssertTrue(config.didMigrateDesktopIconSize)
        XCTAssertTrue(config.defaultMatchDesktop)
        XCTAssertTrue(config.stickers[0].matchDesktop)
        XCTAssertFalse(config.stickers[1].matchDesktop)

        config.stickers[0].matchDesktop = false
        config.stickers[0].side = 180
        XCTAssertFalse(DesktopSizeMigration.apply(&config))
        XCTAssertFalse(config.stickers[0].matchDesktop)
        XCTAssertEqual(config.stickers[0].side, 180)

        var otherDefault = StikkiConfig(defaultSide: 240, defaultMatchDesktop: false, didMigrateDesktopIconSize: false)
        otherDefault.stickers = [legacy]
        XCTAssertTrue(DesktopSizeMigration.apply(&otherDefault))
        XCTAssertFalse(otherDefault.defaultMatchDesktop)
        XCTAssertTrue(otherDefault.stickers[0].matchDesktop)
    }

    func testCaptionSitsBelowTheCharacterSquare() {
        let chrome = StickerChrome.layout(characterSide: 116, textSize: 12)
        XCTAssertEqual(chrome.label.y, 0)
        XCTAssertGreaterThanOrEqual(chrome.character.y, chrome.label.maxY)
        XCTAssertEqual(chrome.gap, 2)
        XCTAssertEqual(chrome.windowWidth, 116)
        XCTAssertEqual(chrome.windowHeight, 116 + 2 + chrome.labelHeight)
        XCTAssertGreaterThan(chrome.windowHeight, chrome.characterSide)

        let current = UnitRect(x: 100, y: 200, width: 180, height: 180)
        let next = StickerChrome.keepingCenter(current, width: chrome.windowWidth, height: chrome.windowHeight)
        XCTAssertEqual(next.midX, current.midX, accuracy: 0.001)
        XCTAssertEqual(next.midY, current.midY, accuracy: 0.001)
    }

    func testAppTargetPrefersBookmarkThenPathThenBundle() {
        let bookmark = URL(fileURLWithPath: "/Applications/Moved.app")
        let bundle = URL(fileURLWithPath: "/Applications/Telegram.app")
        let path = "/Applications/Telegram.app"

        let bookmarkWins: (String) -> Bool = { $0 == bookmark.path || $0 == path }
        XCTAssertEqual(
            AppTarget.resolve(bookmarkURL: bookmark, path: path, bundleURL: bundle, fileExists: bookmarkWins)?.path,
            bookmark.path
        )

        let pathWins: (String) -> Bool = { $0 == path }
        XCTAssertEqual(
            AppTarget.resolve(bookmarkURL: bookmark, path: path, bundleURL: bundle, fileExists: pathWins)?.path,
            path
        )

        let bundleWins: (String) -> Bool = { $0 == bundle.path }
        XCTAssertEqual(
            AppTarget.resolve(bookmarkURL: bookmark, path: "/missing/App.app", bundleURL: bundle, fileExists: bundleWins)?.path,
            bundle.path
        )

        XCTAssertNil(AppTarget.resolve(bookmarkURL: bookmark, path: "/missing", bundleURL: bundle, fileExists: { _ in false }))
        XCTAssertNil(AppTarget.resolve(bookmarkURL: nil, path: nil, bundleURL: nil, fileExists: { _ in true }))
    }

    func testOpenBouncePlaysOnlyWhenEnabledAndMotionAllowed() {
        XCTAssertEqual(ClickFeedback.choose(animationsEnabled: true, reduceMotion: false), .bounce)
        XCTAssertEqual(ClickFeedback.choose(animationsEnabled: false, reduceMotion: false), .still)
        XCTAssertEqual(ClickFeedback.choose(animationsEnabled: true, reduceMotion: true), .still)
        XCTAssertEqual(ClickFeedback.choose(animationsEnabled: false, reduceMotion: true), .still)
        XCTAssertTrue(OpenBounce.plays(animationsEnabled: true, reduceMotion: false))
        XCTAssertFalse(OpenBounce.plays(animationsEnabled: false, reduceMotion: false))
        XCTAssertFalse(OpenBounce.plays(animationsEnabled: true, reduceMotion: true))
    }
}
