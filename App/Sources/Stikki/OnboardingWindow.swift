import AppKit
import StikkiCore
import StikkiDoll

final class OnboardingController: NSObject {
    var onFinish: ((String?) -> Void)?
    private let window: NSWindow
    private var content: FlippedBox!
    private let titleLabel = NSTextField(labelWithString: "")
    private let body = NSTextField(wrappingLabelWithString: "")
    private var doll: VectorDollView?
    private var dollTimer: Timer?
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
        content = FlippedBox(frame: window.contentView?.bounds ?? .zero)
        window.contentView = content
        titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        titleLabel.frame = NSRect(x: 24, y: 28, width: 372, height: 52)
        content.addSubview(titleLabel)
        body.frame = NSRect(x: 24, y: 88, width: 190, height: 200)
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

    func show(character: String, directory: URL?) {
        step = 0
        installDoll(character: character, directory: directory)
        render()
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func closeWithoutFinishing() {
        dollTimer?.invalidate()
        dollTimer = nil
        onFinish = nil
        window.orderOut(nil)
    }

    private func installDoll(character: String, directory: URL?) {
        doll?.removeFromSuperview()
        doll = nil
        dollTimer?.invalidate()
        guard let directory else {
            NSLog("Stikki: в окне приветствия нет папки %@", character)
            return
        }
        let view = VectorDollView(
            frame: NSRect(x: 220, y: 96, width: 170, height: 170),
            character: character,
            directory: directory
        )
        content.addSubview(view)
        doll = view
        dollTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak view] _ in
            view?.advance(dt: 1.0 / 30.0)
        }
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
        dollTimer?.invalidate()
        dollTimer = nil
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
