import AppKit
import ImageIO
import StikkiCore
import UniformTypeIdentifiers

enum CharacterImportKind {
    case riv
    case gif
    case hover
    case click
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private(set) var store: ConfigStore!
    var controllers: [String: StickerController] = [:]
    var order: [String] = []
    var packs: [LoadedPack] = []
    var bundledPackIDs: Set<String> = []
    var license: License?
    var chatClock: ChatClock?
    var chatPanels: [NSPanel] = []
    var badgeCounts: [String: Int] = [:]
    var updatePage: URL?
    var callActive = false
    var lowPower = false
    let hotkeys = HotkeyCenter()
    var creator: NewStickerController?
    var proPanel: ProWindowController?
    var welcome: OnboardingController?
    var settingsPanel: SettingsPanel?
    private let driver = FrameDriver()
    private var statusItem: NSStatusItem!
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var housekeeping: Timer?
    private var picker: AppPickerController!
    private var characterPicker: CharacterPickerController!
    private var settings: SettingsController!
    private var pendingCharacter: CharacterSource = .builtin
    private var pressedID: String?
    private var pressStart = NSPoint.zero
    private var pressLast = NSPoint.zero
    private var pressMoved = false
    private var systemSleeping = false
    private var displaysSleeping = false
    private var screenLocked = false
    private var lastAnimate: CFTimeInterval = 0
    private var peekUntil: CFTimeInterval = 0
    private var lastRaised: Bool?
    var desktopIconSize = FinderDesktop.fallbackIconSize
    var desktopTextSize = FinderDesktop.fallbackTextSize
    private var desktopPollAt: TimeInterval = 0

    var isPeeking: Bool { CACurrentMediaTime() < peekUntil }

