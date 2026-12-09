import XCTest
@testable import StikkiCore

final class LookTests: XCTestCase {
    func testCenterIsZero() {
        let look = LookMath.vector(from: LookPoint(x: 100, y: 200), to: LookPoint(x: 100, y: 200), radius: 80)
        XCTAssertEqual(look.x, 0, accuracy: 1e-9)
        XCTAssertEqual(look.y, 0, accuracy: 1e-9)
    }

    func testPositiveAxesFollowAppKit() {
        let right = LookMath.vector(from: LookPoint(x: 0, y: 0), to: LookPoint(x: 40, y: 0), radius: 80)
        let up = LookMath.vector(from: LookPoint(x: 0, y: 0), to: LookPoint(x: 0, y: 40), radius: 80)
        XCTAssertEqual(right.x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(right.y, 0, accuracy: 1e-9)
        XCTAssertEqual(up.x, 0, accuracy: 1e-9)
        XCTAssertEqual(up.y, 0.5, accuracy: 1e-9)
    }

    func testFarCursorClampsBothAxes() {
        let look = LookMath.vector(from: LookPoint(x: 0, y: 0), to: LookPoint(x: 10_000, y: -8_000), radius: 100)
        XCTAssertEqual(look.x, 1, accuracy: 1e-9)
        XCTAssertEqual(look.y, -1, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(abs(look.x), 1)
        XCTAssertLessThanOrEqual(abs(look.y), 1)
    }

    func testZeroRadiusDoesNotExplode() {
        let look = LookMath.vector(from: LookPoint(x: 0, y: 0), to: LookPoint(x: 10, y: 10), radius: 0)
        XCTAssertEqual(look.x, 0)
        XCTAssertEqual(look.y, 0)
    }

    func testCircleHitMissesTheCorner() {
        let center = LookPoint(x: 50, y: 50)
        XCTAssertTrue(HitTest.circle(point: center, center: center, radius: 20))
        XCTAssertFalse(HitTest.circle(point: LookPoint(x: 0, y: 0), center: center, radius: 20))
    }
}

final class MoodTests: XCTestCase {
    func testIdleWhenTheUserIsAroundAndTheAppWasOpenedRecently() {
        let mood = MoodMachine.mood(for: MoodSample(hovering: false, secondsSinceLastInput: 10, secondsSinceOwnAppOpened: 30))
        XCTAssertEqual(mood, .idle)
    }

    func testHoverIsHappyEvenWhileSleepy() {
        let mood = MoodMachine.mood(for: MoodSample(hovering: true, secondsSinceLastInput: 5_000, secondsSinceOwnAppOpened: 90_000))
        XCTAssertEqual(mood, .happy)
    }

    func testJustOpenedAppIsHappy() {
        let mood = MoodMachine.mood(for: MoodSample(hovering: false, secondsSinceLastInput: 1, secondsSinceOwnAppOpened: 2))
        XCTAssertEqual(mood, .happy)
    }

    func testTwoMinutesIdleIsBored() {
        let mood = MoodMachine.mood(for: MoodSample(hovering: false, secondsSinceLastInput: 150, secondsSinceOwnAppOpened: 200))
        XCTAssertEqual(mood, .bored)
    }

    func testTenMinutesIdleIsSleepy() {
        let mood = MoodMachine.mood(for: MoodSample(hovering: false, secondsSinceLastInput: 700, secondsSinceOwnAppOpened: 800))
        XCTAssertEqual(mood, .sleepy)
    }

    func testNeglectedAppIsBoredWhileTheUserIsActive() {
        let mood = MoodMachine.mood(for: MoodSample(hovering: false, secondsSinceLastInput: 0, secondsSinceOwnAppOpened: 8_000))
        XCTAssertEqual(mood, .bored)
    }

    func testNeverOpenedIsBoredUntilTheMachineGoesSleepy() {
        XCTAssertEqual(
            MoodMachine.mood(for: MoodSample(hovering: false, secondsSinceLastInput: 0, secondsSinceOwnAppOpened: nil)),
            .bored
        )
        XCTAssertEqual(
            MoodMachine.mood(for: MoodSample(hovering: false, secondsSinceLastInput: 700, secondsSinceOwnAppOpened: nil)),
            .sleepy
        )
    }

    func testMouseMoveReturnsFromSleepy() {
        let mood = MoodMachine.mood(for: MoodSample(hovering: false, secondsSinceLastInput: 0, secondsSinceOwnAppOpened: 30))
        XCTAssertEqual(mood, .idle)
    }

    func testAlertIsNotProduced() {
        let samples = [
            MoodSample(hovering: false, secondsSinceLastInput: 0, secondsSinceOwnAppOpened: 10),
            MoodSample(hovering: true, secondsSinceLastInput: 0, secondsSinceOwnAppOpened: 1),
            MoodSample(hovering: false, secondsSinceLastInput: 10_000, secondsSinceOwnAppOpened: nil),
        ]
        XCTAssertFalse(samples.map(MoodMachine.mood(for:)).contains(.alert))
    }
}

final class GifPoseTests: XCTestCase {
    func testTiltStaysInsideTheSpecRange() {
        XCTAssertEqual(GifPose.tiltDegrees(lookX: 1), 10, accuracy: 1e-9)
        XCTAssertEqual(GifPose.tiltDegrees(lookX: -1), -10, accuracy: 1e-9)
        XCTAssertEqual(GifPose.tiltDegrees(lookX: 40), 10, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(abs(GifPose.tiltDegrees(lookX: 100)), 12)
        XCTAssertGreaterThanOrEqual(abs(GifPose.maxTiltDegrees), 8)
        XCTAssertLessThanOrEqual(abs(GifPose.maxTiltDegrees), 12)
    }
}

final class LayoutTests: XCTestCase {
    private func primary() -> ScreenSnapshot {
        ScreenSnapshot(
            displayID: 1,
            visibleFrame: UnitRect(x: 0, y: 40, width: 1440, height: 820),
            fullFrame: UnitRect(x: 0, y: 0, width: 1440, height: 900),
            isPrimary: true
        )
    }

    private func secondary() -> ScreenSnapshot {
        ScreenSnapshot(
            displayID: 2,
            visibleFrame: UnitRect(x: 1440, y: 80, width: 1920, height: 1000),
            fullFrame: UnitRect(x: 1440, y: 0, width: 1920, height: 1080),
            isPrimary: false
        )
    }

    func testCaptureAndRestoreStayOnTheSameDisplay() {
        let screens = [primary(), secondary()]
        let original = UnitRect(x: 1800, y: 400, width: 180, height: 180)
        let saved = LayoutMath.capture(frame: original, screens: screens)
        XCTAssertEqual(saved.displayID, 2)
        let restored = LayoutMath.restore(saved, screens: screens)
        XCTAssertEqual(restored.midX, original.midX, accuracy: 0.01)
        XCTAssertEqual(restored.midY, original.midY, accuracy: 0.01)
        XCTAssertTrue(screens[1].visibleFrame.contains(restored))
    }

    func testMissingDisplayMovesToThePrimaryInsteadOfTheOldAbsoluteFrame() {
        let screens = [primary(), secondary()]
        let original = UnitRect(x: 2000, y: 300, width: 180, height: 180)
        let saved = LayoutMath.capture(frame: original, screens: screens)
        XCTAssertEqual(saved.displayID, 2)
        let restored = LayoutMath.restore(saved, screens: [primary()])
        XCTAssertTrue(primary().visibleFrame.contains(restored))
        XCTAssertGreaterThan(abs(restored.x - original.x), 1)
        XCTAssertLessThan(restored.maxX, primary().visibleFrame.maxX + 0.5)
        XCTAssertFalse(secondary().visibleFrame.contains(restored))
    }

    func testWakeShiftKeepsTheFractionAndStaysInsideTheUnion() {
        let before = [primary(), secondary()]
        let original = UnitRect(x: 1600, y: 500, width: 160, height: 160)
        let saved = LayoutMath.capture(frame: original, screens: before)
        var movedSecondary = secondary()
        movedSecondary.visibleFrame = UnitRect(x: 2000, y: 120, width: 1920, height: 1000)
        movedSecondary.fullFrame = UnitRect(x: 2000, y: 40, width: 1920, height: 1080)
        let after = [primary(), movedSecondary]
        let restored = LayoutMath.restore(saved, screens: after)
        let expectedX = movedSecondary.visibleFrame.x + saved.centerXFraction * movedSecondary.visibleFrame.width
        let expectedY = movedSecondary.visibleFrame.y + saved.centerYFraction * movedSecondary.visibleFrame.height
        XCTAssertEqual(restored.midX, expectedX, accuracy: 0.01)
        XCTAssertEqual(restored.midY, expectedY, accuracy: 0.01)
        XCTAssertGreaterThan(abs(restored.midX - original.midX), 1)
        XCTAssertTrue(LayoutMath.isInsideUnion(restored, screens: after))
        XCTAssertTrue(movedSecondary.visibleFrame.contains(restored))
    }

    func testOutOfRangeFractionCannotLeaveTheVisibleFrame() {
        let saved = SavedPlacement(displayID: 1, centerXFraction: 8, centerYFraction: -3, width: 200, height: 200)
        let restored = LayoutMath.restore(saved, screens: [primary()])
        XCTAssertTrue(primary().visibleFrame.contains(restored))
        XCTAssertTrue(LayoutMath.isInsideUnion(restored, screens: [primary()]))
    }

    func testOversizedStickerShrinksIntoTheVisibleFrame() {
        let saved = SavedPlacement(displayID: 1, centerXFraction: 0.5, centerYFraction: 0.5, width: 5_000, height: 5_000)
        let restored = LayoutMath.restore(saved, screens: [primary()])
        XCTAssertTrue(primary().visibleFrame.contains(restored))
        XCTAssertLessThanOrEqual(restored.width, primary().visibleFrame.width + 0.01)
    }
}

final class RiveContractTests: XCTestCase {
    func testValidFixturePasses() {
        let machine = RiveMachineSpec(
            artboardName: "Sticker",
            stateMachineName: "Life",
            inputs: RiveStandard.inputs + [RiveInputSpec(name: "notify", kind: .trigger)]
        )
        XCTAssertTrue(RiveStandard.validate(machine).isEmpty)
    }

    func testMissingLookInputFails() {
        let inputs = RiveStandard.inputs.filter { $0.name != "lookY" }
        let machine = RiveMachineSpec(artboardName: "Sticker", stateMachineName: "Life", inputs: inputs)
        let issues = RiveStandard.validate(machine)
        XCTAssertTrue(issues.contains(.missingInput("lookY")))
    }

    func testWrongLookTypeFails() {
        var inputs = RiveStandard.inputs
        inputs[0] = RiveInputSpec(name: "lookX", kind: .boolean)
        let machine = RiveMachineSpec(artboardName: "Sticker", stateMachineName: "Life", inputs: inputs)
        XCTAssertTrue(RiveStandard.validate(machine).contains(.wrongType(name: "lookX", expected: .number, actual: .boolean)))
    }

    func testBundledRivMatchesTheStandard() throws {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: "Dot", withExtension: "riv", subdirectory: "Fixtures")
        )
        let data = try Data(contentsOf: url)
        let machines = try RivCatalog.machines(in: data)
        let issues = RiveStandard.validate(machines: machines)
        XCTAssertTrue(issues.isEmpty, issues.map(\.description).joined(separator: " "))
        let life = try XCTUnwrap(machines.first { $0.name == "Life" })
        XCTAssertEqual(life.artboardName, "Sticker")
        XCTAssertEqual(life.inputs.map(\.name), ["lookX", "lookY", "hover", "click", "mood"])
    }

    func testGarbageIsNotARiv() {
        XCTAssertThrowsError(try RivCatalog.machines(in: Data("not a riv".utf8))) { error in
            XCTAssertEqual(error as? RivReadError, .badHeader)
        }
    }

    func testViewModelDescriptionPasses() {
        let machine = RiveMachineSpec(
            artboardName: "Sticker",
            stateMachineName: "Life",
            inputs: [],
            viewModel: RiveViewModelSpec(
                name: "Sticker",
                properties: RiveStandard.inputs + [RiveInputSpec(name: "notify", kind: .trigger)]
            )
        )
        XCTAssertTrue(RiveStandard.validate(machine).isEmpty)
    }

    func testMissingViewModelPropertyFails() {
        let properties = RiveStandard.inputs.filter { $0.name != "lookY" }
        let machine = RiveMachineSpec(
            artboardName: "Sticker",
            stateMachineName: "Life",
            inputs: [],
            viewModel: RiveViewModelSpec(name: "Sticker", properties: properties)
        )
        let issues = RiveStandard.validate(machine)
        XCTAssertTrue(issues.contains(.missingProperty(name: "lookY", viewModel: "Sticker")))
        XCTAssertTrue(issues.contains { $0.description == "У View Model «Sticker» нет свойства «lookY»." })
        XCTAssertFalse(issues.isEmpty)
    }

    func testMoodBooleanOnViewModelFails() {
        var properties = RiveStandard.inputs
        properties[4] = RiveInputSpec(name: "mood", kind: .boolean)
        let machine = RiveMachineSpec(
            artboardName: "Sticker",
            stateMachineName: "Life",
            inputs: [],
            viewModel: RiveViewModelSpec(name: "Sticker", properties: properties)
        )
        let issues = RiveStandard.validate(machine)
        XCTAssertTrue(
            issues.contains(.wrongPropertyType(name: "mood", expected: .number, actual: .boolean))
        )
        XCTAssertTrue(issues.contains { $0.description == "Свойство «mood» имеет тип boolean, нужен number." })
    }

    func testLegacyInputsStillNameTheMissingInput() {
        let inputs = RiveStandard.inputs.filter { $0.name != "lookY" }
        let machine = RiveMachineSpec(artboardName: "Sticker", stateMachineName: "Life", inputs: inputs)
        let issues = RiveStandard.validate(machine)
        XCTAssertTrue(issues.contains { $0.description == "У машины Life нет входа «lookY»." })
        XCTAssertTrue(issues.contains { $0.description == "На артборде Sticker нет привязанной View Model." })
    }

    func testCompleteLegacyInputsIgnoreAMissingViewModel() {
        let machine = RiveMachineSpec(
            artboardName: "Sticker",
            stateMachineName: "Life",
            inputs: RiveStandard.inputs
        )
        XCTAssertTrue(RiveStandard.validate(machine).isEmpty)
    }

    func testMochiRivUsesViewModelAndExtraArtboards() throws {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: "mochi", withExtension: "riv", subdirectory: "Fixtures")
        )
        let description = try RivCatalog.describe(Data(contentsOf: url))
        let issues = RiveStandard.validate(description)
        XCTAssertTrue(issues.isEmpty, issues.map(\.description).joined(separator: " "))

