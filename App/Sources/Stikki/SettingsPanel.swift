import AppKit
import StikkiCore

final class SettingsPanel: NSObject {
    var onLogin: ((Bool) -> String?)?
    var onFlag: ((WritableKeyPath<StikkiConfig, Bool>, Bool) -> Void)?
    var onSide: ((Double) -> Void)?
    var onHotkey: ((Int, Int) -> Void)?
    var onExport: (() -> Void)?
    var onImport: (() -> Void)?
    var onReset: (() -> Void)?
    var onBadges: ((Bool) -> Void)?

    private let window: NSWindow
    private let login = NSButton(checkboxWithTitle: L10n.text("settings.login", "Запускать при входе"), target: nil, action: nil)
    private let fullscreen = NSButton(checkboxWithTitle: L10n.text("settings.fullscreen", "Пауза в полноэкранном режиме"), target: nil, action: nil)
    private let lowPower = NSButton(checkboxWithTitle: L10n.text("settings.lowpower", "Пауза при экономии энергии на батарее"), target: nil, action: nil)
    private let calls = NSButton(checkboxWithTitle: L10n.text("settings.calls", "Пауза, когда занят микрофон"), target: nil, action: nil)
    private let battery = NSButton(checkboxWithTitle: L10n.text("settings.battery", "Пауза на любой батарее"), target: nil, action: nil)
    private let openings = NSButton(checkboxWithTitle: L10n.text("settings.openings", "Анимации открытия"), target: nil, action: nil)
    private let chat = NSButton(checkboxWithTitle: L10n.text("settings.chat", "Персонажи разговаривают"), target: nil, action: nil)
    private let badges = NSButton(checkboxWithTitle: L10n.text("settings.badges", "Реагировать на бейджи Дока"), target: nil, action: nil)
    private let above = NSButton(checkboxWithTitle: L10n.text("settings.above", "Поверх окон"), target: nil, action: nil)
    private let hotkeyLabel = NSTextField(labelWithString: "⌥⌘S")
    private let letterField = NSTextField()
    private let commandBox = NSButton(checkboxWithTitle: "⌘", target: nil, action: nil)
    private let optionBox = NSButton(checkboxWithTitle: "⌥", target: nil, action: nil)
    private let shiftBox = NSButton(checkboxWithTitle: "⇧", target: nil, action: nil)
    private let controlBox = NSButton(checkboxWithTitle: "⌃", target: nil, action: nil)

