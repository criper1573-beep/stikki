import XCTest
@testable import StikkiCore

final class ReleaseLimitTests: XCTestCase {
    func testDeletingAStickerFreesTheFreeSlot() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try ConfigStore(directory: directory, isPro: false)
        for index in 0..<3 { try store.add(sample(index)) }
        XCTAssertThrowsError(try store.add(sample(3))) { error in
            XCTAssertEqual(error as? ConfigError, .freeLimitReached(3))
        }
        try store.remove(id: "id-1")
        XCTAssertEqual(store.config.stickers.count, 2)
        try store.add(sample(3))
        XCTAssertEqual(store.config.stickers.count, 3)
    }

    func testProRemovesTheCeilingThatStopsDevUnlimited() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try ConfigStore(directory: directory, isPro: true)
        for index in 0..<12 { try store.add(sample(index)) }
        XCTAssertEqual(store.config.stickers.count, 12)
        XCTAssertGreaterThan(StickerLimits.maximum(isPro: true), StickerLimits.maxStickers)
    }

    func testOldConfigWithoutNewKeysStillLoads() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let json = """
        {"boredAfterSeconds":120,"happyAfterLaunchSeconds":8,"launchAtLogin":false,"neglectedAfterSeconds":7200,"pauseInFullScreen":false,"pauseOnBattery":false,"sleepyAfterSeconds":600,"stickers":[{"appPath":"/Applications/Mail.app","bundleIdentifier":"com.apple.mail","displayName":"Почта","id":"old","side":180,"stayOnTop":false,"character":{"kind":"vectorDoll","path":"mochi"}}],"version":1}
        """
        try Data(json.utf8).write(to: directory.appendingPathComponent("config.json"))
        let store = try ConfigStore(directory: directory)
        XCTAssertEqual(store.config.stickers.count, 1)
        XCTAssertEqual(store.config.stickers[0].targetKind, .application)
        XCTAssertFalse(store.config.stickers[0].pinned)
        XCTAssertEqual(store.config.stickers[0].character.packID, nil)
        XCTAssertTrue(store.config.openingAnimationsEnabled)
    }

    private func sample(_ index: Int) -> StickerRecord {
        StickerRecord(id: "id-\(index)", bundleIdentifier: "example.app.\(index)", bookmarkBase64: nil, appPath: nil, displayName: "App \(index)")
    }
}

