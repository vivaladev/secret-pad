import AppKit

final class CatalogView: NSView, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    var onBack: (() -> Void)?
    private let title = PixelLabel(labelWithString: "Сохранённые ключи")
    private let back = PixelButton(title: "К вводу", fill: gray)
    private let search = PixelText(placeholder: "Поиск по тегу")
    private let sort = PixelButton(title: "Имя: A–Z", fill: gray)
    private let edit = PixelButton(title: "Изменить теги", fill: green)
    private let status = PixelLabel(labelWithString: "")
    private let scroll = NSScrollView()
    private let table = NSTableView()
    private let nameColumn = NSTableColumn(identifier: .init("name"))
    private let tagColumn = NSTableColumn(identifier: .init("tags"))
    private var names: [String] = []
    private var tags: Catalog.Tags = [:]
    private var visible: [String] = []
    private var ascending = true
    private var errorMessage: String?

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        autoresizingMask = [.width, .height]
        title.font = pixelFont(size: 24, heavy: true)
        title.textColor = green
        status.font = pixelFont(size: 14, heavy: false)
        status.lineBreakMode = .byTruncatingTail
        back.onClick = { [weak self] in self?.onBack?() }
        search.field.delegate = self
        sort.onClick = { [weak self] in
            guard let self else { return }
            self.ascending.toggle()
            self.sort.title = self.ascending ? "Имя: A–Z" : "Имя: Z–A"
            self.sort.needsDisplay = true
            self.filter()
        }
        edit.onClick = { [weak self] in self?.editTags() }
        edit.isEnabled = false
        nameColumn.title = "Имя ключа"
        tagColumn.title = "Теги"
        table.addTableColumn(nameColumn)
        table.addTableColumn(tagColumn)
        table.backgroundColor = fieldBg
        table.rowHeight = 32
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(editTags)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = table
        for view in [title, back, search, sort, scroll, status, edit] as [NSView] {
            addSubview(view)
        }
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        bg.setFill()
        dirtyRect.fill()
    }

    override func layout() {
        super.layout()
        let width = bounds.width - 44
        title.frame = NSRect(x: 22, y: 12, width: width - 160, height: 36)
        back.frame = NSRect(x: width - 118, y: 8, width: 140, height: 40)
        search.frame = NSRect(x: 22, y: 60, width: width - 150, height: 40)
        sort.frame = NSRect(x: width - 118, y: 60, width: 140, height: 40)
        scroll.frame = NSRect(x: 22, y: 112, width: width, height: bounds.height - 184)
        nameColumn.width = floor(width * 0.56)
        table.sizeLastColumnToFit()
        edit.frame = NSRect(x: width - 178, y: bounds.height - 58, width: 200, height: 40)
        status.frame = NSRect(x: 22, y: bounds.height - 49, width: width - 212, height: 22)
    }

    func refresh() {
        errorMessage = nil
        do {
            names = try Catalog.savedNames()
        } catch {
            names = []
            errorMessage = "Нет доступа к Связке ключей."
        }
        do {
            tags = try TagStore.local.load()
        } catch {
            tags = [:]
            errorMessage = "Не удалось прочитать файл тегов."
        }
        filter()
        window?.makeFirstResponder(search.field)
    }

    func controlTextDidChange(_ obj: Notification) { filter() }

    private func filter() {
        let selected = selectedName
        visible = Catalog.matching(names, tags: tags, search: search.text, ascending: ascending)
        table.deselectAll(nil)
        table.reloadData()
        if let selected, let row = visible.firstIndex(of: selected) {
            table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            table.scrollRowToVisible(row)
        } else if !visible.isEmpty {
            table.scrollRowToVisible(0)
        }
        edit.isEnabled = selectedName != nil && errorMessage == nil
        status.textColor = errorMessage == nil ? muted : danger
        status.stringValue = errorMessage ?? (names.isEmpty ? "Сохранённых ключей пока нет."
            : visible.isEmpty ? "Совпадений нет." : "Ключей: \(visible.count) из \(names.count)")
    }

    func numberOfRows(in tableView: NSTableView) -> Int { visible.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let name = visible[row]
        let labels = tags[name] ?? []
        let text = column === nameColumn ? name : labels.joined(separator: ", ")
        let label = PixelLabel(labelWithString: text.isEmpty ? "—" : text)
        label.font = pixelFont(size: 14, heavy: false)
        label.textColor = column === nameColumn ? ink : labels.isEmpty ? muted : green
        label.lineBreakMode = .byTruncatingTail
        label.toolTip = text
        return label
    }

    private var selectedName: String? {
        visible.indices.contains(table.selectedRow) ? visible[table.selectedRow] : nil
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        edit.isEnabled = selectedName != nil && errorMessage == nil
    }

    @objc private func editTags() {
        guard let window, let name = selectedName, errorMessage == nil else { return }
        let alert = NSAlert()
        alert.messageText = name
        alert.informativeText = "Теги через запятую. Очистите поле, чтобы снять все теги. Теги хранятся только на этом Mac."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 380, height: 26))
        field.usesSingleLineMode = true
        field.stringValue = (tags[name] ?? []).joined(separator: ", ")
        alert.accessoryView = field
        alert.addButton(withTitle: "Сохранить")
        alert.addButton(withTitle: "Отмена")
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            let labels = Catalog.parse(field.stringValue)
            do {
                try TagStore.local.update([name: labels])
                self.tags[name] = labels
                self.filter()
            } catch {
                self.status.textColor = danger
                self.status.stringValue = "Не удалось сохранить теги."
            }
        }
    }
}