        XCTAssertEqual(
            description.artboards.map(\.name),
            ["Sticker", "Watermark", "NuRiveBrandmark01", "NuRiveWordmark01"]
        )
        let sticker = try XCTUnwrap(description.artboards.first { $0.name == "Sticker" })
        XCTAssertEqual(sticker.viewModelIndex, 0)
        XCTAssertEqual(sticker.machines.map(\.name), ["Life"])
        XCTAssertTrue(sticker.machines[0].inputs.isEmpty)
        XCTAssertNil(description.artboards.first { $0.name == "Watermark" }?.viewModelIndex)

        let viewModel = try XCTUnwrap(description.viewModels.first)
        XCTAssertEqual(viewModel.name, "Sticker")
        XCTAssertTrue(viewModel.hasDefaultInstance)
        XCTAssertEqual(viewModel.properties.map(\.name), ["click", "hover", "lookX", "lookY", "mood"])
        XCTAssertEqual(viewModel.properties.map(\.kind), [.trigger, .boolean, .number, .number, .number])
    }

    func testBundledDotHasNoViewModel() throws {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: "Dot", withExtension: "riv", subdirectory: "Fixtures")
        )
        let description = try RivCatalog.describe(Data(contentsOf: url))
        XCTAssertTrue(RiveStandard.validate(description).isEmpty)
        XCTAssertEqual(description.artboards.map(\.name), ["Sticker"])
        XCTAssertNil(description.artboards[0].viewModelIndex)
        XCTAssertTrue(description.viewModels.isEmpty)
        XCTAssertEqual(
            description.artboards[0].machines.first?.inputs.map(\.name),
            ["lookX", "lookY", "hover", "click", "mood"]
        )
    }
}

