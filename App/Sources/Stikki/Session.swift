import AppKit
import StikkiCore

extension AppDelegate {
    /// One shared frame clock, hidden stickers are not advanced, the alpha mask is a single replaced buffer,
    /// the flight overlay and speech panels are dismissed instead of accumulated, and the WebKit page is not reloaded per frame.
    func bootstrapSession() {
        license = LicenseFile.load()
        store.isPro = license != nil
        reloadPacks()
        chatClock = ChatClock(now: CACurrentMediaTime(), unit: 0.4)
        hotkeys.onFire = { [weak self] in self?.peek(seconds: 10) }
        applyHotkey()
        if store.config.stickers.isEmpty && !store.config.didCompleteOnboarding {
            seedFirstSticker()
            presentOnboarding()
        }
        UpdateChecker.checkIfDue(localVersion: Product.version) { [weak self] page in
            self?.updatePage = page
        }
    }

    func pulseEnvironment() {
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        callActive = store.config.pauseOnCall && CallPresence.microphoneInUse()
        if store.config.badgesEnabled {
            badgeCounts = DockBadgeReader.countsByBundleID()
        } else {
            badgeCounts = [:]
        }
        for sticker in controllers.values {
            guard sticker.record.targetKind == .application, let bundle = sticker.record.bundleIdentifier else {
                sticker.badgeActive = false
                continue
            }
            sticker.badgeActive = (badgeCounts[bundle] ?? 0) > 0
        }
    }

    func dollDirectory(for source: CharacterSource) -> URL? {
        guard source.kind == .vectorDoll, let name = source.path else { return nil }
        if let directory = PackLibrary.characterDirectory(in: packs, source: source, isPro: store.isPro, bundledIDs: bundledPackIDs) {
            return directory
        }
        if source.packID != nil { return nil }
        let loose = AppResources.dollsDirectory().appendingPathComponent(name, isDirectory: true)
        if FileManager.default.fileExists(atPath: loose.path) { return loose }
        return nil
    }

    func openTarget(_ sticker: StickerController) {
        AppLaunch.open(sticker.record) { [weak sticker] opened in
            if !opened { sticker?.playAlert() }
        }
        let from = LookPoint(x: sticker.panel.frame.midX, y: sticker.panel.frame.midY)
        let destination = landing(for: sticker, from: from)
        let category = CategoryTable.category(bundleIdentifier: sticker.record.bundleIdentifier, displayName: sticker.record.displayName)
        let kind = OpeningPlanner.resolve(
            manual: sticker.record.openingAnimation,
            characterOpening: opening(for: sticker.record.character),
            category: category
        )
        let shot = OpeningPlanner.shot(kind: kind, from: from, to: destination, enabled: store.config.openingAnimationsEnabled)
        OpeningOverlay.play(shot)
    }

