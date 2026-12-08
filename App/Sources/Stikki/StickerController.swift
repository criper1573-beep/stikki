import AppKit
import StikkiCore

final class StickerController: NSObject {
    var record: StickerRecord
    weak var owner: AppDelegate?
    let panel: NSPanel
    let canvas: StickerCanvas
    /// Menu-bar “hide all”. Not written to disk. The one-hour hide is `record.hiddenUntil`.
    var concealed = false
    var badgeActive = false
    var partnerLook: LookVector?
    var partnerUntil: CFTimeInterval = 0
    var launchFailedUntil: CFTimeInterval = 0
    private let caption = PassThroughLabel(labelWithString: "")

    init(record: StickerRecord, owner: AppDelegate) {
        var record = record
        record.side = DesktopGrid.resolvedSide(record.side)
        self.record = record
        self.owner = owner
        let side = record.side
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: side, height: side),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        canvas = StickerCanvas(frame: NSRect(x: 0, y: 0, width: side, height: side))
        super.init()
        panel.title = record.displayName
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isExcludedFromWindowsMenu = true
        panel.acceptsMouseMovedEvents = true
        panel.isMovable = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.contentView = canvas
        clearWindowChrome()
        canvas.onDollFailed = { [weak self] in self?.playAlert() }
        applyLevel()
        caption.alignment = .center
        caption.font = .systemFont(ofSize: 11, weight: .semibold)
        caption.textColor = .labelColor
        caption.backgroundColor = NSColor.white.withAlphaComponent(0.92)
        caption.drawsBackground = true
        caption.isBezeled = false
        caption.isEditable = false
        caption.wantsLayer = true
        caption.layer?.cornerRadius = 6
        caption.stringValue = record.displayName
        canvas.addSubview(caption)
        canvas.load(record.character, dollDirectory: owner.dollDirectory(for: record.character))
        layoutCaption()
        canvas.onDrop = { [weak self] urls in
            guard let self, let owner = self.owner else { return }
            owner.handleDrop(urls, on: self)
        }
    }

    var isOnScreen: Bool { panel.isVisible && shouldBeVisible }

    var shouldBeVisible: Bool {
        if concealed { return false }
        if let until = record.hiddenUntil, until > Date() { return false }
        return true
    }

    func accepts(_ screenPoint: NSPoint) -> Bool {
        guard isOnScreen else { return false }
        let local = NSPoint(x: screenPoint.x - panel.frame.minX, y: screenPoint.y - panel.frame.minY)
        return canvas.accepts(local: local)
    }

    func show() {
        if panel.frame.width < 48 || panel.frame.height < 48 {
            placeOnDesktop(occupied: [])
        }
        clearWindowChrome()
        layoutCaption()
        panel.orderFrontRegardless()
        panel.setFrame(panel.frame, display: true)
    }

    private func clearWindowChrome() {
        panel.isOpaque = StickerWindowStyle.isOpaque
        panel.backgroundColor = .clear
        panel.hasShadow = StickerWindowStyle.hasShadow
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.isOpaque = false
        panel.contentView?.layer?.backgroundColor = NSColor.clear.cgColor
    }

    func hide() {
        panel.orderOut(nil)
        canvas.setAnimating(false, fps: 0)
    }

    func bringToFront() {
        panel.orderFrontRegardless()
    }

    func placeOnDesktop(occupied: [UnitRect]) {
        let screens = ScreenBridge.snapshots()
        guard let screen = screens.first(where: \.isPrimary) ?? screens.first else { return }
        let side = DesktopGrid.resolvedSide(record.side)
        record.side = side
        let frame = DesktopGrid.frame(side: side, screen: screen.visibleFrame, occupied: occupied)
        record.placement = LayoutMath.capture(frame: frame, screens: screens)
        applyFrame(frame.nsRect)
        NSLog("Stikki: «%@» %.0f×%.0f at %.0f,%.0f", record.displayName, frame.width, frame.height, frame.x, frame.y)
        persist()
    }

    func restorePlacement() {
        let screens = ScreenBridge.snapshots()
        guard let saved = record.placement else {
            placeOnDesktop(occupied: [])
            return
        }
        let frame = LayoutMath.restore(saved, screens: screens)
        if frame.width < 48 || frame.height < 48 || !frame.x.isFinite || !frame.y.isFinite {
            placeOnDesktop(occupied: [])
            return
        }
        applyFrame(frame.nsRect)
        let fitted = LayoutMath.capture(frame: frame, screens: screens)
        if fitted.width != saved.width || fitted.height != saved.height || record.side != frame.width {
            record.side = frame.width
            record.placement = fitted
            persist()
        }
    }

    func savePlacement() {
        let screens = ScreenBridge.snapshots()
        record.placement = LayoutMath.capture(frame: panel.frame.unitRect, screens: screens)
        record.side = panel.frame.width
        persist()
    }

    func move(dx: Double, dy: Double) {
        var frame = panel.frame
        frame.origin.x += dx
        frame.origin.y += dy
        panel.setFrame(frame, display: true)
    }

    func advance(cursor: NSPoint, idle: Double, config: StikkiConfig, dt: Double, hovered: Bool) {
        let center = LookPoint(x: panel.frame.midX, y: panel.frame.midY)
        let now = CACurrentMediaTime()
        let look: LookVector
        if let partnerLook, now < partnerUntil {
            look = partnerLook
        } else {
            look = LookMath.vector(from: center, to: LookPoint(x: cursor.x, y: cursor.y), radius: 360)
        }
        let sinceOpen = record.lastOpenedAt.map { Date().timeIntervalSince($0) }
        let mood = MoodMachine.mood(for: MoodSample(
            hovering: hovered,
            secondsSinceLastInput: idle,
            secondsSinceOwnAppOpened: sinceOpen,
            boredAfter: config.boredAfterSeconds,
            sleepyAfter: config.sleepyAfterSeconds,
            neglectedAfter: config.neglectedAfterSeconds,
            happyAfterLaunch: config.happyAfterLaunchSeconds,
            badgeActive: badgeActive,
            launchFailed: now < launchFailedUntil
        ))
        canvas.apply(look: look, hovering: hovered, mood: mood, click: false)
        canvas.advance(dt: dt)
    }

    func playAlert() {
        launchFailedUntil = CACurrentMediaTime() + 2.5
        canvas.apply(
            look: LookVector(x: 0, y: 0),
            hovering: false,
            mood: .alert,
            click: false
        )
    }

    func activateApp() {
        canvas.apply(
            look: LookMath.vector(
                from: LookPoint(x: panel.frame.midX, y: panel.frame.midY),
                to: LookPoint(x: NSEvent.mouseLocation.x, y: NSEvent.mouseLocation.y),
                radius: 360
            ),
            hovering: true,
            mood: .happy,
            click: true
        )
        record.lastOpenedAt = Date()
        persist()
        owner?.openTarget(self)
    }

    func setAnimating(_ animating: Bool, fps: Double) {
        canvas.setAnimating(animating && isOnScreen, fps: fps)
    }

    func setSide(_ side: Double) {
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        let frame = NSRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
        record.side = side
        panel.setFrame(frame, display: true)
        layoutCaption()
        savePlacement()
    }

    func setStayOnTop(_ on: Bool) {
        record.stayOnTop = on
        applyLevel()
        persist()
    }

    func hideForHour() {
        record.hiddenUntil = Date().addingTimeInterval(3_600)
        persist()
        hide()
        owner?.refreshPolicy()
    }

    func removeItself() {
        owner?.remove(self)
    }

    func showMenu() {
        let menu = NSMenu()
        menu.addItem(item("Скрыть на час", #selector(hideForHourAction)))
        menu.addItem(item("Убрать стикер", #selector(removeAction)))
        menu.addItem(.separator())
        menu.addItem(item("Привязать приложение…", #selector(rebindAction)))
        menu.addItem(item("Привязать папку…", #selector(bindFolderAction)))
        menu.addItem(item("Привязать файл…", #selector(bindFileAction)))
        menu.addItem(item("Привязать ссылку…", #selector(bindLinkAction)))
        menu.addItem(.separator())
        let character = NSMenuItem(title: "Персонаж", action: nil, keyEquivalent: "")
        let characterMenu = NSMenu()
        let dot = item("Dot", #selector(useBuiltin))
        dot.state = record.character.kind == .builtinRive ? .on : .off
        characterMenu.addItem(dot)
        for name in owner?.dollNames() ?? [] {
            let entry = NSMenuItem(title: name, action: #selector(useDoll(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = name
            entry.state = record.character.kind == .vectorDoll && record.character.path == name ? .on : .off
            characterMenu.addItem(entry)
        }
        characterMenu.addItem(.separator())
        characterMenu.addItem(item("Импорт .riv…", #selector(importRivAction)))
        characterMenu.addItem(item("Импорт GIF…", #selector(importGifAction)))
        characterMenu.addItem(item("GIF наведения…", #selector(importHoverAction)))
        characterMenu.addItem(item("GIF клика…", #selector(importClickAction)))
        character.submenu = characterMenu
        menu.addItem(character)
        let size = NSMenuItem(title: "Размер", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        for choice in StickerSize.allCases {
            let entry = NSMenuItem(title: choice.rawValue.uppercased(), action: #selector(sizeAction(_:)), keyEquivalent: "")
            entry.target = self
            entry.tag = Int(choice.side)
            entry.state = abs(record.side - choice.side) < 1 ? .on : .off
            sizeMenu.addItem(entry)
        }
        size.submenu = sizeMenu
        menu.addItem(size)
        let flight = NSMenuItem(title: "Анимация открытия", action: nil, keyEquivalent: "")
        let flightMenu = NSMenu()
        let auto = item("Как у программы", #selector(openingAction(_:)))
        auto.representedObject = ""
        auto.state = record.openingAnimation == nil ? .on : .off
        flightMenu.addItem(auto)
        for kind in OpeningAnimation.allCases {
            let entry = item(kind.titleRU, #selector(openingAction(_:)))
            entry.representedObject = kind.rawValue
            entry.state = record.openingAnimation == kind.rawValue ? .on : .off
            flightMenu.addItem(entry)
        }
        flight.submenu = flightMenu
        menu.addItem(flight)
        let locked = item(record.pinned ? "Открепить" : "Закрепить", #selector(toggleLocked))
        menu.addItem(locked)
        let pin = item("Поверх всех окон", #selector(togglePin))
        pin.state = record.stayOnTop ? .on : .off
        menu.addItem(pin)
        menu.addItem(.separator())
        menu.addItem(item("Выйти из Stikki", #selector(quitAction)))
        _ = menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    func layoutCaption() {
        caption.stringValue = record.displayName
        let textWidth = (caption.stringValue as NSString).size(withAttributes: [.font: caption.font as Any]).width
        let width = min(panel.frame.width - 12, max(44, textWidth + 16))
        caption.frame = NSRect(x: (panel.frame.width - width) / 2, y: 4, width: width, height: 18)
    }

    func reloadCharacter() {
        canvas.load(record.character, dollDirectory: owner?.dollDirectory(for: record.character))
    }

    private func applyFrame(_ rect: NSRect) {
        panel.setFrame(rect, display: true)
        canvas.frame = panel.contentView?.bounds ?? NSRect(origin: .zero, size: rect.size)
        layoutCaption()
    }

    func applyLevel() {
        let layer = StickerLayer.resolve(
            stickersAboveWindows: owner?.store.config.stickersAboveWindows ?? false,
            stayOnTop: record.stayOnTop,
            peekActive: owner?.isPeeking ?? false
        )
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        // `isFloatingPanel` overwrites `level` (true → 3, false → 0). Set it first, then the real level.
        switch layer {
        case .aboveWindows:
            panel.isFloatingPanel = true
            panel.level = .statusBar
        case .behindWindows:
            panel.isFloatingPanel = false
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)))
        }
    }

    private func persist() {
        try? owner?.store.update(record)
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        return entry
    }

    @objc private func hideForHourAction() { hideForHour() }
    @objc private func removeAction() { removeItself() }
    @objc private func rebindAction() { owner?.beginRebind(self) }
    @objc private func useBuiltin() {
        record.character = .builtin
        reloadCharacter()
        persist()
    }
    @objc private func useDoll(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        record.character = .vectorDoll(named: name, pack: "starter")
        reloadCharacter()
        persist()
    }
    @objc private func importRivAction() { owner?.importCharacter(into: self, kind: .riv) }
    @objc private func importGifAction() { owner?.importCharacter(into: self, kind: .gif) }
    @objc private func importHoverAction() { owner?.importCharacter(into: self, kind: .hover) }
    @objc private func importClickAction() { owner?.importCharacter(into: self, kind: .click) }
    @objc private func sizeAction(_ sender: NSMenuItem) { setSide(Double(sender.tag)) }
    @objc private func togglePin() { setStayOnTop(!record.stayOnTop) }
    @objc private func toggleLocked() {
        record.pinned.toggle()
        persist()
    }
    @objc private func openingAction(_ sender: NSMenuItem) {
        let raw = sender.representedObject as? String ?? ""
        record.openingAnimation = raw.isEmpty ? nil : raw
        persist()
    }
    @objc private func bindFolderAction() { owner?.pickTarget(for: self, kind: .folder) }
    @objc private func bindFileAction() { owner?.pickTarget(for: self, kind: .file) }
    @objc private func bindLinkAction() { owner?.pickLink(for: self) }
    @objc private func quitAction() { NSApp.terminate(nil) }
}

/// The caption sits on the sticker but must not become the hit target. The figure mask decides that.
final class PassThroughLabel: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