final class ConfigTests: XCTestCase {
    func testFreeLimitIsThreeAndTechnicalLimitIsEight() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try ConfigStore(directory: directory, isPro: false)
        XCTAssertFalse(store.config.launchAtLogin)
        for index in 0..<3 {
            try store.add(sample(index))
        }
        XCTAssertThrowsError(try store.add(sample(3))) { error in
            XCTAssertEqual(error as? ConfigError, .freeLimitReached(3))
        }
        let pro = try ConfigStore(directory: directory, isPro: true)
        try pro.add(sample(3))
        XCTAssertEqual(pro.config.stickers.count, 4)
        XCTAssertEqual(StickerLimits.maxFreeStickers, 3)
        XCTAssertEqual(StickerLimits.maxStickers, 8)
    }

    func testRoundTripKeepsPlacementAndLaunchFlag() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try ConfigStore(directory: directory)
        var config = store.config
        config.launchAtLogin = false
        config.pauseOnBattery = true
        var sticker = sample(0)
        sticker.placement = SavedPlacement(displayID: 7, centerXFraction: 0.25, centerYFraction: 0.75, width: 180, height: 180)
        sticker.bookmarkBase64 = Data("bookmark".utf8).base64EncodedString()
        config.stickers = [sticker]
        try store.replaceConfig(config)
        let loaded = try ConfigStore(directory: directory)
        XCTAssertEqual(loaded.config, config)
        XCTAssertFalse(loaded.config.launchAtLogin)
    }

    private func sample(_ index: Int) -> StickerRecord {
        StickerRecord(
            id: "id-\(index)",
            bundleIdentifier: "example.app.\(index)",
            bookmarkBase64: nil,
            appPath: "/Applications/Example\(index).app",
            displayName: "Example \(index)"
        )
    }
}