    func pickTarget(for sticker: StickerController, kind: LaunchTargetKind) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = kind == .file
        panel.canChooseDirectories = kind == .folder
        panel.allowsMultipleSelection = false
        panel.begin { [weak self, weak sticker] response in
            guard let self, let sticker, response == .OK, let url = panel.url else { return }
            sticker.record.targetKind = kind
            sticker.record.linkURL = nil
            sticker.record.bundleIdentifier = nil
            sticker.record.appPath = url.path
            sticker.record.bookmarkBase64 = AppLaunch.bookmark(for: url)
            sticker.record.displayName = url.lastPathComponent
            sticker.record.lastOpenedAt = nil
            sticker.panel.title = sticker.record.displayName
            sticker.layoutCaption()
            try? self.store.update(sticker.record)
        }
    }

    func pickLink(for sticker: StickerController) {
        let alert = NSAlert()
        alert.messageText = L10n.text("link.title", "Ссылка")
        alert.informativeText = L10n.text("link.body", "Адрес http, https или mailto.")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = sticker.record.linkURL ?? "https://"
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: L10n.text("common.cancel", "Отмена"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let raw = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" || scheme == "mailto" else {
            Alerts.show(text: L10n.text("link.bad", "Нужна ссылка http, https или mailto."))
            return
        }
        sticker.record.targetKind = .link
        sticker.record.linkURL = raw
        sticker.record.bundleIdentifier = nil
        sticker.record.appPath = nil
        sticker.record.bookmarkBase64 = nil
        sticker.record.displayName = url.host ?? raw
        sticker.panel.title = sticker.record.displayName
        sticker.layoutCaption()
        try? store.update(sticker.record)
    }

    func presentCreator() {
        let panel = creator ?? NewStickerController()
        creator = panel
        panel.onNeedPro = { [weak self] in self?.presentPro() }
        panel.onImportPack = { [weak self] url in self?.importPacks([url]) }
        panel.onCreate = { [weak self] record in self?.commitNew(record) }
        let limit = StickerLimits.maxFreeStickers
        panel.show(
            packs: packs,
            isPro: license != nil || store.isPro,
            used: store.config.visibleStickers.count,
            limit: limit,
            bundledIDs: bundledPackIDs
        )
    }

    func presentPro() {
        let panel = proPanel ?? ProWindowController()
        proPanel = panel
        panel.onActivate = { [weak self] token in
            guard let self else { return .rejected }
            switch LicenseFile.save(token) {
            case .accepted(let unlocked):
                self.license = unlocked
                self.store.isPro = true
                self.store.reapplyCeiling()
                self.installSuspendedStickers()
                return .accepted
            case .rejected:
                return .rejected
            case .notWritten:
                return .notWritten
            }
        }
        panel.show(unlocked: license != nil)
    }

    func presentSettings() {
        let panel = settingsPanel ?? SettingsPanel()
        settingsPanel = panel
        panel.onLogin = { [weak self] enabled in
            guard let self else { return nil }
            return self.setLogin(enabled)
        }
        panel.onFlag = { [weak self] keyPath, value in
            self?.setFlag { $0[keyPath: keyPath] = value }
        }
        panel.onSide = { [weak self] side in self?.setFlag { $0.defaultSide = side } }
        panel.onHotkey = { [weak self] code, modifiers in
            self?.setFlag {
                $0.hotkeyKeyCode = code
                $0.hotkeyModifiers = modifiers
            }
            self?.applyHotkey()
        }
        panel.onBadges = { [weak self] enabled in
            if enabled && !DockBadgeReader.isTrusted { _ = DockBadgeReader.prompt() }
            self?.setFlag { $0.badgesEnabled = enabled }
        }
        panel.onExport = { [weak self] in self?.exportLayout() }
        panel.onImport = { [weak self] in self?.importLayout() }
        panel.onReset = { [weak self] in self?.resetLayout() }
        panel.show(store.config, loginOn: LoginItem.isEnabled)
    }

    func considerChat(now: CFTimeInterval) {
        guard var clock = chatClock else { return }
        let centers = controllers.values.filter(\.isOnScreen).map { controller in
            (id: controller.record.id, point: LookPoint(x: controller.panel.frame.midX, y: controller.panel.frame.midY))
        }
        let turn = clock.take(
            now: now,
            enabled: store.config.characterChatEnabled,
            centers: centers,
            unit: Double.random(in: 0...1),
            phraseIndex: Int.random(in: 0..<NeighborChat.phrases.count)
        )
        chatClock = clock
        guard let turn else { return }
        closeChat()
        if let left = controllers[turn.leftID], let right = controllers[turn.rightID] {
            chatPanels.append(SpeechBubble.show(turn.leftLine, near: left.panel.frame))
            chatPanels.append(SpeechBubble.show(turn.rightLine, near: right.panel.frame))
            let leftPoint = LookPoint(x: left.panel.frame.midX, y: left.panel.frame.midY)
            let rightPoint = LookPoint(x: right.panel.frame.midX, y: right.panel.frame.midY)
            left.partnerLook = NeighborChat.look(from: leftPoint, to: rightPoint)
            right.partnerLook = NeighborChat.look(from: rightPoint, to: leftPoint)
            left.partnerUntil = now + 6
            right.partnerUntil = now + 6
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.closeChat() }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard store != nil else { return }
        let commands = urls.filter { $0.scheme?.lowercased() == "stikki" }
        let files = urls.filter { $0.scheme?.lowercased() != "stikki" }
        for url in commands {
            handle(url)
        }
        if !files.isEmpty { importPacks(files) }
    }

    private func handle(_ url: URL) {
        guard let command = StikkiCommandParser.parse(url) else {
            NSLog("Stikki: не понял ссылку %@", url.absoluteString)
            return
        }
        switch command {
        case .demo:
            placeDemo()
        case .peek(let seconds):
            peek(seconds: seconds)
        case .tap(let index):
            tapSticker(index: index)
        case .addApplication(let target, let packID, let characterID):
            guard let resolved = resolveApplication(target) else { return }
            let source = dollSource(packID: packID, characterID: characterID, fallback: "mochi")
            addLinked(StickerRecord(
                id: UUID().uuidString,
                bundleIdentifier: resolved.bundle,
                bookmarkBase64: AppLaunch.bookmark(for: resolved.url),
                appPath: resolved.url.path,
                displayName: resolved.name,
                character: source,
                targetKind: .application
            ))
        case .addFolder(let path):
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                NSLog("Stikki: нет папки %@", path)
                return
            }
            let source = dollSource(packID: nil, characterID: nil, fallback: "docs")
            addLinked(StickerRecord(
                id: UUID().uuidString,
                bundleIdentifier: nil,
                bookmarkBase64: AppLaunch.bookmark(for: url),
                appPath: url.path,
                displayName: url.lastPathComponent,
                character: source,
                targetKind: .folder
            ))
        }
    }

    private func placeDemo() {
        welcome?.closeWithoutFinishing()
        welcome = nil
        let telegram = telegramApplication()
        let downloads = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true).path
        let plan = DemoScript.plan(
            telegramInstalled: telegram != nil,
            telegramPath: telegram?.url.path,
            telegramBundle: telegram?.bundle,
            downloadsPath: downloads
        )
        var records: [StickerRecord] = []
        for item in plan {
            if item.targetKind == .application, !FileManager.default.fileExists(atPath: item.appPath) {
                NSLog("Stikki: нет приложения %@", item.appPath)
                continue
            }
            let source = dollSource(packID: item.packID, characterID: item.characterID, fallback: item.fallbackCharacterID)
            let url = URL(fileURLWithPath: item.appPath)
            records.append(StickerRecord(
                id: UUID().uuidString,
                bundleIdentifier: item.bundleIdentifier,
                bookmarkBase64: item.storesBookmark ? AppLaunch.bookmark(for: url) : nil,
                appPath: item.appPath,
                displayName: item.displayName,
                character: source,
                side: DesktopGrid.standardSide,
                stayOnTop: store.config.stickersAboveWindows,
                targetKind: item.targetKind
            ))
        }
        for sticker in controllers.values {
            sticker.hide()
            sticker.panel.close()
        }
        controllers.removeAll()
        order.removeAll()
        var config = store.config
        config.stickers = records
        config.didCompleteOnboarding = true
        do {
            try store.replaceConfig(config)
        } catch {
            NSLog("Stikki: не записал демо: %@", "\(error)")
            return
        }
        for record in store.config.visibleStickers {
            install(record, autoplace: true)
        }
        refreshPolicy()
    }

    private func addApplication(path: String, bundle: String, name: String, character: String) {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            NSLog("Stikki: нет приложения %@", path)
            return
        }
        let source = dollSource(packID: "starter", characterID: character, fallback: character)
        addLinked(StickerRecord(
            id: UUID().uuidString,
            bundleIdentifier: bundle,
            bookmarkBase64: AppLaunch.bookmark(for: url),
            appPath: url.path,
            displayName: name,
            character: source,
            targetKind: .application
        ))
    }

    private func resolveApplication(_ target: String) -> (url: URL, bundle: String?, name: String)? {
        if target.hasPrefix("/") || target.contains("/") || target.hasSuffix(".app") {
            let url = URL(fileURLWithPath: (target as NSString).expandingTildeInPath)
            guard FileManager.default.fileExists(atPath: url.path) else {
                NSLog("Stikki: нет приложения %@", target)
                return nil
            }
            let row = ApplicationCatalog.describe(url)
            return (url, row.bundleIdentifier, row.name)
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target) else {
            NSLog("Stikki: нет приложения %@", target)
            return nil
        }
        let row = ApplicationCatalog.describe(url)
        return (url, target, row.name)
    }

    private func telegramApplication() -> (url: URL, bundle: String)? {
        for bundle in ["ru.keepcoder.Telegram", "com.tdesktop.Telegram"] {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
                return (url, bundle)
            }
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Telegram.app").path
        for path in ["/Applications/Telegram.app", home] where FileManager.default.fileExists(atPath: path) {
            return (URL(fileURLWithPath: path), "ru.keepcoder.Telegram")
        }
        return nil
    }

    private func dollSource(packID: String?, characterID: String?, fallback: String) -> CharacterSource {
        if let characterID {
            if let packID,
               let pack = packs.first(where: { $0.manifest.id == packID }),
               PackLibrary.allows(pack, isPro: store.isPro, bundledIDs: bundledPackIDs),
               pack.characters.contains(where: { $0.id == characterID }) {
                return .vectorDoll(named: characterID, pack: packID)
            }
            if packID != nil {
                NSLog("Stikki: персонаж %@/%@ недоступен", packID ?? "", characterID)
            }
            if let source = characterSource(named: characterID) { return source }
        }
        return characterSource(named: fallback) ?? characterSource(named: "mochi") ?? .builtin
    }

    private func addLinked(_ record: StickerRecord) {
        guard canAdd(alert: true) else { return }
        var stored = record
        stored.side = store.config.defaultSide
        stored.stayOnTop = store.config.defaultStayOnTop
        stored.suspendedByLimit = false
        do {
            try store.add(stored)
        } catch {
            Alerts.show(text: L10n.text("limit.free", "Бесплатно три стикера. Pro снимает лимит."))
            return
        }
        install(stored, autoplace: true)
        refreshPolicy()
    }

    private func reloadPacks() {
        let roots = AppResources.packRoots()
        packs = PackLibrary.loadAll(userRoots: roots.user, bundledRoots: roots.bundled)
        bundledPackIDs = Set(packs.filter { $0.origin == .bundled }.map(\.manifest.id))
    }

    private func applyHotkey() {
        hotkeys.register(keyCode: store.config.hotkeyKeyCode, modifiers: store.config.hotkeyModifiers)
    }

    private func seedFirstSticker() {
        let source = characterSource(named: "mochi") ?? .builtin
        let finder = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        let record = StickerRecord(
            id: UUID().uuidString,
            bundleIdentifier: "com.apple.finder",
            bookmarkBase64: AppLaunch.bookmark(for: finder),
            appPath: finder.path,
            displayName: "Finder",
            character: source,
            side: store.config.defaultSide,
            stayOnTop: store.config.defaultStayOnTop,
            targetKind: .application
        )
        guard (try? store.add(record)) != nil else { return }
        install(record, autoplace: true)
    }

    private func presentOnboarding() {
        let panel = welcome ?? OnboardingController()
        welcome = panel
        let source = CharacterSource.vectorDoll(named: OnboardingDoll.characterID, pack: OnboardingDoll.packID)
        panel.onFinish = { [weak self] choice in
            guard let self else { return }
            self.setFlag { $0.didCompleteOnboarding = true }
            if let choice, let row = ApplicationCatalog.installed().first(where: { $0.name.localizedCaseInsensitiveContains(choice) }),
               let sticker = self.controllers.values.first {
                self.rebind(sticker, to: row)
            }
        }
        panel.show(character: OnboardingDoll.characterID, directory: dollDirectory(for: source))
    }

    private func commitNew(_ record: StickerRecord) {
        guard canAdd(alert: true) else { return }
        var stored = record
        stored.side = store.config.defaultSide
        stored.stayOnTop = store.config.defaultStayOnTop
        do {
            try store.add(stored)
        } catch {
            Alerts.show(text: L10n.text("limit.free", "Бесплатно три стикера. Pro снимает лимит."))
            return
        }
        install(stored, autoplace: true)
        refreshPolicy()
    }

    private func importPacks(_ urls: [URL]) {
        let root = AppResources.userPacksDirectory()
        var imported = false
        for url in urls where url.pathExtension.lowercased() == "zip" {
            do {
                _ = try PackInstaller.importZip(url, into: root)
                imported = true
            } catch {
                Alerts.show(text: L10n.text("pack.bad", "Этот архив не похож на пак Stikki."))
            }
        }
        guard imported else { return }
        reloadPacks()
        for sticker in controllers.values { sticker.reloadCharacter() }
        if creator != nil {
            presentCreator()
        }
    }

    private func opening(for source: CharacterSource) -> OpeningAnimation? {
        guard source.kind == .vectorDoll, let name = source.path else { return nil }
        if let packID = source.packID, let pack = packs.first(where: { $0.manifest.id == packID }) {
            return pack.characters.first { $0.id == name }?.opening
        }
        for pack in packs {
            if let character = pack.characters.first(where: { $0.id == name }) { return character.opening }
        }
        return nil
    }

    private func characterSource(named name: String) -> CharacterSource? {
        for pack in packs where PackLibrary.allows(pack, isPro: store.isPro, bundledIDs: bundledPackIDs) {
            if pack.characters.contains(where: { $0.id == name }) {
                return .vectorDoll(named: name, pack: pack.manifest.id)
            }
        }
        return nil
    }

    private func landing(for sticker: StickerController, from: LookPoint) -> LookPoint {
        if let x = sticker.record.lastWindowX, let y = sticker.record.lastWindowY {
            return LookPoint(x: x, y: y)
        }
        let screen = sticker.panel.screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return from }
        return LookPoint(x: screen.frame.midX, y: screen.frame.midY)
    }

    private func closeChat() {
        for panel in chatPanels { panel.orderOut(nil) }
        chatPanels.removeAll()
    }

    private func exportLayout() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "stikki-layout.json"
        panel.begin { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            guard let data = try? LayoutTransfer.exportData(self.store.config) else { return }
            try? data.write(to: url)
        }
    }

    private func importLayout() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.begin { [weak self] response in
            guard let self, response == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
            do {
                _ = try LayoutTransfer.import(data, into: self.store)
                self.reloadInstalled()
            } catch {
                Alerts.show(text: L10n.text("layout.bad", "Раскладка не подошла: слишком много стикеров или файл повреждён."))
            }
        }
    }

    private func resetLayout() {
        var fresh = StikkiConfig()
        fresh.didCompleteOnboarding = true
        try? store.replaceConfig(fresh)
        reloadInstalled()
        applyHotkey()
    }

    private func reloadInstalled() {
        for sticker in controllers.values {
            sticker.hide()
            sticker.panel.close()
        }
        controllers.removeAll()
        order.removeAll()
        for record in store.config.stickers where !record.suspendedByLimit {
            install(record, autoplace: record.placement == nil)
        }
        refreshPolicy()
    }
}