    var stickersRaised: Bool {
        store.config.stickersAboveWindows || isPeeking
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if ProcessInfo.processInfo.environment["STIKKI_SMOKE"] == "1" {
            store = openStore()
            return
        }
        store = openStore()
        noteDesktopMetrics()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = MenuGlyph.image()
        image.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.setAccessibilityLabel("Stikki")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        picker = AppPickerController()
        characterPicker = CharacterPickerController()
        settings = SettingsController()
        settings.onLogin = { [weak self] enabled in self?.setLogin(enabled) ?? "Настройки ещё не готовы." }
        settings.onPauseOnBattery = { [weak self] enabled in self?.setFlag { $0.pauseOnBattery = enabled } }
        settings.onPauseInFullScreen = { [weak self] enabled in self?.setFlag { $0.pauseInFullScreen = enabled } }
        settings.onThresholds = { [weak self] bored, sleepy, neglected, happy in
            self?.setFlag {
                $0.boredAfterSeconds = bored
                $0.sleepyAfterSeconds = sleepy
                $0.neglectedAfterSeconds = neglected
                $0.happyAfterLaunchSeconds = happy
            }
        }
        installObservers()
        installMonitors()
        bootstrapSession()
        for record in store.config.stickers where !record.suspendedByLimit {
            install(record, autoplace: record.placement == nil)
        }
        applyDesktopSizes()
        housekeeping = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.updatePassthrough(NSEvent.mouseLocation)
            self.pulseEnvironment()
            self.refreshPolicy()
            self.refreshDesktopIconMetrics()
        }
        refreshPolicy()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        desktopPollAt = 0
        refreshDesktopIconMetrics()
    }

    func applicationWillTerminate(_ notification: Notification) {
        housekeeping?.invalidate()
        driver.stop()
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let make = item(L10n.text("menu.new", "Новый стикер"), #selector(newSticker))
        make.keyEquivalent = "n"
        make.keyEquivalentModifierMask = .command
        menu.addItem(make)
        let hidden = controllers.values.allSatisfy(\.concealed) && !controllers.isEmpty
        let toggle = item(hidden ? L10n.text("menu.show", "Показать все") : L10n.text("menu.hide", "Скрыть все"), hidden ? #selector(showAll) : #selector(hideAll))
        menu.addItem(toggle)
        let above = item(L10n.text("menu.above", "Поверх окон"), #selector(toggleAboveWindows))
        above.state = store.config.stickersAboveWindows ? .on : .off
        menu.addItem(above)
        let paused = store.config.animationsPaused
        menu.addItem(item(paused ? L10n.text("menu.resume", "Продолжить анимации") : L10n.text("menu.pause", "Пауза анимаций"), #selector(togglePause)))
        menu.addItem(.separator())
        menu.addItem(item(L10n.text("menu.settings", "Настройки…"), #selector(showSettings)))
        menu.addItem(item(L10n.text("menu.pro", "Pro…"), #selector(showPro)))
        if updatePage != nil {
            menu.addItem(item(L10n.text("menu.update", "Доступно обновление"), #selector(showUpdate)))
        }
        menu.addItem(.separator())
        menu.addItem(item(L10n.text("menu.quit", "Выход"), #selector(quit)))
    }

    func refreshPolicy() {
        let now = Date()
        for sticker in controllers.values {
            if let until = sticker.record.hiddenUntil, until <= now {
                sticker.record.hiddenUntil = nil
                try? store.update(sticker.record)
            }
            if sticker.shouldBeVisible {
                if !sticker.panel.isVisible { sticker.show() }
            } else if sticker.panel.isVisible {
                sticker.hide()
            }
        }
        let policy = EnergyPolicy.tickPolicy(
            onBattery: PowerSource.isOnBattery(),
            pauseOnBattery: store.config.pauseOnBattery,
            sleeping: systemSleeping || displaysSleeping,
            screenLocked: screenLocked,
            likelyFullScreen: ScreenBridge.likelyFullScreen(ourAppIsFrontmost: false),
            pauseInFullScreen: store.config.pauseInFullScreen,
            anyStickerVisible: controllers.values.contains(where: \.isOnScreen),
            lowPowerMode: lowPower,
            pauseOnLowPower: store.config.pauseOnLowPower,
            callActive: callActive,
            pauseOnCall: store.config.pauseOnCall,
            userPaused: store.config.animationsPaused
        )
        let fps = policy.paused ? 0 : EnergyPolicy.animationFramesPerSecond
        if policy.paused {
            driver.stop()
            lastAnimate = 0
            controllers.values.forEach { $0.setAnimating(false, fps: 0) }
        } else {
            for sticker in controllers.values {
                let occluded = !sticker.panel.occlusionState.contains(.visible)
                sticker.setAnimating(StickerMotion.shouldAdvance(onScreen: sticker.isOnScreen, occluded: occluded), fps: fps)
            }
            startDriver(fps: fps)
        }
    }

    func handleDrop(_ urls: [URL], on sticker: StickerController) {
        if let app = urls.first(where: { $0.pathExtension.lowercased() == "app" }) {
            rebind(sticker, to: ApplicationCatalog.describe(app))
            return
        }
        if let riv = urls.first(where: { $0.pathExtension.lowercased() == "riv" }) {
            guard let stored = storedRiv(riv) else { return }
            sticker.record.character = CharacterSource(kind: .riveFile, path: stored.path)
            sticker.canvas.load(sticker.record.character)
            try? store.update(sticker.record)
            return
        }
        if let image = urls.first(where: { ["gif", "png", "apng"].contains($0.pathExtension.lowercased()) }) {
            guard let stored = storedImage(image) else { return }
            sticker.record.character = CharacterSource(kind: .gif, path: stored.path)
            sticker.canvas.load(sticker.record.character)
            try? store.update(sticker.record)
        }
    }

    func beginRebind(_ sticker: StickerController) {
        picker.onPick = { [weak self, weak sticker] row in
            guard let self, let sticker else { return }
            self.rebind(sticker, to: row)
        }
        picker.show()
    }

    func importCharacter(into sticker: StickerController, kind: CharacterImportKind) {
        switch kind {
        case .riv:
            guard let url = pickFile(title: "Файл .riv", extensions: ["riv"]), let stored = storedRiv(url) else { return }
            sticker.record.character = CharacterSource(kind: .riveFile, path: stored.path)
        case .gif:
            guard let url = pickFile(title: "GIF или APNG", extensions: ["gif", "png", "apng"]), let stored = storedImage(url) else { return }
            sticker.record.character = CharacterSource(kind: .gif, path: stored.path)
        case .hover, .click:
            guard sticker.record.character.kind == .gif else {
                Alerts.show(text: "Отдельные кадры наведения и клика есть только у GIF.")
                return
            }
            guard let url = pickFile(title: "GIF или APNG", extensions: ["gif", "png", "apng"]), let stored = storedImage(url) else { return }
            var character = sticker.record.character
            if kind == .hover {
                character.hoverPath = stored.path
            } else {
                character.clickPath = stored.path
            }
            sticker.record.character = character
        }
        sticker.canvas.load(sticker.record.character)
        try? store.update(sticker.record)
    }

    func remove(_ sticker: StickerController) {
        sticker.hide()
        sticker.panel.close()
        controllers.removeValue(forKey: sticker.record.id)
        order.removeAll { $0 == sticker.record.id }
        try? store.remove(id: sticker.record.id)
        refreshPolicy()
    }

    func installSuspendedStickers() {
        for record in store.config.stickers where controllers[record.id] == nil && !record.suspendedByLimit {
            install(record, autoplace: record.placement == nil)
        }
    }

    func noteDesktopMetrics() {
        let metrics = FinderDesktopReader.current()
        desktopIconSize = metrics.iconSize
        desktopTextSize = metrics.textSize
    }

    func applyDesktopSizes() {
        desktopPollAt = Date().timeIntervalSinceReferenceDate
        for sticker in controllers.values where sticker.record.matchDesktop {
            sticker.applyMatchDesktop(iconSize: desktopIconSize, textSize: desktopTextSize)
        }
    }

    func refreshDesktopIconMetrics() {
        let now = Date().timeIntervalSinceReferenceDate
        if now - desktopPollAt < 30 { return }
        desktopPollAt = now
        let previousIcon = desktopIconSize
        let previousText = desktopTextSize
        noteDesktopMetrics()
        guard previousIcon != desktopIconSize || previousText != desktopTextSize else { return }
        for sticker in controllers.values where sticker.record.matchDesktop {
            sticker.applyMatchDesktop(iconSize: desktopIconSize, textSize: desktopTextSize)
        }
    }

    func openStore() -> ConfigStore {
        let directory = AppResources.supportDirectory()
        let unlimited = AppResources.devUnlimited
        if let store = try? ConfigStore(directory: directory, isPro: LicenseFile.load() != nil, devUnlimited: unlimited) { return store }
        let broken = directory.appendingPathComponent("config.json")
        let aside = directory.appendingPathComponent("config-broken-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: broken, to: aside)
        if let store = try? ConfigStore(directory: directory, isPro: LicenseFile.load() != nil, devUnlimited: unlimited) { return store }
        let fallback = FileManager.default.temporaryDirectory.appendingPathComponent("Stikki", isDirectory: true)
        return try! ConfigStore(directory: fallback, isPro: false, devUnlimited: unlimited)
    }

    func install(_ record: StickerRecord, autoplace: Bool) {
        let sticker = StickerController(record: record, owner: self)
        controllers[record.id] = sticker
        order.append(record.id)
        let occupied = controllers.values.filter { $0 !== sticker }.map { $0.panel.frame.unitRect }
        if autoplace || record.placement == nil {
            sticker.placeOnDesktop(occupied: occupied)
        } else {
            sticker.restorePlacement()
            if sticker.panel.frame.width < 48 || sticker.panel.frame.height < 48 {
                sticker.placeOnDesktop(occupied: occupied)
            }
        }
        if sticker.record.matchDesktop {
            sticker.applyMatchDesktop(iconSize: desktopIconSize, textSize: desktopTextSize)
        } else {
            sticker.ensureLabelBelow()
        }
        if sticker.shouldBeVisible {
            sticker.show()
        }
    }

    private func installObservers() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(systemWillSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(systemDidWake), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(displaysDidSleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(displaysDidWake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(spaceChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(otherAppActivated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(otherAppActivated(_:)), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(self, selector: #selector(didLock), name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        distributed.addObserver(self, selector: #selector(didUnlock), name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)
    }

    private func installMonitors() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
            return event
        }
    }

    private func handle(_ event: NSEvent) {
        let cursor = NSEvent.mouseLocation
        switch event.type {
        case .mouseMoved:
            updatePassthrough(cursor)
        case .leftMouseDown:
            updatePassthrough(cursor)
            guard let hit = interactiveSticker(at: cursor) else { return }
            pressedID = hit.record.id
            pressStart = cursor
            pressLast = cursor
            pressMoved = false
            noteFront(hit)
        case .leftMouseDragged:
            guard let id = pressedID, let sticker = controllers[id] else { return }
            if hypot(cursor.x - pressStart.x, cursor.y - pressStart.y) > 4 { pressMoved = true }
            if pressMoved, !sticker.record.pinned {
                sticker.move(dx: cursor.x - pressLast.x, dy: cursor.y - pressLast.y)
            }
            pressLast = cursor
        case .leftMouseUp:
            guard let id = pressedID, let sticker = controllers[id] else {
                pressedID = nil
                return
            }
            pressedID = nil
            if pressMoved {
                sticker.savePlacement()
            } else if sticker.accepts(cursor) {
                sticker.activateApp()
            }
        case .rightMouseDown:
            updatePassthrough(cursor)
            guard let hit = interactiveSticker(at: cursor) else { return }
            noteFront(hit)
            hit.showMenu()
        default:
            break
        }
    }

    private func updatePassthrough(_ cursor: NSPoint) {
        for sticker in controllers.values {
            let inside = sticker.accepts(cursor) || sticker.record.id == pressedID
            sticker.panel.ignoresMouseEvents = !inside
        }
    }

    private func topSticker(at point: NSPoint) -> StickerController? {
        for id in order.reversed() {
            if let sticker = controllers[id], sticker.accepts(point) { return sticker }
        }
        return nil
    }

    /// Click, drag, and the context menu start only when the mouse-down reaches the figure.
    /// Transparent pixels still miss: `accepts` is the figure mask. The sticker ignores the
    /// mouse, so on an open desktop the hit is Finder's desktop window at the same level.
    /// That click still counts. A normal window above the sticker does not open the folder,
    /// move it, or show its menu. A raised sticker sits above those windows, so the same
    /// test still accepts the click. Levels are unchanged.
    private func interactiveSticker(at point: NSPoint) -> StickerController? {
        let topHit = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
        let sticker = controllers.values.first(where: { $0.panel.windowNumber == topHit && $0.accepts(point) })
            ?? topSticker(at: point)
        guard let sticker else { return nil }
        let stickerLevel = sticker.panel.level.rawValue
        let topHitLevel: Int
        if topHit == 0 || topHit == sticker.panel.windowNumber {
            topHitLevel = stickerLevel
        } else if let level = ClickWindowLevel.of(windowID: topHit) {
            topHitLevel = level
        } else {
            return nil
        }
        guard StickerClick.reaches(
            stickerWindowID: sticker.panel.windowNumber,
            stickerLevel: stickerLevel,
            topHit: topHit,
            topHitLevel: topHitLevel
        ) else { return nil }
        return sticker
    }

    private func noteFront(_ sticker: StickerController) {
        order.removeAll { $0 == sticker.record.id }
        order.append(sticker.record.id)
        sticker.bringToFront()
    }

    private func animate() {
        let cursor = NSEvent.mouseLocation
        updatePassthrough(cursor)
        let now = CACurrentMediaTime()
        let dt = lastAnimate == 0 ? 1.0 / 60.0 : min(0.1, now - lastAnimate)
        lastAnimate = now
        let idle = SystemIdle.seconds()
        let config = store.config
        let top = topSticker(at: cursor)?.record.id
        for sticker in controllers.values {
            let occluded = !sticker.panel.occlusionState.contains(.visible)
            guard StickerMotion.shouldAdvance(onScreen: sticker.isOnScreen, occluded: occluded) else { continue }
            sticker.advance(cursor: cursor, idle: idle, config: config, dt: dt, hovered: sticker.record.id == top)
        }
        considerChat(now: now)
        let raised = stickersRaised
        if lastRaised != raised {
            lastRaised = raised
            applyRaisedLevels()
        }
    }

    private func startDriver(fps: Double) {
        driver.onFrame = { [weak self] in self?.animate() }
        driver.setFramesPerSecond(fps)
        if !driver.isRunning {
            driver.start()
        }
    }

    private func restoreVisible() {
        for sticker in controllers.values where sticker.record.id != pressedID {
            sticker.restorePlacement()
        }
    }

    func setFlag(_ change: (inout StikkiConfig) -> Void) {
        var config = store.config
        change(&config)
        try? store.replaceConfig(config)
        applyRaisedLevels()
        refreshPolicy()
    }

    func applyRaisedLevels() {
        for sticker in controllers.values {
            sticker.applyLevel()
        }
    }

    func peek(seconds: Double) {
        let duration = StikkiCommandParser.peekSeconds(String(seconds))
        peekUntil = CACurrentMediaTime() + duration
        lastRaised = true
        applyRaisedLevels()
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self else { return }
            self.lastRaised = self.stickersRaised
            self.applyRaisedLevels()
        }
    }

    func tapSticker(index: Int) {
        let visible = order.compactMap { controllers[$0] }.filter(\.shouldBeVisible)
        guard visible.indices.contains(index) else {
            NSLog("Stikki: нет стикера %d", index)
            return
        }
        visible[index].activateApp()
    }

    @objc func toggleAboveWindows() {
        setFlag { $0.stickersAboveWindows.toggle() }
    }

    func setLogin(_ enabled: Bool) -> String? {
        do {
            let status = try LoginItem.setEnabled(enabled)
            setFlag { $0.launchAtLogin = enabled }
            if enabled && status == .requiresApproval {
                Alerts.show(text: "macOS ждёт подтверждения в Системных настройках → Основные → Объекты входа.")
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func rebind(_ sticker: StickerController, to row: ApplicationCatalog.Row) {
        sticker.record.bundleIdentifier = row.bundleIdentifier
        sticker.record.appPath = row.url.path
        sticker.record.bookmarkBase64 = AppLaunch.bookmark(for: row.url)
        sticker.record.displayName = row.name
        sticker.record.lastOpenedAt = nil
        sticker.panel.title = row.name
        try? store.update(sticker.record)
    }

    private func create(_ row: ApplicationCatalog.Row) {
        guard canAdd(alert: true) else { return }
        let match = store.config.defaultMatchDesktop
        let record = StickerRecord(
            id: UUID().uuidString,
            bundleIdentifier: row.bundleIdentifier,
            bookmarkBase64: AppLaunch.bookmark(for: row.url),
            appPath: row.url.path,
            displayName: row.name,
            character: pendingCharacter,
            side: match ? DesktopFit.viewportSide(iconSize: desktopIconSize) : store.config.defaultSide,
            stayOnTop: store.config.defaultStayOnTop,
            matchDesktop: match
        )
        do {
            try store.add(record)
        } catch {
            Alerts.show(text: "Не удалось записать конфиг.")
            return
        }
        install(record, autoplace: true)
        refreshPolicy()
    }

    func canAdd(alert: Bool) -> Bool {
        store.devUnlimited = AppResources.devUnlimited
        store.isPro = license != nil
        if StickerLimits.canAdd(current: store.config.stickers.count, isPro: store.isPro, devUnlimited: store.devUnlimited) {
            return true
        }
        if alert {
            if store.isPro {
                Alerts.show(text: L10n.text("limit.safety", "Слишком много стикеров для одного стола."))
            } else {
                Alerts.show(text: L10n.text("limit.free", "Бесплатно три стикера. Pro снимает лимит."))
                showPro()
            }
        }
        return false
    }

    private func pickFile(title: String, extensions: [String]) -> URL? {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = extensions.compactMap { UTType(filenameExtension: $0) }
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func storedRiv(_ url: URL) -> URL? {
        guard let data = try? Data(contentsOf: url) else {
            Alerts.show(text: "Не удалось прочитать файл.")
            return nil
        }
        do {
            let issues = RiveStandard.validate(try RivCatalog.describe(data))
            if !issues.isEmpty {
                Alerts.show(text: issues.map(\.description).joined(separator: "\n"))
                return nil
            }
        } catch let error as RivReadError {
            switch error {
            case .unknownProperty(let key):
                Alerts.show(text: "В файле есть свойство \(key), которого нет в карте прототипа. Экспортируйте .riv с базовыми свойствами или проверьте стандарт персонажа.")
            default:
                Alerts.show(text: "Файл не похож на .riv версии 7.")
            }
            return nil
        } catch {
            Alerts.show(text: "Файл не удалось разобрать.")
            return nil
        }
        return copyIntoCharacters(url)
    }

    private func storedImage(_ url: URL) -> URL? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0 else {
            Alerts.show(text: "ImageIO не открыл этот файл как GIF или APNG.")
            return nil
        }
        return copyIntoCharacters(url)
    }

    private func copyIntoCharacters(_ url: URL) -> URL? {
        let destination = AppResources.importsDirectory().appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
        do {
            try FileManager.default.copyItem(at: url, to: destination)
            return destination
        } catch {
            Alerts.show(text: "Не удалось скопировать файл в Application Support.")
            return nil
        }
    }

    func dollNames() -> [String] {
        DollDiscovery.characters(in: AppResources.dollsDirectory()).map(\.name)
    }

    @objc private func newSticker() {
        guard canAdd(alert: true) else { return }
        presentCreator()
    }

    @objc private func togglePause() {
        setFlag { $0.animationsPaused.toggle() }
    }

    @objc private func showPro() { presentPro() }

    @objc private func showUpdate() {
        if let updatePage { NSWorkspace.shared.open(updatePage) }
    }

    private func characterOptions() -> [CharacterOption] {
        var options = [CharacterOption(title: "Dot", source: .builtin)]
        options += dollNames().map { CharacterOption(title: $0, source: .vectorDoll(named: $0)) }
        return options
    }

    @objc func showAll() {
        for sticker in controllers.values {
            sticker.concealed = false
            sticker.record.hiddenUntil = nil
            try? store.update(sticker.record)
            sticker.show()
        }
        refreshPolicy()
    }

    @objc func hideAll() {
        for sticker in controllers.values {
            sticker.concealed = true
            sticker.hide()
        }
        refreshPolicy()
    }

    @objc private func showSettings() { presentSettings() }

    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func systemWillSleep() {
        systemSleeping = true
        refreshPolicy()
    }

    @objc private func systemDidWake() {
        systemSleeping = false
        restoreVisible()
        refreshPolicy()
    }

    @objc private func displaysDidSleep() {
        displaysSleeping = true
        refreshPolicy()
    }

    @objc private func displaysDidWake() {
        displaysSleeping = false
        restoreVisible()
        refreshPolicy()
    }

    @objc private func spaceChanged() { restoreVisible() }

    @objc private func screensChanged() {
        restoreVisible()
        refreshPolicy()
    }

    @objc private func didLock() {
        screenLocked = true
        refreshPolicy()
    }

    @objc private func didUnlock() {
        screenLocked = false
        refreshPolicy()
    }

    @objc private func otherAppActivated(_ notification: Notification) {
        let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        guard let bundleID = application?.bundleIdentifier else { return }
        let now = Date()
        for sticker in controllers.values where sticker.record.bundleIdentifier == bundleID {
            sticker.record.lastOpenedAt = now
            try? store.update(sticker.record)
        }
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        return entry
    }
}
