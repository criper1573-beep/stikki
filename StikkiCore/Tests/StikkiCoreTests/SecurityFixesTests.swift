import XCTest
@testable import StikkiCore

final class SecurityFixesTests: XCTestCase {
    func testRetiredProductionTokensDoNotUnlock() {
        let retiredPro = "STIKKI1.eyJlbWFpbCI6InRlc3RlckBzdGlra2kucnUiLCJpc3N1ZWQiOiIyMDI2LTEyLTA4IiwidGllciI6InBybyJ9.uwoMqdfBqK4wu3RsuE2ze6qEpNfpuUl3QjwKgt-ORIVpHXuDZ1YFyxal021Y_vJomHfii9lc-pml88boKBMNCQ"
        let retiredExtended = "STIKKI1.eyJlbWFpbCI6ImJ1eWVyQHN0aWtraS5ydSIsImlzc3VlZCI6IjIwMjYtMTItMDgiLCJ0aWVyIjoiZXh0ZW5kZWQifQ.NOL0NMsJUbtqz6XcXc2I8FEQAXtoclpyEaMrvHaKaTIDPEChawOMfh4UgA0xLPPV9Lnk6IdJNjqHoUXJP0C1Dg"
        XCTAssertNil(LicenseVerifier.verify(retiredPro))
        XCTAssertNil(LicenseVerifier.verify(retiredExtended))
        XCTAssertNotEqual(LicenseVerifier.publicKeyBase64, "bnqQ+TO4NCgJZH0dthh5Iso2vyf679QEGKQ2CvOoQUc=")
    }

    func testFreeConfigKeepsExtraStickersHidden() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let pro = try ConfigStore(directory: directory, isPro: true)
        for index in 0..<5 { try pro.add(sample(index)) }
        let free = try ConfigStore(directory: directory, isPro: false)
        XCTAssertEqual(free.config.stickers.count, 5)
        XCTAssertEqual(free.config.stickers.filter { !$0.suspendedByLimit }.map(\.id), ["id-0", "id-1", "id-2"])
        XCTAssertTrue(free.config.stickers[3].suspendedByLimit)
        XCTAssertTrue(free.config.stickers[4].suspendedByLimit)
        let raw = try String(contentsOf: free.fileURL, encoding: .utf8)
        XCTAssertTrue(raw.contains("id-4"))
        let restored = try ConfigStore(directory: directory, isPro: true)
        XCTAssertEqual(restored.config.stickers.count, 5)
        XCTAssertTrue(restored.config.stickers.allSatisfy { !$0.suspendedByLimit })

