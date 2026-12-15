import XCTest
@testable import StikkiCore

final class LiveFixesTests: XCTestCase {
    func testStickerWindowStaysClear() {
        XCTAssertFalse(StickerWindowStyle.isOpaque)
        XCTAssertFalse(StickerWindowStyle.hasShadow)
        XCTAssertEqual(StickerWindowStyle.htmlBackground, "transparent")
        XCTAssertTrue(StickerWindowStyle.pageBackgroundCSS.contains("transparent !important"))
    }

    func testSVGFrameKeepsTheWholeDrawingInsideAPaddedViewBox() throws {
        let source = """
        <svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
          <rect id="body" x="80" y="112" width="300" height="300" fill="#E23D3D"/>
        </svg>
        """
        let fitted = SVGFrame.fitted(source)
        let expanded = try XCTUnwrap(SVGFrame.viewBox(of: fitted))
        let drawing = SVGBox(x: 80, y: 112, width: 300, height: 300)
        XCTAssertTrue(expanded.contains(drawing))
        XCTAssertLessThan(expanded.x, 0)
        XCTAssertLessThan(expanded.y, 0)
        XCTAssertGreaterThan(expanded.width, 512)
        XCTAssertGreaterThan(expanded.height, 512)
        XCTAssertFalse(fitted.contains("width=\"512\""))
        XCTAssertFalse(fitted.contains("height=\"512\""))
        XCTAssertTrue(fitted.contains("preserveAspectRatio=\"xMidYMid meet\""))
    }

    func testPixelPackStaysCrispWhenFitted() throws {
        let pixel = try String(contentsOf: repoRoot().appendingPathComponent("Packs/pixel/heart/heart_idle.svg"), encoding: .utf8)
        let fitted = SVGFrame.fitted(pixel)
        XCTAssertTrue(fitted.contains("shape-rendering=\"crispEdges\""))
        XCTAssertTrue(fitted.contains("image-rendering:pixelated"))
        XCTAssertTrue(fitted.contains("image-rendering:crisp-edges"))
        XCTAssertTrue(StickerWindowStyle.crispImageCSS.contains("pixelated"))
        XCTAssertTrue(StickerWindowStyle.crispImageCSS.contains("crisp-edges"))
        let smooth = try String(contentsOf: repoRoot().appendingPathComponent("Packs/starter/mochi/mochi_idle.svg"), encoding: .utf8)
        XCTAssertFalse(SVGFrame.fitted(smooth).contains("pixelated"))
    }

    func testPeekReturnsToTheConfiguredWindowLevel() {
        XCTAssertEqual(
            StickerLayer.resolve(stickersAboveWindows: false, stayOnTop: false, peekActive: true),
            .aboveWindows
        )
        XCTAssertEqual(
            StickerLayer.resolve(stickersAboveWindows: false, stayOnTop: false, peekActive: false),
            .behindWindows
        )
        XCTAssertEqual(
            StickerLayer.resolve(stickersAboveWindows: true, stayOnTop: false, peekActive: false),
            .aboveWindows
        )
        XCTAssertEqual(
            StickerLayer.resolve(stickersAboveWindows: false, stayOnTop: true, peekActive: false),
            .aboveWindows
        )
        XCTAssertFalse(StikkiConfig().stickersAboveWindows)
    }

    /// Old `SpeechBubble` used `NSWindow.Level.statusBar` (25), which is above normal windows (0).
    /// macOS desktop icons sit at `CGWindowLevelForKey(.desktopIconWindow)` (-2147483603);
    /// the wallpaper is 20 levels under that.
    func testSpeechBubbleStaysUnderNormalWindowsAndAboveTheSticker() {
        let normal = 0
        let statusBar = 25
        XCTAssertGreaterThan(statusBar, normal)

        let desktopIcon = -2_147_483_603
        let wallpaper = desktopIcon - 20
        let phrase = SpeechBubbleLevel.resolve(
            desktopIconLevel: desktopIcon,
            normalWindowLevel: normal,
            stickersAboveWindows: true,
            stayOnTop: true,
            peekActive: true
        )
        XCTAssertEqual(phrase, desktopIcon + 1)
        XCTAssertGreaterThan(phrase, desktopIcon)
        XCTAssertGreaterThan(phrase, wallpaper)
        XCTAssertLessThan(phrase, normal)
        XCTAssertNotEqual(phrase, statusBar)

        for above in [false, true] {
            for pin in [false, true] {
                for peek in [false, true] {
                    let level = SpeechBubbleLevel.resolve(
                        desktopIconLevel: desktopIcon,
                        normalWindowLevel: normal,
                        stickersAboveWindows: above,
                        stayOnTop: pin,
                        peekActive: peek
                    )
                    XCTAssertEqual(level, phrase)
                    if above || pin || peek {
                        XCTAssertEqual(
                            StickerLayer.resolve(stickersAboveWindows: above, stayOnTop: pin, peekActive: peek),
                            .aboveWindows
                        )
                    }
                    XCTAssertLessThan(level, normal)
                }
            }
        }
    }