    override init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 560), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.title = L10n.text("settings.title", "Настройки")
        window.isReleasedWhenClosed = false
        let content = FlippedBox(frame: window.contentView?.bounds ?? .zero)
        window.contentView = content
        let boxes: [(NSButton, Int)] = [
            (login, 16), (fullscreen, 46), (lowPower, 76), (calls, 106), (battery, 136),
            (openings, 176), (chat, 206), (badges, 236), (above, 276),
        ]
        for (box, y) in boxes {
            box.frame = NSRect(x: 24, y: CGFloat(y), width: 470, height: 24)
            box.target = self
            content.addSubview(box)
        }
        login.action = #selector(toggleLogin)
        fullscreen.action = #selector(toggleFullscreen)
        lowPower.action = #selector(toggleLowPower)
        calls.action = #selector(toggleCalls)
        battery.action = #selector(toggleBattery)
        openings.action = #selector(toggleOpenings)
        chat.action = #selector(toggleChat)
        badges.action = #selector(toggleBadges)
        above.action = #selector(toggleAbove)
        let sizes = NSSegmentedControl(labels: ["Как на рабочем столе", "S 120", "M 180", "L 240"], trackingMode: .selectOne, target: self, action: #selector(sizeChanged))
        sizes.frame = NSRect(x: 24, y: 316, width: 470, height: 28)
        sizes.selectedSegment = 1
        sizes.tag = 7
        content.addSubview(sizes)
        hotkeyLabel.frame = NSRect(x: 24, y: 360, width: 120, height: 24)
        content.addSubview(hotkeyLabel)
        letterField.frame = NSRect(x: 150, y: 356, width: 48, height: 24)
        letterField.stringValue = "S"
        content.addSubview(letterField)
        commandBox.frame = NSRect(x: 206, y: 356, width: 44, height: 24)
        optionBox.frame = NSRect(x: 250, y: 356, width: 44, height: 24)
        shiftBox.frame = NSRect(x: 294, y: 356, width: 44, height: 24)
        controlBox.frame = NSRect(x: 338, y: 356, width: 44, height: 24)
        commandBox.state = .on
        optionBox.state = .on
        for box in [commandBox, optionBox, shiftBox, controlBox] {
            content.addSubview(box)
        }
        let change = NSButton(title: L10n.text("settings.hotkey", "Записать клавишу"), target: self, action: #selector(applyHotkeyFields))
        change.frame = NSRect(x: 390, y: 354, width: 110, height: 28)
        content.addSubview(change)
        let export = NSButton(title: L10n.text("settings.export", "Экспорт раскладки"), target: self, action: #selector(export))
        export.frame = NSRect(x: 24, y: 410, width: 180, height: 28)
        content.addSubview(export)
        let importButton = NSButton(title: L10n.text("settings.import", "Импорт раскладки"), target: self, action: #selector(importLayout))
        importButton.frame = NSRect(x: 214, y: 410, width: 180, height: 28)
        content.addSubview(importButton)
        let reset = NSButton(title: L10n.text("settings.reset", "Сбросить"), target: self, action: #selector(reset))
        reset.frame = NSRect(x: 24, y: 450, width: 140, height: 28)
        content.addSubview(reset)
        let hint = NSTextField(wrappingLabelWithString: L10n.text("settings.hint", "Конфиг: ~/Library/Application Support/Stikki/config.json. Сеть используется только для проверки обновлений."))
        hint.textColor = .secondaryLabelColor
        hint.frame = NSRect(x: 24, y: 490, width: 470, height: 48)
        content.addSubview(hint)
    }

    func show(_ config: StikkiConfig, loginOn: Bool) {
        login.state = loginOn ? .on : .off
        fullscreen.state = config.pauseInFullScreen ? .on : .off
        lowPower.state = config.pauseOnLowPower ? .on : .off
        calls.state = config.pauseOnCall ? .on : .off
        battery.state = config.pauseOnBattery ? .on : .off
        openings.state = config.openingAnimationsEnabled ? .on : .off
        chat.state = config.characterChatEnabled ? .on : .off
        badges.state = config.badgesEnabled ? .on : .off
        above.state = config.stickersAboveWindows ? .on : .off
        hotkeyLabel.stringValue = HotkeyFormat.label(keyCode: config.hotkeyKeyCode, modifiers: config.hotkeyModifiers)
        letterField.stringValue = HotkeyFormat.letter(keyCode: config.hotkeyKeyCode)
        commandBox.state = config.hotkeyModifiers & 256 != 0 ? .on : .off
        optionBox.state = config.hotkeyModifiers & 2048 != 0 ? .on : .off
        shiftBox.state = config.hotkeyModifiers & 512 != 0 ? .on : .off
        controlBox.state = config.hotkeyModifiers & 4096 != 0 ? .on : .off
        if let sizes = window.contentView?.viewWithTag(7) as? NSSegmentedControl {
            if config.defaultMatchDesktop { sizes.selectedSegment = 0 }
            else if config.defaultSide <= 140 { sizes.selectedSegment = 1 }
            else if config.defaultSide >= 220 { sizes.selectedSegment = 3 }
            else { sizes.selectedSegment = 2 }
        }
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func toggleLogin() {
        let enabled = login.state == .on
        if let message = onLogin?(enabled) {
            login.state = enabled ? .off : .on
            Alerts.show(text: message)
        }
    }

    @objc private func toggleFullscreen() { onFlag?(\.pauseInFullScreen, fullscreen.state == .on) }
    @objc private func toggleLowPower() { onFlag?(\.pauseOnLowPower, lowPower.state == .on) }
    @objc private func toggleCalls() { onFlag?(\.pauseOnCall, calls.state == .on) }
    @objc private func toggleBattery() { onFlag?(\.pauseOnBattery, battery.state == .on) }
    @objc private func toggleOpenings() { onFlag?(\.openingAnimationsEnabled, openings.state == .on) }
    @objc private func toggleChat() { onFlag?(\.characterChatEnabled, chat.state == .on) }
    @objc private func toggleAbove() { onFlag?(\.stickersAboveWindows, above.state == .on) }
    @objc private func toggleBadges() { onBadges?(badges.state == .on) }
    @objc private func sizeChanged(_ sender: NSSegmentedControl) {
        let sides = [0.0, 120.0, 180.0, 240.0]
        let index = min(max(0, sender.selectedSegment), sides.count - 1)
        onSide?(sides[index])
    }
    @objc private func export() { onExport?() }
    @objc private func importLayout() { onImport?() }
    @objc private func reset() { onReset?() }

    @objc private func applyHotkeyFields() {
        let code = HotkeyFormat.keyCode(letter: letterField.stringValue)
        var modifiers = 0
        if commandBox.state == .on { modifiers |= 256 }
        if optionBox.state == .on { modifiers |= 2048 }
        if shiftBox.state == .on { modifiers |= 512 }
        if controlBox.state == .on { modifiers |= 4096 }
        guard modifiers != 0 else { return }
        hotkeyLabel.stringValue = HotkeyFormat.label(keyCode: code, modifiers: modifiers)
        onHotkey?(code, modifiers)
    }
}