final class LicenseTests: XCTestCase {
    func testSHA512OfABC() {
        let digest = SHA512Hash.digest(Array("abc".utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(hex, "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f")
    }

    func testRFC8032Vector() {
        let key = [UInt8](hexString: "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a")
        let signature = [UInt8](hexString: "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b")
        XCTAssertTrue(Ed25519.verify(message: [], signature: signature, publicKey: key))
        var forged = signature
        forged[0] ^= 1
        XCTAssertFalse(Ed25519.verify(message: [], signature: forged, publicKey: key))
    }

    /// Signed by the test keypair below, not by the production seed.
    func testValidProKeyAndForgedKey() {
        let key = "WceYUwNbeZu00gsHAy+sXwUhRqQKi4oL5zy/GSoKp7k="
        let token = "STIKKI1.eyJlbWFpbCI6InRlc3RlckBzdGlra2kucnUiLCJpc3N1ZWQiOiIyMDI2LTEyLTA4IiwidGllciI6InBybyJ9.P4xHUVueUa9iMtM1IucXCd5FVQ5x3CO34OBbJhwxgaxQVLq3g2tVn_29odX04p5IHOBJoStyhJnfF-Hw_W8eAg"
        let license = LicenseVerifier.verify(token, publicKeyBase64: key)
        XCTAssertEqual(license?.email, "tester@stikki.ru")
        XCTAssertEqual(license?.tier, .pro)
        XCTAssertEqual(license?.issued, "2026-12-08")
        let forged = "STIKKI1.eyJlbWFpbCI6InRlc3RlckBzdGlra2kucnUiLCJpc3N1ZWQiOiIyMDI2LTEyLTA4IiwidGllciI6InBybyJ9.P4xHUVueUa9iMtM1IucXCd5FVQ5x3CO34OBbJhwxgaxQVLq3g2tVn_29odX04p5IHOBJoStyhJnfF-Hw_W8eAa"
        XCTAssertNil(LicenseVerifier.verify(forged, publicKeyBase64: key))
        let extended = "STIKKI1.eyJlbWFpbCI6ImJ1eWVyQHN0aWtraS5ydSIsImlzc3VlZCI6IjIwMjYtMTItMDgiLCJ0aWVyIjoiZXh0ZW5kZWQifQ.D2LyaJOD2eD6urnPMfpHc8YHO-ZK1WxSGH2puFn1TN60biykjavhRbszumuUp6lvW1jF1c0ep5SKefIrCh0MDg"
        XCTAssertEqual(LicenseVerifier.verify(extended, publicKeyBase64: key)?.tier, .extended)
        XCTAssertNil(LicenseVerifier.verify("STIKKI1.not-json.aaaa", publicKeyBase64: key))
        XCTAssertNil(LicenseVerifier.verify(token))
    }
}

final class CategoryAndOpeningTests: XCTestCase {
    func testTableMapsBundleIDsOntoTheFourteenAnimations() {
        let rows: [(String, AppCategory, OpeningAnimation)] = [
            ("ru.keepcoder.Telegram", .messengers, .airplane),
            ("com.tdesktop.Telegram", .messengers, .airplane),
            ("net.whatsapp.WhatsApp", .messengers, .airplane),
            ("com.apple.Safari", .browsers, .globe),
            ("com.google.Chrome", .browsers, .globe),
            ("ru.yandex.desktop.yandex-browser", .browsers, .globe),
            ("com.apple.finder", .files, .magnifier),
            ("com.microsoft.Word", .office, .sheet),
            ("com.microsoft.Excel", .office, .sheet),
            ("com.anthropic.claudefordesktop", .ai, .spark),
            ("com.lemon.lvoverseas", .video, .clapper),
            ("com.spotify.client", .music, .note),
            ("com.microsoft.VSCode", .code, .code),
            ("com.apple.Notes", .notes, .pencil),
            ("us.zoom.xos", .calls, .handset),
            ("com.figma.Desktop", .photo, .brush),
            ("com.apple.mail", .mail, .envelope),
            ("com.valvesoftware.steam", .games, .gamepad),
            ("com.aone.keka", .utilities, .wrench),
        ]
        for row in rows {
            let category = CategoryTable.category(bundleIdentifier: row.0, displayName: nil)
            XCTAssertEqual(category, row.1, row.0)
            XCTAssertEqual(OpeningAnimation.automatic(for: category), row.2, row.0)
        }
        XCTAssertEqual(OpeningAnimation.automatic(for: .other), .rocket)
    }

    func testNamesCoverProgramsWithoutABundleID() {
        XCTAssertEqual(CategoryTable.category(bundleIdentifier: nil, displayName: "MAX"), .messengers)
        XCTAssertEqual(CategoryTable.category(bundleIdentifier: nil, displayName: "Telegram.app"), .messengers)
        XCTAssertEqual(CategoryTable.category(bundleIdentifier: nil, displayName: "VK"), .messengers)
        XCTAssertEqual(CategoryTable.category(bundleIdentifier: nil, displayName: "Яндекс Браузер"), .browsers)
        XCTAssertEqual(CategoryTable.category(bundleIdentifier: nil, displayName: "Яндекс Музыка"), .music)
        XCTAssertEqual(CategoryTable.category(bundleIdentifier: nil, displayName: "МойОфис"), .office)
        XCTAssertEqual(CategoryTable.category(bundleIdentifier: nil, displayName: "1С:Предприятие"), .office)
        XCTAssertEqual(CategoryTable.category(bundleIdentifier: nil, displayName: "Cursor"), .code)
        XCTAssertEqual(CategoryTable.category(bundleIdentifier: nil, displayName: "ChatGPT"), .ai)
        XCTAssertEqual(CategoryTable.category(bundleIdentifier: nil, displayName: "Claude"), .ai)
        XCTAssertEqual(CategoryTable.category(bundleIdentifier: "com.unknown.app", displayName: "Cursor"), .code)
    }

    func testSuggestionPicksAnAvailableCharacter() {
        XCTAssertEqual(CategoryTable.suggest(category: .code, available: ["mochi", "boxy", "fuzz"]), "boxy")
        XCTAssertEqual(CategoryTable.suggest(category: .messengers, available: ["mochi"]), "mochi")
    }

    func testOpeningDoesNotBlockAndNoneIsInstant() {
        let from = LookPoint(x: 10, y: 10)
        let to = LookPoint(x: 400, y: 300)
        for kind in OpeningAnimation.allCases where kind != .none {
            let shot = OpeningPlanner.shot(kind: kind, from: from, to: to, enabled: true)
            XCTAssertFalse(shot.blocksLaunch)
            XCTAssertGreaterThanOrEqual(shot.duration, 0.5)
            XCTAssertLessThanOrEqual(shot.duration, 0.8)
            let mid = shot.curve.point(at: 0.5)
            XCTAssertNotEqual(mid, from)
            XCTAssertNotEqual(mid, to)
        }
        let skipped = OpeningPlanner.shot(kind: .airplane, from: from, to: to, enabled: false)
        XCTAssertEqual(skipped.kind, .none)
        XCTAssertEqual(skipped.duration, 0)
        XCTAssertFalse(skipped.blocksLaunch)
        let none = OpeningPlanner.shot(kind: .none, from: from, to: to, enabled: true)
        XCTAssertEqual(none.duration, 0)
        XCTAssertFalse(none.blocksLaunch)
        XCTAssertEqual(OpeningPlanner.resolve(manual: "envelope", characterOpening: .airplane, category: .messengers), .envelope)
        XCTAssertEqual(OpeningPlanner.resolve(manual: nil, characterOpening: .note, category: .messengers), .note)
        XCTAssertEqual(OpeningPlanner.resolve(manual: nil, characterOpening: nil, category: .mail), .envelope)
    }
}

final class PackAndChatTests: XCTestCase {
    func testBrokenPackIsSkippedAndMissingMoodFallsBack() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let broken = root.appendingPathComponent("broken", isDirectory: true)
        let good = root.appendingPathComponent("pals", isDirectory: true)
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: good.appendingPathComponent("nori"), withIntermediateDirectories: true)
        try Data("{".utf8).write(to: broken.appendingPathComponent("pack.json"))
        let manifest = """
        {"id":"pals","name":"Приятели","version":1,"author":"Stikki","free":true,"characters":["nori","gone"],"tags":["soft"]}
        """
        try Data(manifest.utf8).write(to: good.appendingPathComponent("pack.json"))
        try Data("<svg></svg>".utf8).write(to: good.appendingPathComponent("nori/nori_idle.svg"))
        try Data("{\"animation\":\"note\"}".utf8).write(to: good.appendingPathComponent("nori/opening.json"))
        let packs = PackLibrary.loadAll(roots: [root])
        XCTAssertEqual(packs.map(\.manifest.id), ["pals"])
        XCTAssertEqual(packs[0].characters.map(\.id), ["nori"])
        XCTAssertEqual(packs[0].characters[0].opening, .note)
        XCTAssertNil(PackLibrary.load(directory: broken))
        let bored = DollFiles.resolve(directory: good.appendingPathComponent("nori"), character: "nori", mood: .bored) { FileManager.default.fileExists(atPath: $0.path) }
        XCTAssertEqual(bored?.lastPathComponent, "nori_idle.svg")
        XCTAssertEqual(packs[0].characters[0].displayName, "nori")
        XCTAssertFalse(PackLibrary.allows(packs[0].manifest, isPro: false) == false)
        var paid = packs[0].manifest
        paid.free = false
        XCTAssertFalse(PackLibrary.allows(paid, isPro: false))
        XCTAssertTrue(PackLibrary.allows(paid, isPro: true))
    }

