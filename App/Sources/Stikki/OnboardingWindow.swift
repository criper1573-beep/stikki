import AppKit

final class OnboardingController: NSObject {
    var onFinish: ((String?) -> Void)?
    private let window: NSWindow
    private let titleLabel = NSTextField(labelWithString: "")
    private let body = NSTextField(wrappingLabelWithString: "")
    private var step = 0
    private let apps = ["Telegram", "Почта", "Музыка", "Заметки", "Finder"]
    private var picked: String?

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 360),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Stikki"
        window.isReleasedWhenClosed = false
        let content = FlippedBox(frame: window.contentView?.bounds ?? .zero)
        window.contentView = content
        titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        titleLabel.frame = NSRect(x: 24, y: 28, width: 372, height: 52)
        content.addSubview(titleLabel)
        body.frame = NSRect(x: 24, y: 88, width: 372, height: 160)
        content.addSubview(body)
        let skip = NSButton(title: L10n.text("onboard.skip", "Пропустить"), target: self, action: #selector(skip))
        skip.bezelStyle = .inline
        skip.frame = NSRect(x: 20, y: 310, width: 110, height: 28)
        content.addSubview(skip)
        let next = NSButton(title: L10n.text("onboard.next", "Дальше"), target: self, action: #selector(next))
        next.frame = NSRect(x: 280, y: 308, width: 116, height: 32)
        next.keyEquivalent = "\r"
        content.addSubview(next)
        render()
    }

    func show() {
        step = 0
        render()
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func skip() { finish() }
    @objc private func next() {
        if step >= 3 { finish(); return }
        step += 1
        render()
    }

    @objc private func pickApp(_ sender: NSButton) {
        picked = apps[sender.tag]
        render()
    }

    private func finish() {
        window.orderOut(nil)
        onFinish?(picked)
    }

    private func render() {
        body.subviews.forEach { $0.removeFromSuperview() }
        switch step {
        case 0:
            titleLabel.stringValue = L10n.text("onboard.1.title", "На столе уже кто-то живёт")
            body.stringValue = L10n.text("onboard.1.body", "Это Mochi. Он смотрит на курсор, моргает и дышит. Клик по нему открывает то, к чему он привязан.")
        case 1:
            titleLabel.stringValue = L10n.text("onboard.2.title", "Ярлык, а не питомец")
            body.stringValue = L10n.text("onboard.2.body", "Персонаж открывает программу, папку, файл или ссылку. Бесплатно три стикера. Спрятать всех: ⌥⌘S.")
        case 2:
            titleLabel.stringValue = L10n.text("onboard.3.title", "Первый ярлык")
            body.stringValue = L10n.text("onboard.3.body", "Можно оставить Finder или выбрать программу. Позже цель меняется правым кликом.")
            for (index, name) in apps.enumerated() {
                let button = NSButton(title: name, target: self, action: #selector(pickApp(_:)))
                button.tag = index
                button.frame = NSRect(x: 0, y: 70 + CGFloat(index) * 28, width: 180, height: 26)
                button.state = picked == name ? .on : .off
                body.addSubview(button)
            }
        default:
            titleLabel.stringValue = L10n.text("onboard.4.title", "Кликните по Mochi")
            body.stringValue = L10n.text("onboard.4.body", "Он подпрыгнет и откроет цель. Ещё два ярлыка бесплатно. Бейджи Дока включаются в настройках, разрешение спросим только тогда.")
        }
    }
}
