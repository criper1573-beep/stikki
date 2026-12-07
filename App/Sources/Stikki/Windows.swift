import AppKit
import StikkiCore
import UniformTypeIdentifiers

enum Alerts {
    static func show(text: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Stikki"
        alert.informativeText = text
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}

struct SettingsSnapshot {
    var launchAtLogin: Bool
    var pauseOnBattery: Bool
    var pauseInFullScreen: Bool
    var bored: Double
    var sleepy: Double
    var neglected: Double
    var happy: Double

    init(_ config: StikkiConfig, loginOn: Bool) {
        launchAtLogin = loginOn
        pauseOnBattery = config.pauseOnBattery
        pauseInFullScreen = config.pauseInFullScreen
        bored = config.boredAfterSeconds
        sleepy = config.sleepyAfterSeconds
        neglected = config.neglectedAfterSeconds
        happy = config.happyAfterLaunchSeconds
    }
}

final class SettingsController: NSObject, NSWindowDelegate {
    var onLogin: ((Bool) -> String?)?
    var onPauseOnBattery: ((Bool) -> Void)?
    var onPauseInFullScreen: ((Bool) -> Void)?
    var onThresholds: ((Double, Double, Double, Double) -> Void)?

    private let window: NSWindow
    private let login = NSButton(checkboxWithTitle: "Запускать при входе", target: nil, action: nil)
    private let battery = NSButton(checkboxWithTitle: "Ставить паузу на батарее", target: nil, action: nil)
    private let fullscreen = NSButton(checkboxWithTitle: "Ставить паузу, когда экран похож на полноэкранный", target: nil, action: nil)
    private let bored = NSTextField()
    private let sleepy = NSTextField()
    private let neglected = NSTextField()
    private let happy = NSTextField()

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Настройки Stikki"
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        let content = FlippedBox(frame: window.contentView?.bounds ?? .zero)
        content.autoresizingMask = [.width, .height]
        window.contentView = content
        login.target = self
        login.action = #selector(toggleLogin)
        battery.target = self
        battery.action = #selector(toggleBattery)
        fullscreen.target = self
        fullscreen.action = #selector(toggleFullScreen)
        place(login, y: 18, width: 420)
        place(battery, y: 48, width: 420)
        place(fullscreen, y: 78, width: 420)
        let hint = NSTextField(wrappingLabelWithString: "Полноэкранная пауза — эвристика: меню и Dock пропали, а переднее окно не наше. Скрытые вручную панели выглядят так же, поэтому галочка по умолчанию выключена. На батарее без этой паузы кадры просто реже: 20 вместо 60. Объект входа регистрируется только этой галочкой, при запуске — нет.")
        hint.frame = NSRect(x: 20, y: 112, width: 420, height: 72)
        content.addSubview(hint)
        addRow("Скука через, сек", bored, y: 196)
        addRow("Сон через, сек", sleepy, y: 228)
        addRow("Приложение забыто через, сек", neglected, y: 260)
        addRow("Радость после запуска, сек", happy, y: 292)
        let save = NSButton(title: "Сохранить пороги", target: self, action: #selector(saveThresholds))
        save.frame = NSRect(x: 20, y: 336, width: 180, height: 28)
        content.addSubview(save)
        let foot = NSTextField(wrappingLabelWithString: "Конфиг лежит в ~/Library/Application Support/Stikki/config.json. Значки Dock в прототипе не читаются.")
        foot.frame = NSRect(x: 20, y: 372, width: 420, height: 36)
        content.addSubview(foot)
    }