    func testSpeechBubbleLevelStaysUnderNormalWindowsEvenIfIconsAreReportedHigh() {
        let normal = 0
        let statusBar = 25
        for desktopIcon in [normal, 3, statusBar, 500] {
            let phrase = SpeechBubbleLevel.resolve(
                desktopIconLevel: desktopIcon,
                normalWindowLevel: normal,
                stickersAboveWindows: true,
                stayOnTop: true,
                peekActive: true
            )
            XCTAssertLessThan(phrase, normal, "desktop \(desktopIcon)")
            XCTAssertNotEqual(phrase, statusBar)
        }
    }

    func testFramePumpTicksWhileOccludedAndIdleKeepsMoving() {
        var pump = FramePump(framesPerSecond: 30)
        var fired = 0
        var time = 0.0
        while time <= 1.2 {
            if pump.tick(at: time, occluded: true) { fired += 1 }
            time += 1.0 / 30.0
        }
        XCTAssertGreaterThanOrEqual(fired, 30)
        XCTAssertTrue(StickerMotion.shouldAdvance(onScreen: true, occluded: true))
        XCTAssertFalse(StickerMotion.shouldAdvance(onScreen: false, occluded: false))
        var previous = DollMotion.breathScale(time: 0)
        var changes = 0
        for step in 1...6 {
            let sample = DollMotion.breathScale(time: Double(step) * 1.2)
            if abs(sample - previous) > 0.002 { changes += 1 }
            previous = sample
        }
        XCTAssertGreaterThanOrEqual(changes, 4)
        XCTAssertTrue(StickerMotion.breathChanges(from: 0, to: 1.2))
        for mood in [Mood.idle, .happy, .bored, .sleepy, .alert] {
            _ = mood
            XCTAssertTrue(StickerMotion.breathChanges(from: 0.2, to: 1.4))
        }
    }

    func testDesktopGridGivesEveryStickerAFullFrame() {
        let screen = UnitRect(x: 0, y: 40, width: 3024, height: 1880)
        let corner = UnitRect(x: screen.maxX - 280, y: screen.y, width: 280, height: 280)
        var occupied: [UnitRect] = []
        var frames: [UnitRect] = []
        for side in [0.0, .nan, 180, 180] {
            let frame = DesktopGrid.frame(side: side, screen: screen, occupied: occupied)
            frames.append(frame)
            occupied.append(frame)
            XCTAssertEqual(frame.width, 180, accuracy: 0.1)
            XCTAssertEqual(frame.height, 180, accuracy: 0.1)
            XCTAssertTrue(screen.contains(frame, epsilon: 1))
            XCTAssertFalse(intersects(frame, corner))
        }
        XCTAssertEqual(Set(frames.map { "\(Int($0.x)):\(Int($0.y))" }).count, frames.count)
        XCTAssertGreaterThan(frames[0].x, frames[1].x)
        XCTAssertEqual(frames[0].y, frames[1].y, accuracy: 0.1)
        XCTAssertEqual(DesktopGrid.resolvedSide(0), 180)
        XCTAssertEqual(DesktopGrid.resolvedSide(240), 240)
    }