    func testNeighborsTalkOnlyWhenCloseAndNotTooOften() {
        let near = NeighborChat.pairs(centers: [
            ("a", LookPoint(x: 0, y: 0)),
            ("b", LookPoint(x: 219, y: 0)),
            ("c", LookPoint(x: 1000, y: 0)),
        ])
        XCTAssertEqual(near.map(\.0), ["a"])
        XCTAssertEqual(near.map(\.1), ["b"])
        let edge = NeighborChat.pairs(centers: [
            ("a", LookPoint(x: 0, y: 0)),
            ("b", LookPoint(x: 220, y: 0)),
        ])
        XCTAssertTrue(edge.isEmpty)
        XCTAssertEqual(NeighborChat.gap(unit: 0), 180, accuracy: 1e-9)
        XCTAssertEqual(NeighborChat.gap(unit: 1), 480, accuracy: 1e-9)
        var clock = ChatClock(now: 0, unit: 0)
        XCTAssertNil(clock.take(now: 10, enabled: true, centers: [("a", LookPoint(x: 0, y: 0)), ("b", LookPoint(x: 10, y: 0))], unit: 0, phraseIndex: 0))
        let turn = clock.take(now: 180, enabled: true, centers: [("a", LookPoint(x: 0, y: 0)), ("b", LookPoint(x: 10, y: 0))], unit: 1, phraseIndex: 0)
        XCTAssertEqual(turn?.leftLine, NeighborChat.phrases[0].0)
        XCTAssertNil(clock.take(now: 200, enabled: true, centers: [("a", LookPoint(x: 0, y: 0)), ("b", LookPoint(x: 10, y: 0))], unit: 0, phraseIndex: 1))
        XCTAssertNil(clock.take(now: 10_000, enabled: false, centers: [("a", LookPoint(x: 0, y: 0)), ("b", LookPoint(x: 10, y: 0))], unit: 0, phraseIndex: 1))
    }