final class VectorDollTests: XCTestCase {
    func testMoodFileFallsBackToIdle() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
        try Data().write(to: root.appendingPathComponent("mochi_idle.svg"))
        try Data().write(to: root.appendingPathComponent("mochi_happy.svg"))
        let happy = DollFiles.resolve(directory: root, character: "mochi", mood: .happy, fileExists: exists)
        XCTAssertEqual(happy?.lastPathComponent, "mochi_happy.svg")
        let bored = DollFiles.resolve(directory: root, character: "mochi", mood: .bored, fileExists: exists)
        XCTAssertEqual(bored?.lastPathComponent, "mochi_idle.svg")
        let alert = DollFiles.resolve(directory: root, character: "mochi", mood: .alert, fileExists: exists)
        XCTAssertEqual(alert?.lastPathComponent, "mochi_idle.svg")
        let missing = DollFiles.resolve(directory: root, character: "nope", mood: .idle, fileExists: exists)
        XCTAssertNil(missing)
    }

    func testDiscoveryFindsOnlyCompleteFolders() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("sprout"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("boxy"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("empty"), withIntermediateDirectories: true)
        try Data().write(to: root.appendingPathComponent("sprout/sprout_idle.svg"))
        try Data().write(to: root.appendingPathComponent("boxy/boxy_idle.svg"))
        try Data("nope".utf8).write(to: root.appendingPathComponent("note.txt"))
        let names = DollDiscovery.characters(in: root).map(\.name)
        XCTAssertEqual(names, ["boxy", "sprout"])
    }

    func testPupilStaysInsideTheEye() {
        let wide = PupilMath.shift(
            look: LookVector(x: 1, y: -1),
            eyeWidth: 100,
            eyeHeight: 80,
            pupilWidth: 30,
            pupilHeight: 30
        )
        XCTAssertEqual(wide.x, 6, accuracy: 1e-9)
        XCTAssertEqual(wide.y, -4.8, accuracy: 1e-9)
        let tight = PupilMath.shift(
            look: LookVector(x: 5, y: 1),
            eyeWidth: 100,
            eyeHeight: 100,
            pupilWidth: 96,
            pupilHeight: 96
        )
        XCTAssertEqual(tight.x, 2, accuracy: 1e-9)
        XCTAssertEqual(tight.y, 2, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(abs(tight.x), (100 - 96) / 2)
        let center = PupilMath.shift(look: LookVector(x: 0, y: 0), eyeWidth: 100, eyeHeight: 40, pupilWidth: 10, pupilHeight: 10)
        XCTAssertEqual(center.x, 0)
        XCTAssertEqual(center.y, 0)
    }

    func testBlinkGapAndCloseAmount() {
        XCTAssertEqual(BlinkClock.gap(0), 3, accuracy: 1e-9)
        XCTAssertEqual(BlinkClock.gap(1), 6, accuracy: 1e-9)
        XCTAssertEqual(BlinkClock.gap(0.5), 4.5, accuracy: 1e-9)
        var clock = BlinkClock(now: 0, unit: 0)
        XCTAssertEqual(clock.blinkStart, 3, accuracy: 1e-9)
        XCTAssertEqual(clock.amount(at: 1, unit: { 0 }), 0)
        let peak = clock.blinkStart + BlinkClock.closedDuration / 2
        XCTAssertEqual(clock.amount(at: peak, unit: { 0 }), 1, accuracy: 1e-9)
        let after = clock.blinkStart + BlinkClock.closedDuration
        XCTAssertEqual(clock.amount(at: after, unit: { 1 }), 0)
        XCTAssertEqual(clock.blinkStart, after + 6, accuracy: 1e-9)
        XCTAssertGreaterThanOrEqual(clock.blinkStart - after, BlinkClock.minimumGap)
    }

    func testBreathHoverSquashAndFadeStayInRange() {
        for step in 0..<20 {
            let scale = DollMotion.breathScale(time: Double(step) * 0.2)
            XCTAssertGreaterThanOrEqual(scale, 1)
            XCTAssertLessThanOrEqual(scale, 1.02)
        }
        XCTAssertEqual(DollMotion.breathScale(time: 2.8 * 0.25), 1.02, accuracy: 1e-9)
        let rest = DollMotion.characterScale(hovering: false, clickProgress: 0)
        XCTAssertEqual(rest.x, 1, accuracy: 1e-9)
        XCTAssertEqual(rest.y, 1, accuracy: 1e-9)
        let hover = DollMotion.characterScale(hovering: true, clickProgress: 0)
        XCTAssertEqual(hover.x, DollMotion.hoverScale, accuracy: 1e-9)
        let squash = DollMotion.characterScale(hovering: false, clickProgress: 0.5)
        XCTAssertGreaterThan(squash.x, 1)
        XCTAssertLessThan(squash.y, 1)
        let done = DollMotion.characterScale(hovering: false, clickProgress: 1)
        XCTAssertEqual(done.x, 1, accuracy: 1e-9)
        XCTAssertEqual(DollMotion.hoverLiftFraction(elapsed: 0), 0)
        XCTAssertEqual(DollMotion.hoverLiftFraction(elapsed: DollMotion.hopDuration / 2), DollMotion.hopFraction, accuracy: 1e-9)
        XCTAssertEqual(DollMotion.hoverLiftFraction(elapsed: 2), 0)
        XCTAssertEqual(DollMotion.incomingOpacity(elapsed: 0), 0)
        XCTAssertEqual(DollMotion.fadeDuration, 0.25, accuracy: 1e-9)
        XCTAssertGreaterThanOrEqual(DollMotion.fadeDuration, 0.2)
        XCTAssertLessThanOrEqual(DollMotion.fadeDuration, 0.3)
        XCTAssertEqual(DollMotion.incomingOpacity(elapsed: 0.125), 0.5, accuracy: 1e-9)
        XCTAssertEqual(DollMotion.incomingOpacity(elapsed: 0.25), 1, accuracy: 1e-9)
    }

    func testDevUnlimitedFitsSixStickers() throws {
        // Release builds pass devUnlimited: false. The UserDefaults flag is not a config key.
        let releaseDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let releaseStore = try ConfigStore(directory: releaseDirectory, devUnlimited: false)
        for index in 0..<3 {
            try releaseStore.add(StickerRecord(id: "rel-\(index)", bundleIdentifier: nil, bookmarkBase64: nil, appPath: nil, displayName: "\(index)"))
        }
        XCTAssertThrowsError(try releaseStore.add(StickerRecord(id: "rel-3", bundleIdentifier: nil, bookmarkBase64: nil, appPath: nil, displayName: "3"))) { error in
            XCTAssertEqual(error as? ConfigError, .freeLimitReached(3))
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try ConfigStore(directory: directory, devUnlimited: true)
        for index in 0..<6 {
            try store.add(StickerRecord(
                id: "doll-\(index)",
                bundleIdentifier: "example.app.\(index)",
                bookmarkBase64: nil,
                appPath: nil,
                displayName: "App \(index)",
                character: .vectorDoll(named: "mochi")
            ))
        }
        XCTAssertEqual(store.config.stickers.count, 6)
        XCTAssertEqual(store.config.stickers[0].character.kind, .vectorDoll)
        try store.add(StickerRecord(id: "7", bundleIdentifier: nil, bookmarkBase64: nil, appPath: nil, displayName: "7"))
        try store.add(StickerRecord(id: "8", bundleIdentifier: nil, bookmarkBase64: nil, appPath: nil, displayName: "8"))
        XCTAssertThrowsError(try store.add(StickerRecord(id: "9", bundleIdentifier: nil, bookmarkBase64: nil, appPath: nil, displayName: "9"))) { error in
            XCTAssertEqual(error as? ConfigError, .technicalLimitReached(8))
        }
    }
}

final class EnergyTests: XCTestCase {
    func testBatterySlowsDownAndDoesNotUse120() {
        let policy = EnergyPolicy.tickPolicy(
            onBattery: true,
            pauseOnBattery: false,
            sleeping: false,
            screenLocked: false,
            likelyFullScreen: false,
            pauseInFullScreen: false,
            anyStickerVisible: true
        )
        XCTAssertFalse(policy.paused)
        XCTAssertEqual(policy.framesPerSecond, 20)
        XCTAssertLessThan(policy.framesPerSecond, 120)
    }

    func testSleepLockAndHiddenPause() {
        for flag in [
            (true, false, false, true),
            (false, true, false, true),
            (false, false, false, false),
        ] {
            let policy = EnergyPolicy.tickPolicy(
                onBattery: false,
                pauseOnBattery: false,
                sleeping: flag.0,
                screenLocked: flag.1,
                likelyFullScreen: false,
                pauseInFullScreen: false,
                anyStickerVisible: flag.3
            )
            XCTAssertTrue(policy.paused)
        }
    }

    func testFullScreenPauseIsOptIn() {
        let screen = ScreenSnapshot(
            displayID: 1,
            visibleFrame: UnitRect(x: 0, y: 0, width: 1440, height: 900),
            fullFrame: UnitRect(x: 0, y: 0, width: 1440, height: 900),
            isPrimary: true
        )
        XCTAssertTrue(FullScreenHeuristic.isLikelyFullScreen(screen: screen, ourAppIsFrontmost: false))
        XCTAssertFalse(FullScreenHeuristic.isLikelyFullScreen(screen: screen, ourAppIsFrontmost: true))
        let paused = EnergyPolicy.tickPolicy(
            onBattery: false,
            pauseOnBattery: false,
            sleeping: false,
            screenLocked: false,
            likelyFullScreen: true,
            pauseInFullScreen: true,
            anyStickerVisible: true
        )
        XCTAssertTrue(paused.paused)
        let running = EnergyPolicy.tickPolicy(
            onBattery: false,
            pauseOnBattery: false,
            sleeping: false,
            screenLocked: false,
            likelyFullScreen: true,
            pauseInFullScreen: false,
            anyStickerVisible: true
        )
        XCTAssertFalse(running.paused)
        XCTAssertEqual(running.framesPerSecond, 60)
    }
}