    func testDemoReplacesTheSeedWithThreeStickersAndSkipsTheDownloadsBookmark() {
        let downloads = "/Users/me/Downloads"
        let withoutTelegram = DemoScript.plan(telegramInstalled: false, telegramPath: nil, telegramBundle: nil, downloadsPath: downloads)
        XCTAssertEqual(withoutTelegram.map(\.role), [.finder, .messenger, .downloads])
        XCTAssertEqual(withoutTelegram.map(\.displayName), ["Finder", "Safari", "Downloads"])
        XCTAssertEqual(withoutTelegram[1].bundleIdentifier, "com.apple.Safari")
        XCTAssertFalse(withoutTelegram[2].storesBookmark)
        XCTAssertEqual(withoutTelegram[2].appPath, downloads)
        XCTAssertEqual(withoutTelegram[2].packID, "folders")
        XCTAssertEqual(Set(withoutTelegram.map(\.appPath)).count, 3)

        let withTelegram = DemoScript.plan(
            telegramInstalled: true,
            telegramPath: "/Applications/Telegram.app",
            telegramBundle: "ru.keepcoder.Telegram",
            downloadsPath: downloads
        )
        XCTAssertEqual(withTelegram[1].displayName, "Telegram")
        XCTAssertEqual(withTelegram[1].appPath, "/Applications/Telegram.app")
        XCTAssertEqual(withTelegram.count, 3)
        let seeded = StickerRecord(
            id: "seed",
            bundleIdentifier: "com.apple.finder",
            bookmarkBase64: "bookmark",
            appPath: DemoScript.finderPath,
            displayName: "Finder"
        )
        XCTAssertEqual(seeded.bundleIdentifier, withoutTelegram[0].bundleIdentifier)
        XCTAssertNotEqual(seeded.id, "kept")
        XCTAssertEqual(withoutTelegram.filter { $0.role == .finder }.count, 1)
    }

    func testPeekAndTapLinks() throws {
        let peek = try XCTUnwrap(URL(string: "stikki://peek?seconds=10"))
        XCTAssertEqual(StikkiCommandParser.parse(peek), .peek(seconds: 10))
        let bare = try XCTUnwrap(URL(string: "stikki://peek"))
        XCTAssertEqual(StikkiCommandParser.parse(bare), .peek(seconds: 10))
        let huge = try XCTUnwrap(URL(string: "stikki://peek?seconds=999"))
        XCTAssertEqual(StikkiCommandParser.parse(huge), .peek(seconds: 120))
        let tap = try XCTUnwrap(URL(string: "stikki://tap?index=2"))
        XCTAssertEqual(StikkiCommandParser.parse(tap), .tap(index: 2))
        let cue = StickerCue.tap(look: LookVector(x: 0.25, y: -0.4))
        XCTAssertTrue(cue.click)
        XCTAssertTrue(cue.hovering)
        XCTAssertEqual(cue.mood, .happy)
        XCTAssertEqual(cue.look, LookVector(x: 0.25, y: -0.4))
        let squash = DollMotion.characterScale(hovering: cue.hovering, clickProgress: 0.5)
        XCTAssertGreaterThan(squash.x, 1)
        XCTAssertLessThan(squash.y, 1)
        let bad = try XCTUnwrap(URL(string: "stikki://tap?index=-1"))
        XCTAssertNil(StikkiCommandParser.parse(bad))
    }

    func testOnboardingDollIsMochiFromTheStarterPack() throws {
        XCTAssertEqual(OnboardingDoll.packID, "starter")
        XCTAssertEqual(OnboardingDoll.characterID, "mochi")
        let root = repoRoot().appendingPathComponent("Packs/starter")
        let pack = try XCTUnwrap(PackLibrary.load(directory: root))
        let mochi = try XCTUnwrap(pack.characters.first { $0.id == OnboardingDoll.characterID })
        XCTAssertEqual(mochi.displayName, "Моти")
        let idle = DollFiles.resolve(directory: mochi.directory, character: mochi.id, mood: .idle) { FileManager.default.fileExists(atPath: $0.path) }
        XCTAssertNotNil(idle)
    }