    func testTransparentPixelsMissAndOpaquePixelsHit() {
        XCTAssertFalse(HitTest.opaque(alpha: 0))
        XCTAssertFalse(HitTest.opaque(alpha: 16))
        XCTAssertTrue(HitTest.opaque(alpha: 17))
        var mask = [UInt8](repeating: 0, count: AlphaMask.side * AlphaMask.side)
        let center = AlphaMask.side / 2
        mask[center * AlphaMask.side + center] = 255
        XCTAssertTrue(AlphaMask.contains(mask, nx: 0.5, ny: 0.5))
        XCTAssertFalse(AlphaMask.contains(mask, nx: 0.02, ny: 0.02))
        XCTAssertEqual(mask.count, 64 * 64)
    }

    func testImportRespectsTheFreeCapAndRoundTrips() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try ConfigStore(directory: directory, isPro: false)
        var config = store.config
        config.stickers = (0..<2).map { sample($0) }
        try store.replaceConfig(config)
        let data = try LayoutTransfer.exportData(store.config)
        let empty = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let other = try ConfigStore(directory: empty, isPro: false)
        XCTAssertEqual(try LayoutTransfer.import(data, into: other), 2)
        XCTAssertEqual(other.config.stickers.map(\.id), ["a-0", "a-1"])
        let tooMany = LayoutDocument(stickers: (0..<4).map { sample($0) })
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let blob = try encoder.encode(tooMany)
        XCTAssertThrowsError(try LayoutTransfer.import(blob, into: other)) { error in
            XCTAssertEqual(error as? ConfigError, .freeLimitReached(3))
        }
    }

    func testVersionsAndBadgeMood() {
        XCTAssertTrue(VersionNumber.isNewer("1.0.1", than: "1.0.0"))
        XCTAssertTrue(VersionNumber.isNewer("v1.2.0", than: "1.1.9"))
        XCTAssertFalse(VersionNumber.isNewer("v1.0.0", than: "1.0.0"))
        XCTAssertFalse(VersionNumber.isNewer("1.0", than: "1.0.1"))
        let alert = MoodMachine.mood(for: MoodSample(hovering: false, secondsSinceLastInput: 0, secondsSinceOwnAppOpened: 30, badgeActive: true))
        XCTAssertEqual(alert, .alert)
        let hover = MoodMachine.mood(for: MoodSample(hovering: true, secondsSinceLastInput: 0, secondsSinceOwnAppOpened: 30, badgeActive: true))
        XCTAssertEqual(hover, .happy)
        XCTAssertEqual(EnergyPolicy.animationFramesPerSecond, 30)
        let paused = EnergyPolicy.tickPolicy(
            onBattery: true, pauseOnBattery: false, sleeping: false, screenLocked: false,
            likelyFullScreen: false, pauseInFullScreen: false, anyStickerVisible: true,
            lowPowerMode: true, pauseOnLowPower: true
        )
        XCTAssertTrue(paused.paused)
        let call = EnergyPolicy.tickPolicy(
            onBattery: false, pauseOnBattery: false, sleeping: false, screenLocked: false,
            likelyFullScreen: false, pauseInFullScreen: false, anyStickerVisible: true,
            callActive: true, pauseOnCall: true
        )
        XCTAssertTrue(call.paused)
    }

    func testPupilUsesMaxTravel() {
        let shift = PupilMath.shift(look: LookVector(x: 1, y: -0.5), maxTravel: 8)
        XCTAssertEqual(shift.x, 8, accuracy: 1e-9)
        XCTAssertEqual(shift.y, -4, accuracy: 1e-9)
        let clamped = PupilMath.shift(look: LookVector(x: 4, y: 4), maxTravel: 5)
        XCTAssertEqual(clamped.x, 5, accuracy: 1e-9)
        XCTAssertEqual(clamped.y, 5, accuracy: 1e-9)
    }

    private func sample(_ index: Int) -> StickerRecord {
        StickerRecord(id: "a-\(index)", bundleIdentifier: nil, bookmarkBase64: nil, appPath: nil, displayName: "\(index)")
    }
}