    func show(_ snapshot: SettingsSnapshot) {
        login.state = snapshot.launchAtLogin ? .on : .off
        battery.state = snapshot.pauseOnBattery ? .on : .off
        fullscreen.state = snapshot.pauseInFullScreen ? .on : .off
        bored.stringValue = integer(snapshot.bored)
        sleepy.stringValue = integer(snapshot.sleepy)
        neglected.stringValue = integer(snapshot.neglected)
        happy.stringValue = integer(snapshot.happy)
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { saveThresholds() }

    private func place(_ view: NSView, y: CGFloat, width: CGFloat) {
        view.frame = NSRect(x: 20, y: y, width: width, height: 24)
        window.contentView?.addSubview(view)
    }

    private func addRow(_ title: String, _ field: NSTextField, y: CGFloat) {
        let label = NSTextField(labelWithString: title)
        label.frame = NSRect(x: 20, y: y, width: 280, height: 22)
        field.frame = NSRect(x: 310, y: y - 2, width: 80, height: 24)
        window.contentView?.addSubview(label)
        window.contentView?.addSubview(field)
    }

    private func integer(_ value: Double) -> String {
        String(Int(value.rounded()))
    }

    private func seconds(_ field: NSTextField, fallback: Double) -> Double {
        let text = field.stringValue.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(text), value >= 0, value < 86_400 * 14 else {
            field.stringValue = integer(fallback)
            return fallback
        }
        return value
    }

    @objc private func toggleLogin() {
        let enabled = login.state == .on
        if let message = onLogin?(enabled) {
            login.state = enabled ? .off : .on
            Alerts.show(text: message)
        }
    }

    @objc private func toggleBattery() { onPauseOnBattery?(battery.state == .on) }
    @objc private func toggleFullScreen() { onPauseInFullScreen?(fullscreen.state == .on) }

    @objc private func saveThresholds() {
        onThresholds?(
            seconds(bored, fallback: 120),
            seconds(sleepy, fallback: 600),
            seconds(neglected, fallback: 7_200),
            seconds(happy, fallback: 8)
        )
    }
}

final class AppPickerController: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    var onPick: ((ApplicationCatalog.Row) -> Void)?
    private let window: NSWindow
    private let table = NSTableView()
    private let scope = NSSegmentedControl(labels: ["Установленные", "Запущенные"], trackingMode: .selectOne, target: nil, action: nil)
    private var rows: [ApplicationCatalog.Row] = []

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 520),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Новый стикер"
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        let content = DropContent(frame: NSRect(x: 0, y: 0, width: 460, height: 520))
        content.onDrop = { [weak self] urls in self?.dropped(urls) }
        window.contentView = content
        scope.frame = NSRect(x: 20, y: 16, width: 420, height: 28)
        scope.selectedSegment = 0
        scope.target = self
        scope.action = #selector(reload)
        content.addSubview(scope)
        let scroll = NSScrollView(frame: NSRect(x: 20, y: 56, width: 420, height: 360))
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("app"))
        column.width = 400
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 26
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(choose)
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        content.addSubview(scroll)
        let hint = NSTextField(labelWithString: "Или перетащите сюда .app")
        hint.frame = NSRect(x: 20, y: 428, width: 240, height: 22)
        content.addSubview(hint)
        let choose = NSButton(title: "Выбрать", target: self, action: #selector(self.choose))
        choose.frame = NSRect(x: 320, y: 464, width: 120, height: 32)
        content.addSubview(choose)
    }

    func show() {
        reload()
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("app-cell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTextField ?? NSTextField(labelWithString: "")
        cell.identifier = identifier
        cell.stringValue = rows[row].name
        return cell
    }

    @objc private func reload() {
        rows = scope.selectedSegment == 1 ? ApplicationCatalog.running() : ApplicationCatalog.installed()
        table.reloadData()
    }

    @objc private func choose() {
        let row = table.selectedRow
        guard row >= 0, row < rows.count else {
            Alerts.show(text: "Выберите приложение в списке или перетащите .app.")
            return
        }
        finish(rows[row])
    }

    private func dropped(_ urls: [URL]) {
        guard let url = urls.first(where: { $0.pathExtension.lowercased() == "app" }) else {
            Alerts.show(text: "Нужен файл .app.")
            return
        }
        finish(ApplicationCatalog.describe(url))
    }

    private func finish(_ row: ApplicationCatalog.Row) {
        window.orderOut(nil)
        onPick?(row)
    }
}

private final class FlippedBox: NSView {
    override var isFlipped: Bool { true }
}

private final class DropContent: NSView {
    var onDrop: (([URL]) -> Void)?
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { return nil }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [NSURL], !urls.isEmpty else {
            return false
        }
        onDrop?(urls.map { $0 as URL })
        return true
    }
}

struct CharacterOption: Equatable {
    var title: String
    var source: CharacterSource
}

final class CharacterPickerController: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    var onPick: ((CharacterSource) -> Void)?
    private let window: NSWindow
    private let table = NSTableView()
    private var rows: [CharacterOption] = []

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Персонаж"
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        let content = FlippedBox(frame: NSRect(x: 0, y: 0, width: 420, height: 420))
        window.contentView = content
        let hint = NSTextField(wrappingLabelWithString: "Сначала персонаж, потом приложение. Dot — встроенный Rive. Остальные — папки в Application Support/Stikki/Characters.")
        hint.frame = NSRect(x: 20, y: 16, width: 380, height: 48)
        content.addSubview(hint)
        let scroll = NSScrollView(frame: NSRect(x: 20, y: 72, width: 380, height: 270))
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("character"))
        column.width = 360
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 26
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(choose)
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        content.addSubview(scroll)
        let choose = NSButton(title: "Дальше", target: self, action: #selector(self.choose))
        choose.frame = NSRect(x: 280, y: 360, width: 120, height: 32)
        content.addSubview(choose)
    }

    func show(_ options: [CharacterOption]) {
        rows = options
        table.reloadData()
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("character-cell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTextField ?? NSTextField(labelWithString: "")
        cell.identifier = identifier
        cell.stringValue = rows[row].title
        return cell
    }

    @objc private func choose() {
        let row = table.selectedRow
        guard row >= 0, row < rows.count else {
            Alerts.show(text: "Выберите персонажа.")
            return
        }
        let source = rows[row].source
        window.orderOut(nil)
        onPick?(source)
    }
}