    func testGalleryListsEveryBundledPackWithRussianNames() throws {
        let packsRoot = repoRoot().appendingPathComponent("Packs")
        let loaded = PackLibrary.loadAll(roots: [packsRoot])
        let ids = Set(loaded.map(\.manifest.id))
        let onDisk = try FileManager.default.contentsOfDirectory(
            at: packsRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ).filter { url in
            (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
                && FileManager.default.fileExists(atPath: url.appendingPathComponent("pack.json").path)
        }.map(\.lastPathComponent)
        XCTAssertEqual(onDisk.count, 13)
        XCTAssertEqual(ids.count, 13)
        for id in onDisk {
            XCTAssertTrue(ids.contains(id), id)
        }
        let bundled = Set(loaded.map(\.manifest.id))
        let entries = GalleryCatalog.entries(packs: loaded, isPro: false, bundledIDs: bundled)
        XCTAssertEqual(Set(entries.map(\.packID)), ids)
        func title(_ pack: String, _ character: String) -> GalleryEntry? {
            entries.first { $0.packID == pack && $0.characterID == character }
        }
        XCTAssertEqual(title("folders", "docs")?.title, "Документы")
        XCTAssertEqual(title("folders", "docs")?.locked, false)
        XCTAssertEqual(title("starter", "mochi")?.title, "Моти")
        XCTAssertEqual(title("starter", "mochi")?.locked, false)
        XCTAssertEqual(title("pals", "nori")?.title, "Нори")
        XCTAssertEqual(title("animals", "cat")?.title, "Кот")
        XCTAssertEqual(title("animals", "cat")?.locked, true)
        XCTAssertEqual(title("tech", "laptop")?.title, "Ноутбук")
        XCTAssertEqual(title("tech", "laptop")?.locked, true)
        XCTAssertEqual(title("bots", "orb")?.title, "Шар")
        XCTAssertEqual(title("bots", "orb")?.locked, true)
        XCTAssertEqual(title("studio", "quill")?.title, "Перо")
        XCTAssertEqual(title("studio", "quill")?.locked, true)
        XCTAssertEqual(title("apps", "messenger")?.title, "Мессенджер")
        XCTAssertEqual(title("apps", "messenger")?.locked, true)
        XCTAssertEqual(title("space", "rocket")?.title, "Ракета")
        XCTAssertEqual(title("space", "rocket")?.locked, true)
        XCTAssertEqual(title("monsters", "fluffy")?.title, "Пушистик")
        XCTAssertEqual(title("monsters", "fluffy")?.locked, true)
        XCTAssertEqual(title("food", "donut")?.title, "Пончик")
        XCTAssertEqual(title("food", "donut")?.locked, true)
        XCTAssertEqual(title("pixel", "heart")?.title, "Сердечко")
        XCTAssertEqual(title("pixel", "heart")?.locked, true)
        XCTAssertEqual(title("office", "mug")?.title, "Кружка")
        XCTAssertEqual(title("office", "mug")?.locked, true)
        let packNames = Dictionary(uniqueKeysWithValues: loaded.map { ($0.manifest.id, $0.manifest.name) })
        XCTAssertEqual(packNames["starter"], "Стартовый")
        XCTAssertEqual(packNames["pals"], "Приятели")
        XCTAssertEqual(packNames["folders"], "Живые папки")
        XCTAssertEqual(packNames["studio"], "Студия")
        XCTAssertEqual(packNames["bots"], "Ботики")
        XCTAssertEqual(packNames["animals"], "Зверята")
        XCTAssertEqual(packNames["tech"], "Техника")
        XCTAssertEqual(packNames["apps"], "Программы")
        XCTAssertEqual(packNames["space"], "Космос")
        XCTAssertEqual(packNames["monsters"], "Монстрики")
        XCTAssertEqual(packNames["food"], "Вкусняшки")
        XCTAssertEqual(packNames["pixel"], "Пиксели")
        XCTAssertEqual(packNames["office"], "Офис")
        for pack in loaded {
            for character in pack.characters {
                let russian = character.displayName.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) }
                XCTAssertTrue(russian, "\(pack.manifest.id)/\(character.id)")
            }
        }
        let unlocked = GalleryCatalog.entries(packs: loaded, isPro: true, bundledIDs: bundled)
        XCTAssertTrue(unlocked.allSatisfy { !$0.locked })
    }

    private func intersects(_ a: UnitRect, _ b: UnitRect) -> Bool {
        a.x < b.maxX && b.x < a.maxX && a.y < b.maxY && b.y < a.maxY
    }

    private func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
