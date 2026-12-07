import AppKit
import StikkiCore

final class StickerController: NSObject {
    var record: StickerRecord
    weak var owner: AppDelegate?
    let panel: NSPanel
    let canvas: StickerCanvas
    /// Menu-bar “hide all”. Not written to disk. The one-hour hide is `record.hiddenUntil`.
    var concealed = false

    init(record: StickerRecord, owner: AppDelegate) {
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
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isExcludedFromWindowsMenu = true
        panel.acceptsMouseMovedEvents = true
        panel.isMovable = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.contentView = canvas
        applyLevel()
        canvas.load(record.character)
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
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
        canvas.setAnimating(false, fps: 0)
    }

    func bringToFront() {
        panel.orderFrontRegardless()
    }

    func placeInitially(index: Int) {
        let screens = ScreenBridge.snapshots()
        guard let screen = screens.first(where: \.isPrimary) ?? screens.first else { return }
        let side = record.side
        let frame = UnitRect(
            x: screen.visibleFrame.midX - side / 2 + Double(index) * 28,
            y: screen.visibleFrame.midY - side / 2 + Double(index) * 28,
            width: side,
            height: side
        )
        record.placement = LayoutMath.capture(frame: frame, screens: screens)
        panel.setFrame(frame.nsRect, display: false)
        persist()
    }

    func restorePlacement() {
        let screens = ScreenBridge.snapshots()
        guard let saved = record.placement else {
            placeInitially(index: 0)
            return
        }
        let frame = LayoutMath.restore(saved, screens: screens)
        panel.setFrame(frame.nsRect, display: true)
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
        let look = LookMath.vector(from: center, to: LookPoint(x: cursor.x, y: cursor.y), radius: 360)
        let sinceOpen = record.lastOpenedAt.map { Date().timeIntervalSince($0) }
        let mood = MoodMachine.mood(for: MoodSample(
            hovering: hovered,
            secondsSinceLastInput: idle,
            secondsSinceOwnAppOpened: sinceOpen,
            boredAfter: config.boredAfterSeconds,
            sleepyAfter: config.sleepyAfterSeconds,
            neglectedAfter: config.neglectedAfterSeconds,
            happyAfterLaunch: config.happyAfterLaunchSeconds
        ))
        canvas.apply(look: look, hovering: hovered, mood: mood, click: false)
        canvas.advance(dt: dt)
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
        AppLaunch.open(record)
    }

    func setAnimating(_ animating: Bool, fps: Double) {
        canvas.setAnimating(animating && isOnScreen, fps: fps)
    }

    func setSide(_ side: Double) {
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        let frame = NSRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
        record.side = side
        panel.setFrame(frame, display: true)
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
        for side in [120.0, 180.0, 240.0] {
            let entry = NSMenuItem(title: "\(Int(side))", action: #selector(sizeAction(_:)), keyEquivalent: "")
            entry.target = self
            entry.tag = Int(side)
            entry.state = abs(record.side - side) < 1 ? .on : .off
            sizeMenu.addItem(entry)
        }
        size.submenu = sizeMenu
        menu.addItem(size)
        let pin = item("Поверх всех окон", #selector(togglePin))
        pin.state = record.stayOnTop ? .on : .off
        menu.addItem(pin)
        menu.addItem(.separator())
        menu.addItem(item("Выйти из Stikki", #selector(quitAction)))
        _ = menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private func applyLevel() {
        if record.stayOnTop {
            panel.level = .statusBar
            panel.isFloatingPanel = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        } else {
            panel.level = .normal
            panel.isFloatingPanel = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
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
        canvas.load(record.character)
        persist()
    }
    @objc private func useDoll(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        record.character = .vectorDoll(named: name)
        canvas.load(record.character)
        persist()
    }
    @objc private func importRivAction() { owner?.importCharacter(into: self, kind: .riv) }
    @objc private func importGifAction() { owner?.importCharacter(into: self, kind: .gif) }
    @objc private func importHoverAction() { owner?.importCharacter(into: self, kind: .hover) }
    @objc private func importClickAction() { owner?.importCharacter(into: self, kind: .click) }
    @objc private func sizeAction(_ sender: NSMenuItem) { setSide(Double(sender.tag)) }
    @objc private func togglePin() { setStayOnTop(!record.stayOnTop) }
    @objc private func quitAction() { NSApp.terminate(nil) }
}