        let other = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = try ConfigStore(directory: other, isPro: false)
        var config = store.config
        config.stickers = (0..<4).map { sample($0) }
        try store.replaceConfig(config)
        XCTAssertEqual(store.config.stickers.count, 4)
        XCTAssertFalse(store.config.stickers[2].suspendedByLimit)
        XCTAssertTrue(store.config.stickers[3].suspendedByLimit)
        XCTAssertEqual(try String(contentsOf: store.fileURL, encoding: .utf8).contains("id-3"), true)
    }

    func testBundledPackBeatsAFreeShadow() throws {
        let bundled = try makePack(id: "studio", free: false, character: "quill")
        let userStudio = try makePack(id: "studio", free: true, character: "quill")
        let extra = try makePack(id: "fan", free: true, character: "dot")
        let secret = try makePack(id: "secret", free: false, character: "dot")
        let loaded = PackLibrary.loadAll(userRoots: [userStudio.root, extra.root, secret.root], bundledRoots: [bundled.root])
        let studio = try XCTUnwrap(loaded.first { $0.manifest.id == "studio" })
        XCTAssertEqual(studio.origin, .bundled)
        XCTAssertFalse(studio.manifest.free)
        XCTAssertEqual(studio.root.standardizedFileURL, bundled.pack.standardizedFileURL)
        XCTAssertEqual(loaded.first { $0.manifest.id == "fan" }?.origin, .user)
        let bundledIDs: Set<String> = ["studio"]
        XCTAssertFalse(PackLibrary.allows(studio, isPro: false, bundledIDs: bundledIDs))
        XCTAssertTrue(PackLibrary.allows(studio, isPro: true, bundledIDs: bundledIDs))
        let fan = try XCTUnwrap(loaded.first { $0.manifest.id == "fan" })
        XCTAssertTrue(PackLibrary.allows(fan, isPro: false, bundledIDs: bundledIDs))
        let locked = try XCTUnwrap(loaded.first { $0.manifest.id == "secret" })
        XCTAssertFalse(PackLibrary.allows(locked, isPro: false, bundledIDs: bundledIDs))
        var shadow = fan
        shadow.origin = .user
        shadow.manifest.id = "studio"
        shadow.manifest.free = true
        XCTAssertFalse(PackLibrary.allows(shadow, isPro: false, bundledIDs: bundledIDs))
        let source = CharacterSource.vectorDoll(named: "quill", pack: "studio")
        XCTAssertNil(PackLibrary.characterDirectory(in: loaded, source: source, isPro: false, bundledIDs: bundledIDs))
        let opened = PackLibrary.characterDirectory(in: loaded, source: source, isPro: true, bundledIDs: bundledIDs)
        XCTAssertEqual(opened?.standardizedFileURL, bundled.character.standardizedFileURL)
    }

    func testSVGSanitizerDropsActiveContent() {
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" onload="alert(1)">
          <script>alert(1)</script>
          <foreignObject><body><script>alert(2)</script></body></foreignObject>
          <use href="#pupilL" onclick="alert(3)"/>
          <image href="https://evil.example/a.png" xlink:href="javascript:alert(4)"/>
          <image href="data:image/png;base64,aaaa"/>
        </svg>
        """
        let clean = SVGSanitizer.sanitize(svg)
        let folded = clean.lowercased()
        XCTAssertFalse(folded.contains("<script"))
        XCTAssertFalse(folded.contains("foreignobject"))
        XCTAssertFalse(folded.contains("onload"))
        XCTAssertFalse(folded.contains("onclick"))
        XCTAssertFalse(folded.contains("https://evil"))
        XCTAssertFalse(folded.contains("javascript:"))
        XCTAssertTrue(clean.contains("href=\"#pupilL\"") || clean.contains("href='#pupilL'"))
        XCTAssertTrue(clean.contains("data:image/png;base64,aaaa"))
    }

    func testPackIDsAndZipEntriesStayInsideTheFolder() throws {
        XCTAssertTrue(PackArchive.isValidID("starter"))
        XCTAssertTrue(PackArchive.isValidID("a"))
        XCTAssertFalse(PackArchive.isValidID("Starter"))
        XCTAssertFalse(PackArchive.isValidID("../etc"))
        XCTAssertFalse(PackArchive.isValidID("a/b"))
        XCTAssertFalse(PackArchive.isValidID(""))
        XCTAssertTrue(PackArchive.isUnsafeEntry("../evil.svg"))
        XCTAssertTrue(PackArchive.isUnsafeEntry("/etc/passwd"))
        XCTAssertTrue(PackArchive.isUnsafeEntry("foo/../../etc/passwd"))
        XCTAssertTrue(PackArchive.isUnsafeEntry("C:/Windows/system.ini"))
        XCTAssertFalse(PackArchive.isUnsafeEntry("quill/quill_idle.svg"))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let child = try XCTUnwrap(PackArchive.childDirectory(root: root, id: "starter"))
        XCTAssertTrue(PackArchive.contains(child, root: root))
        XCTAssertNil(PackArchive.childDirectory(root: root, id: "../starter"))
        let outside = root.deletingLastPathComponent().appendingPathComponent("other", isDirectory: true)
        XCTAssertFalse(PackArchive.contains(outside, root: root))
    }

    func testNetworkErrorDoesNotCountAndLaunchFailureAlerts() {
        XCTAssertEqual(UpdateCheck.interpret(data: nil, statusCode: 0, localVersion: "1.0.1"), .retry)
        XCTAssertEqual(UpdateCheck.interpret(data: Data("nope".utf8), statusCode: 500, localVersion: "1.0.1"), .retry)
        let current = Data(#"{"tag_name":"v1.0.1","html_url":"https://example.com/r"}"#.utf8)
        XCTAssertEqual(UpdateCheck.interpret(data: current, statusCode: 200, localVersion: "1.0.1"), .current)
        let newer = Data(#"{"tag_name":"v9.0.0","html_url":"https://github.com/criper1573-beep/stikki/releases/tag/v9.0.0"}"#.utf8)
        guard case .newer(let url) = UpdateCheck.interpret(data: newer, statusCode: 200, localVersion: "1.0.1") else {
            return XCTFail("expected a newer release")
        }
        XCTAssertEqual(url.host, "github.com")
        let mood = MoodMachine.mood(for: MoodSample(
            hovering: true,
            secondsSinceLastInput: 0,
            secondsSinceOwnAppOpened: 0,
            launchFailed: true
        ))
        XCTAssertEqual(mood, .alert)
    }

    func testStikkiLinksParseAddAndDemo() throws {
        let app = try XCTUnwrap(URL(string: "stikki://add?type=app&target=com.apple.finder&doll=starter/mochi"))
        XCTAssertEqual(
            StikkiCommandParser.parse(app),
            .addApplication(target: "com.apple.finder", packID: "starter", characterID: "mochi")
        )
        let folder = try XCTUnwrap(URL(string: "stikki://add?type=folder&target=/Users/me/Downloads"))
        XCTAssertEqual(StikkiCommandParser.parse(folder), .addFolder(path: "/Users/me/Downloads"))
        let demo = try XCTUnwrap(URL(string: "stikki://demo"))
        XCTAssertEqual(StikkiCommandParser.parse(demo), .demo)
        let broken = try XCTUnwrap(URL(string: "stikki://add?type=app"))
        XCTAssertNil(StikkiCommandParser.parse(broken))
        let https = try XCTUnwrap(URL(string: "https://stikki.ru/add"))
        XCTAssertNil(StikkiCommandParser.parse(https))
    }

    private func sample(_ index: Int) -> StickerRecord {
        StickerRecord(id: "id-\(index)", bundleIdentifier: nil, bookmarkBase64: nil, appPath: nil, displayName: "\(index)")
    }

    private struct MadePack {
        var root: URL
        var pack: URL
        var character: URL
    }

    private func makePack(id: String, free: Bool, character: String) throws -> MadePack {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let pack = root.appendingPathComponent(id, isDirectory: true)
        let characterURL = pack.appendingPathComponent(character, isDirectory: true)
        try FileManager.default.createDirectory(at: characterURL, withIntermediateDirectories: true)
        let json = """
        {"id":"\(id)","name":"\(id)","version":1,"author":"t","free":\(free),"characters":["\(character)"]}
        """
        try Data(json.utf8).write(to: pack.appendingPathComponent("pack.json"))
        try Data("<svg></svg>".utf8).write(to: characterURL.appendingPathComponent("\(character)_idle.svg"))
        return MadePack(root: root, pack: pack, character: characterURL)
    }
}
