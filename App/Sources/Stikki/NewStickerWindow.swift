import AppKit
import StikkiCore
import StikkiDoll

final class NewStickerController: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var onCreate: ((StickerRecord) -> Void)?
    var onNeedPro: (() -> Void)?
    var onImportPack: ((URL) -> Void)?

    private let window: NSWindow
    private let table = NSTableView()
    private let search = NSSearchField()
    private let preview = NSView()
    private var doll: VectorDollView?
    private var previewTimer: Timer?
    private let scope = NSSegmentedControl(labels: [
        L10n.text("target.app", "Программа"),
        L10n.text("target.folder", "Папка"),
        L10n.text("target.file", "Файл"),
        L10n.text("target.link", "Ссылка"),
    ], trackingMode: .selectOne, target: nil, action: nil)
    private let urlField = NSTextField()
    private let captionField = NSTextField()
    private let countLabel = NSTextField(labelWithString: "")
    private var rows: [ApplicationCatalog.Row] = []
    private var shown: [ApplicationCatalog.Row] = []
    private var characters: [(pack: LoadedPack, character: PackCharacter)] = []
    private var entries: [GalleryEntry] = []
    private var bundledIDs: Set<String> = []
    private var selectedCharacter = 0
    private var chosenURL: URL?
    private var isPro = false
    private let gridScroll = NSScrollView()
    private let grid = FlippedBox()

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 880, height: 560),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = L10n.text("new.title", "Новый стикер")
        window.isReleasedWhenClosed = false
        let content = DropContent(frame: NSRect(x: 0, y: 0, width: 880, height: 560))
        content.onDrop = { [weak self] urls in self?.dropped(urls) }
        window.contentView = content
        let leftTitle = NSTextField(labelWithString: L10n.text("new.character", "1  Персонаж"))
        leftTitle.font = .systemFont(ofSize: 13, weight: .semibold)
        leftTitle.frame = NSRect(x: 20, y: 16, width: 300, height: 20)
        content.addSubview(leftTitle)
        preview.frame = NSRect(x: 20, y: 44, width: 300, height: 180)
        preview.wantsLayer = true
        preview.layer?.backgroundColor = NSColor(calibratedWhite: 0.96, alpha: 1).cgColor
        preview.layer?.cornerRadius = 12
        content.addSubview(preview)
        gridScroll.frame = NSRect(x: 20, y: 236, width: 320, height: 250)
        gridScroll.hasVerticalScroller = true
        gridScroll.drawsBackground = false
        gridScroll.documentView = grid
        content.addSubview(gridScroll)
        let rightTitle = NSTextField(labelWithString: L10n.text("new.target", "2  Что открывать"))
        rightTitle.font = .systemFont(ofSize: 13, weight: .semibold)
        rightTitle.frame = NSRect(x: 360, y: 16, width: 300, height: 20)
        content.addSubview(rightTitle)
        scope.frame = NSRect(x: 360, y: 44, width: 490, height: 28)
        scope.selectedSegment = 0
        scope.target = self
        scope.action = #selector(scopeChanged)
        content.addSubview(scope)
        search.frame = NSRect(x: 360, y: 84, width: 490, height: 28)
        search.placeholderString = L10n.text("new.search", "Поиск программы")
        search.delegate = self
        content.addSubview(search)
        let scroll = NSScrollView(frame: NSRect(x: 360, y: 124, width: 490, height: 300))
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("app"))
        column.width = 460
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 28
        table.dataSource = self
        table.delegate = self
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        content.addSubview(scroll)
        urlField.placeholderString = "https://"
        urlField.frame = NSRect(x: 360, y: 124, width: 490, height: 28)
        urlField.isHidden = true
        content.addSubview(urlField)
        captionField.placeholderString = L10n.text("new.caption", "Подпись")
        captionField.frame = NSRect(x: 360, y: 160, width: 490, height: 28)
        captionField.isHidden = true
        content.addSubview(captionField)
        countLabel.frame = NSRect(x: 20, y: 508, width: 360, height: 22)
        countLabel.textColor = .secondaryLabelColor
        content.addSubview(countLabel)
        let cancel = NSButton(title: L10n.text("common.cancel", "Отмена"), target: self, action: #selector(cancel))
        cancel.frame = NSRect(x: 600, y: 508, width: 110, height: 32)
        content.addSubview(cancel)
        let create = NSButton(title: L10n.text("new.create", "Создать стикер"), target: self, action: #selector(create))
        create.frame = NSRect(x: 720, y: 508, width: 140, height: 32)
        create.bezelStyle = .rounded
        create.keyEquivalent = "\r"
        content.addSubview(create)
    }

    func show(packs: [LoadedPack], isPro: Bool, used: Int, limit: Int, bundledIDs: Set<String>) {
        self.isPro = isPro
        self.bundledIDs = bundledIDs
        characters = packs.flatMap { pack in pack.characters.map { (pack, $0) } }
        entries = GalleryCatalog.entries(packs: packs, isPro: isPro, bundledIDs: bundledIDs)
        if let open = entries.firstIndex(where: { !$0.locked }) {
            selectedCharacter = open
        } else {
            selectedCharacter = 0
        }
        rebuildGrid()
        showPreview()
        rows = ApplicationCatalog.installed()
        applyFilter()
        let cap = isPro ? "Pro" : "\(used) / \(limit)"
        countLabel.stringValue = L10n.text("new.count", "Стикеры") + ": \(cap)"
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        previewTimer?.invalidate()
        previewTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
            self?.doll?.advance(dt: 1.0 / 20.0)
        }
    }

    func controlTextDidChange(_ obj: Notification) { applyFilter() }

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let label = NSTextField(labelWithString: shown[row].name)
        return label
    }

    @objc private func scopeChanged() {
        let link = scope.selectedSegment == 3
        let list = scope.selectedSegment == 0
        search.isHidden = !list
        table.enclosingScrollView?.isHidden = !list
        urlField.isHidden = !link
        captionField.isHidden = !link
        if scope.selectedSegment == 1 || scope.selectedSegment == 2 { pickPath() }
    }

    @objc private func cancel() {
        previewTimer?.invalidate()
        window.orderOut(nil)
    }

    @objc private func create() {
        guard characters.indices.contains(selectedCharacter) else {
            Alerts.show(text: L10n.text("new.needCharacter", "Выберите персонажа."))
            return
        }
        let entry = characters[selectedCharacter]
        if entries.indices.contains(selectedCharacter), entries[selectedCharacter].locked {
            onNeedPro?()
            return
        }
        let character = CharacterSource.vectorDoll(named: entry.character.id, pack: entry.pack.manifest.id)
        let record: StickerRecord
        switch scope.selectedSegment {
        case 1:
            guard let chosenURL else { Alerts.show(text: L10n.text("new.needFolder", "Выберите папку.")); return }
            record = make(character, kind: .folder, name: chosenURL.lastPathComponent, url: chosenURL, bundle: nil, link: nil)
        case 2:
            guard let chosenURL else { Alerts.show(text: L10n.text("new.needFile", "Выберите файл.")); return }
            record = make(character, kind: .file, name: chosenURL.lastPathComponent, url: chosenURL, bundle: nil, link: nil)
        case 3:
            let raw = urlField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let url = URL(string: raw), url.scheme != nil else {
                Alerts.show(text: L10n.text("new.needLink", "Нужна ссылка с адресом."))
                return
            }
            let name = captionField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            record = make(character, kind: .link, name: name.isEmpty ? url.host ?? raw : name, url: nil, bundle: nil, link: raw)
        default:
            let row = table.selectedRow
            guard row >= 0, row < shown.count else {
                Alerts.show(text: L10n.text("new.needApp", "Выберите программу."))
                return
            }
            let app = shown[row]
            record = make(character, kind: .application, name: app.name, url: app.url, bundle: app.bundleIdentifier, link: nil)
        }
        previewTimer?.invalidate()
        window.orderOut(nil)
        onCreate?(record)
    }

    @objc private func chooseCharacter(_ sender: NSButton) {
        guard entries.indices.contains(sender.tag) else { return }
        if entries[sender.tag].locked {
            onNeedPro?()
            return
        }
        selectedCharacter = sender.tag
        rebuildGrid()
        showPreview()
        if scope.selectedSegment == 0, table.selectedRow >= 0, table.selectedRow < shown.count {
            suggest(for: shown[table.selectedRow])
        }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = table.selectedRow
        guard row >= 0, row < shown.count else { return }
        suggest(for: shown[row])
    }

    private func suggest(for row: ApplicationCatalog.Row) {
        let category = CategoryTable.category(bundleIdentifier: row.bundleIdentifier, displayName: row.name)
        let names = characters.map { $0.character.id }
        guard let name = CategoryTable.suggest(category: category, available: names),
              let index = characters.firstIndex(where: { $0.character.id == name }),
              !entries[index].locked
        else { return }
        selectedCharacter = index
        rebuildGrid()
        showPreview()
    }

    private func make(_ character: CharacterSource, kind: LaunchTargetKind, name: String, url: URL?, bundle: String?, link: String?) -> StickerRecord {
        StickerRecord(
            id: UUID().uuidString,
            bundleIdentifier: bundle,
            bookmarkBase64: url.flatMap { AppLaunch.bookmark(for: $0) },
            appPath: url?.path,
            displayName: name,
            character: character,
            side: 180,
            targetKind: kind,
            linkURL: link
        )
    }

    private func rebuildGrid() {
        grid.subviews.forEach { $0.removeFromSuperview() }
        var y: CGFloat = 0
        var lastPack = ""
        for (index, entry) in entries.enumerated() {
            if entry.packID != lastPack {
                let header = NSTextField(labelWithString: entry.packName)
                header.font = .systemFont(ofSize: 12, weight: .semibold)
                header.textColor = .secondaryLabelColor
                header.frame = NSRect(x: 0, y: y, width: 300, height: 18)
                grid.addSubview(header)
                y += 22
                lastPack = entry.packID
            }
            var title = entry.title
            if entry.locked { title += " · Pro" }
            let button = NSButton(title: title, target: self, action: #selector(chooseCharacter(_:)))
            button.tag = index
            button.bezelStyle = .rounded
            button.font = .systemFont(ofSize: 12)
            (button.cell as? NSButtonCell)?.lineBreakMode = .byTruncatingTail
            button.frame = NSRect(x: 0, y: y, width: 300, height: 26)
            if index == selectedCharacter { button.state = .on }
            grid.addSubview(button)
            y += 30
        }
        grid.frame = NSRect(x: 0, y: 0, width: 304, height: max(240, y))
    }

    private func showPreview() {
        doll?.removeFromSuperview()
        doll = nil
        guard characters.indices.contains(selectedCharacter) else { return }
        let entry = characters[selectedCharacter]
        let view = VectorDollView(frame: NSRect(x: 50, y: 10, width: 160, height: 160), character: entry.character.id, directory: entry.character.directory)
        preview.addSubview(view)
        doll = view
    }

    private func applyFilter() {
        let query = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            shown = rows
        } else {
            shown = rows.filter { $0.name.localizedCaseInsensitiveContains(query) || ($0.bundleIdentifier?.localizedCaseInsensitiveContains(query) ?? false) }
        }
        table.reloadData()
    }

    private func pickPath() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = scope.selectedSegment == 2
        panel.canChooseDirectories = scope.selectedSegment == 1
        panel.allowsMultipleSelection = false
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.chosenURL = url
            self?.captionField.stringValue = url.lastPathComponent
        }
    }

    private func dropped(_ urls: [URL]) {
        if let zip = urls.first(where: { $0.pathExtension.lowercased() == "zip" }) {
            onImportPack?(zip)
            return
        }
        if let app = urls.first(where: { $0.pathExtension.lowercased() == "app" }) {
            scope.selectedSegment = 0
            scopeChanged()
            let row = ApplicationCatalog.describe(app)
            rows.insert(row, at: 0)
            applyFilter()
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            return
        }
        if let folder = urls.first(where: { url in
            var directory: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) && directory.boolValue
        }) {
            scope.selectedSegment = 1
            chosenURL = folder
            scopeChanged()
            return
        }
        if let file = urls.first {
            scope.selectedSegment = 2
            chosenURL = file
            scopeChanged()
        }
    }
}
