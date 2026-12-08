import AppKit
import StikkiCore

final class ProWindowController: NSObject {
    var onActivate: ((String) -> LicenseWrite)?
    private let window: NSWindow
    private let keyField = NSTextField()
    private let status = NSTextField(labelWithString: "")
    private var plan = "pro"

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Stikki Pro"
        window.isReleasedWhenClosed = false
        let content = FlippedBox(frame: window.contentView?.bounds ?? .zero)
        window.contentView = content
        let title = NSTextField(wrappingLabelWithString: L10n.text("pro.title", "Stikki Pro — без лимита стикеров и со всеми паками"))
        title.font = .systemFont(ofSize: 18, weight: .semibold)
        title.frame = NSRect(x: 24, y: 24, width: 412, height: 48)
        content.addSubview(title)
        let basic = NSButton(title: L10n.text("pro.basic", "Основная — 990 ₽ разово"), target: self, action: #selector(selectBasic))
        basic.frame = NSRect(x: 24, y: 88, width: 412, height: 36)
        basic.tag = 1
        content.addSubview(basic)
        let extended = NSButton(title: L10n.text("pro.extended", "Расширенная — 1 490 ₽"), target: self, action: #selector(selectExtended))
        extended.frame = NSRect(x: 24, y: 132, width: 412, height: 36)
        content.addSubview(extended)
        let buy = NSButton(title: L10n.text("pro.buy", "Купить"), target: self, action: #selector(buy))
        buy.frame = NSRect(x: 24, y: 184, width: 160, height: 34)
        buy.keyEquivalent = "\r"
        content.addSubview(buy)
        let note = NSTextField(wrappingLabelWithString: L10n.text("pro.note", "Оплата на сайте. Ключ придёт на почту, аккаунт в приложении не нужен."))
        note.textColor = .secondaryLabelColor
        note.frame = NSRect(x: 196, y: 180, width: 240, height: 48)
        content.addSubview(note)
        let keyLabel = NSTextField(labelWithString: L10n.text("pro.key", "Ввести ключ"))
        keyLabel.frame = NSRect(x: 24, y: 250, width: 200, height: 20)
        content.addSubview(keyLabel)
        keyField.placeholderString = "STIKKI1…"
        keyField.frame = NSRect(x: 24, y: 276, width: 412, height: 28)
        content.addSubview(keyField)
        let activate = NSButton(title: L10n.text("pro.activate", "Активировать"), target: self, action: #selector(activate))
        activate.frame = NSRect(x: 24, y: 316, width: 160, height: 32)
        content.addSubview(activate)
        status.frame = NSRect(x: 196, y: 320, width: 240, height: 24)
        content.addSubview(status)
    }

    func show(unlocked: Bool) {
        status.stringValue = unlocked ? L10n.text("pro.unlocked", "Pro уже включён") : ""
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func selectBasic() { plan = "pro" }
    @objc private func selectExtended() { plan = "extended" }

    @objc private func buy() {
        var components = URLComponents(string: Product.buyURL)
        components?.queryItems = [URLQueryItem(name: "plan", value: plan)]
        if let url = components?.url { NSWorkspace.shared.open(url) }
    }

    @objc private func activate() {
        switch onActivate?(keyField.stringValue) ?? .rejected {
        case .accepted:
            status.stringValue = L10n.text("pro.ok", "Ключ принят")
        case .rejected:
            status.stringValue = L10n.text("pro.bad", "Ключ не подошёл")
        case .notWritten:
            status.stringValue = L10n.text("pro.write", "Не удалось записать ключ")
        }
    }
}