final class BundledPackTests: XCTestCase {
    func testStarterAndFoldersExposeEveryMoodSVG() throws {
        let packsRoot = repoRoot().appendingPathComponent("Packs", isDirectory: true)
        let loaded = PackLibrary.loadAll(roots: [packsRoot])
        let directories = try FileManager.default.contentsOfDirectory(
            at: packsRoot,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter { url in
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else { return false }
            return FileManager.default.fileExists(atPath: url.appendingPathComponent("pack.json").path)
        }
        XCTAssertEqual(Set(loaded.map { $0.root.standardizedFileURL.lastPathComponent }), Set(directories.map(\.lastPathComponent)))
        XCTAssertGreaterThanOrEqual(loaded.count, 2)
        for id in ["starter", "folders"] {
            let pack = try XCTUnwrap(loaded.first { $0.manifest.id == id }, id)
            XCTAssertEqual(pack.characters.map(\.id), pack.manifest.characters)
            for character in pack.manifest.characters {
                let folder = pack.root.appendingPathComponent(character, isDirectory: true)
                for state in ["idle", "happy", "bored", "sleepy", "alert"] {
                    let file = folder.appendingPathComponent("\(character)_\(state).svg")
                    XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), file.path)
                }
            }
        }
        let docs = try XCTUnwrap(loaded.first { $0.manifest.id == "folders" }?.characters.first { $0.id == "docs" })
        XCTAssertEqual(docs.displayName, "Документы")
        let mochi = try XCTUnwrap(loaded.first { $0.manifest.id == "starter" }?.characters.first { $0.id == "mochi" })
        XCTAssertEqual(mochi.displayName, "mochi")
    }

    func testUnknownPackFieldsAreIgnored() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let pack = root.appendingPathComponent("extra", isDirectory: true)
        try FileManager.default.createDirectory(at: pack.appendingPathComponent("dot"), withIntermediateDirectories: true)
        let json = """
        {"id":"extra","name":"Лишний","version":1,"author":"Stikki","free":false,"futureFlag":true,"characters":["dot"],"tags":["a"],"characterInfo":[{"id":"dot","name":"Точка","idea":"круг","colors":["#fff"],"files":{"idle":"dot/dot_idle.svg","happy":"h","bored":"b","sleepy":"s","alert":"a","extra":"nope"},"preview":"dot/dot.svg","emotionsSheet":"dot/e.png","note":"ignore"}]}
        """
        try Data(json.utf8).write(to: pack.appendingPathComponent("pack.json"))
        try Data("<svg xmlns=\"http://www.w3.org/2000/svg\"></svg>".utf8).write(to: pack.appendingPathComponent("dot/dot_idle.svg"))
        let loaded = try XCTUnwrap(PackLibrary.load(directory: pack))
        XCTAssertEqual(loaded.characters.map(\.displayName), ["Точка"])
        XCTAssertEqual(loaded.manifest.characterInfo.first?.idea, "круг")
        XCTAssertEqual(loaded.manifest.characterInfo.first?.files?.idle, "dot/dot_idle.svg")
        XCTAssertFalse(loaded.manifest.free)
    }

    private func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    func testPalsIsFreeAndStudioIsPaid() throws {
        let root = repoRoot()
        let pals = try XCTUnwrap(PackLibrary.load(directory: root.appendingPathComponent("Packs/pals")))
        let studio = try XCTUnwrap(PackLibrary.load(directory: root.appendingPathComponent("Packs/studio")))
        XCTAssertTrue(pals.manifest.free)
        XCTAssertFalse(studio.manifest.free)
        XCTAssertEqual(pals.characters.count, 5)
        XCTAssertEqual(studio.characters.count, 5)
        XCTAssertTrue(PackLibrary.allows(pals.manifest, isPro: false))
        XCTAssertFalse(PackLibrary.allows(studio.manifest, isPro: false))
        XCTAssertTrue(PackLibrary.allows(studio.manifest, isPro: true))
        for character in pals.characters + studio.characters {
            for mood in [Mood.idle, .happy, .bored, .sleepy, .alert] {
                let file = DollFiles.resolve(
                    directory: character.directory,
                    character: character.id,
                    mood: mood,
                    fileExists: { FileManager.default.fileExists(atPath: $0.path) }
                )
                XCTAssertNotNil(file, "\(character.id) \(mood)")
            }
        }
    }
}

private extension Array where Element == UInt8 {
    init(hexString: String) {
        var bytes: [UInt8] = []
        var index = hexString.startIndex
        while index < hexString.endIndex {
            let next = hexString.index(index, offsetBy: 2)
            bytes.append(UInt8(hexString[index..<next], radix: 16) ?? 0)
            index = next
        }
        self = bytes
    }
}
