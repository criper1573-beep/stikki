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
    private var captionTextSize: CGFloat = 12

    init(record: StickerRecord, owner: AppDelegate) {
        var record = record
        if record.matchDesktop {
            let fitted = DesktopFit.viewportSide(iconSize: owner.desktopIconSize)
            record.side = min(800, max(48, fitted.isFinite ? fitted : FinderDesktop.fallbackIconSize))
        } else {
            record.side = DesktopGrid.resolvedSide(record.side)
        }
        let textSize = owner.desktopTextSize
        let chrome = StickerChrome.layout(characterSide: record.side, textSize: textSize)
        self.record = record
        self.owner = owner
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: CGFloat(chrome.windowWidth), height: CGFloat(chrome.windowHeight)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        canvas = StickerCanvas(frame: NSRect(x: 0, y: 0, width: CGFloat(chrome.windowWidth), height: CGFloat(chrome.windowHeight)))
        super.init()
        captionTextSize = CGFloat(textSize)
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
        caption.textColor = .white
        caption.backgroundColor = .clear
        caption.drawsBackground = false
        caption.isBezeled = false
        caption.isEditable = false
        applyCaptionStyle()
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
        let square = DesktopGrid.frame(side: side, screen: screen.visibleFrame, occupied: occupied)
        let chrome = StickerChrome.layout(characterSide: side, textSize: Double(captionTextSize))
        let extra = chrome.windowHeight - side
        let frame = UnitRect(x: square.x, y: square.y - extra, width: chrome.windowWidth, height: chrome.windowHeight)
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
            click: false
        )
        record.lastOpenedAt = Date()
        persist()
        owner?.openTarget(self)
    }

    func setAnimating(_ animating: Bool, fps: Double) {
        canvas.setAnimating(animating && isOnScreen, fps: fps)
    }

    func setSide(_ side: Double) {
        let chrome = StickerChrome.layout(characterSide: side, textSize: Double(captionTextSize))
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        let frame = NSRect(
            x: center.x - CGFloat(chrome.windowWidth) / 2,
            y: center.y - CGFloat(chrome.windowHeight) / 2,
            width: CGFloat(chrome.windowWidth),
            height: CGFloat(chrome.windowHeight)
        )
        record.side = side
        panel.setFrame(frame, display: true)
        layoutCaption()
        savePlacement()
    }

    func applyMatchDesktop(iconSize: Double, textSize: Double) {
        captionTextSize = CGFloat(textSize)
        let fitted = DesktopFit.viewportSide(iconSize: iconSize)
        let side = min(800, max(48, fitted.isFinite ? fitted : FinderDesktop.fallbackIconSize))
        let chrome = StickerChrome.layout(characterSide: side, textSize: textSize)
        let current = panel.frame
        let next = NSRect(
            x: current.midX - CGFloat(chrome.windowWidth) / 2,
            y: current.midY - CGFloat(chrome.windowHeight) / 2,
            width: CGFloat(chrome.windowWidth),
            height: CGFloat(chrome.windowHeight)
        )
        let changed = !record.matchDesktop
            || abs(current.width - next.width) > 0.5
            || abs(current.height - next.height) > 0.5
        record.matchDesktop = true
        record.side = side
        if changed {
            panel.setFrame(next, display: true)
            layoutCaption()
            savePlacement()
        } else {
            layoutCaption()
        }
    }

    func ensureLabelBelow() {
        let chrome = StickerChrome.layout(characterSide: record.side, textSize: Double(captionTextSize))
        let frame = panel.frame
        if abs(frame.width - CGFloat(chrome.windowWidth)) < 1, frame.height + 0.5 >= CGFloat(chrome.windowHeight) {
            layoutCaption()
            return
        }
        let next = NSRect(
            x: frame.minX,
            y: frame.minY - (CGFloat(chrome.windowHeight) - frame.height),
            width: CGFloat(chrome.windowWidth),
            height: CGFloat(chrome.windowHeight)
        )
        panel.setFrame(next, display: true)
        layoutCaption()
        savePlacement()
    }

    func playOpenBounce() {
        canvas.playOpenBounce()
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
            let entry = NSMenuItem(title: choice.titleRU, action: #selector(sizeAction(_:)), keyEquivalent: "")
            entry.target = self
            entry.tag = Int(choice.side)
            if choice == .desktop {
                entry.state = record.matchDesktop ? .on : .off
            } else {
                entry.state = !record.matchDesktop && abs(record.side - choice.side) < 1 ? .on : .off
            }
            sizeMenu.addItem(entry)
        }
        size.submenu = sizeMenu
        menu.addItem(size)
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
        applyCaptionStyle()
        let chrome = StickerChrome.layout(characterSide: max(record.side, 1), textSize: Double(captionTextSize))
        let labelHeight = CGFloat(chrome.labelHeight)
        canvas.labelStrip = labelHeight + CGFloat(chrome.gap)
        caption.frame = NSRect(x: 2, y: 0, width: max(CGFloat(1), panel.frame.width - CGFloat(4)), height: labelHeight)
        canvas.needsLayout = true
        canvas.layoutSubtreeIfNeeded()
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

    private func applyCaptionStyle() {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.72)
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.shadowBlurRadius = 1.5
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        caption.attributedStringValue = NSAttributedString(string: record.displayName, attributes: [
            .font: NSFont.systemFont(ofSize: captionTextSize, weight: .regular),
            .foregroundColor: NSColor.white,
            .shadow: shadow,
            .paragraphStyle: paragraph,
        ])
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
    @objc private func sizeAction(_ sender: NSMenuItem) {
        if sender.tag == 0 {
            record.matchDesktop = true
            let icon = owner?.desktopIconSize ?? FinderDesktop.fallbackIconSize
            let text = owner?.desktopTextSize ?? FinderDesktop.fallbackTextSize
            applyMatchDesktop(iconSize: icon, textSize: text)
        } else {
            record.matchDesktop = false
            captionTextSize = 12
            setSide(Double(sender.tag))
        }
    }
    @objc private func togglePin() { setStayOnTop(!record.stayOnTop) }
    @objc private func toggleLocked() {
        record.pinned.toggle()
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
