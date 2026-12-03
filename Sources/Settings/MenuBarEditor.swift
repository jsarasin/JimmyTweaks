import AppKit

private final class MenuRowIconButton: NSButton {
    var handler: (() -> Void)?
    private var tracking: NSTrackingArea?
    private var hovered = false
    init(symbol: String, label: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(frame: .zero)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        imagePosition = .imageOnly; isBordered = false
        toolTip = label; setAccessibilityLabel(label)
        target = self; action = #selector(invoke)
        widthAnchor.constraint(equalToConstant: 28).isActive = true
        heightAnchor.constraint(equalToConstant: 28).isActive = true
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }
    @objc private func invoke() { handler?() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area); tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        if hovered || cell?.isHighlighted == true {
            NSColor.controlAccentColor.withAlphaComponent(cell?.isHighlighted == true ? 0.35 : 0.16).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5).fill()
        }
        super.draw(dirtyRect)
    }
}

final class MenuBarEditor: NSView, NSTableViewDataSource, NSTableViewDelegate {
    let table = NSTableView()
    private let preferences: PreferenceStore
    private let source: () -> [MenuBarEntry]
    private let navigate: (SearchDestination) -> Void
    private var entries: [MenuBarEntry] = []
    private var signature: [String] = []
    private let delete = ActionButton("Delete") {}
    private let restore = ActionButton("Restore Deleted Items") {}
    private let empty = UI.caption("No menu items are available. Show the menu bar icon in General to edit its contents.")
    private let dragType = NSPasteboard.PasteboardType("app.jimmytweaks.menu-entry")
    private let dragToken = UUID().uuidString
    init(preferences: PreferenceStore, source: @escaping () -> [MenuBarEntry], navigate: @escaping (SearchDestination) -> Void) {
        self.preferences = preferences; self.source = source; self.navigate = navigate
        super.init(frame: .zero)
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("entry"))
        table.addTableColumn(column); table.headerView = nil; table.rowHeight = 38
        table.dataSource = self; table.delegate = self
        table.allowsMultipleSelection = false
        table.setAccessibilityLabel("Live menu bar contents")
        table.identifier = NSUserInterfaceItemIdentifier("mishmash.menuBarItems")
        table.registerForDraggedTypes([dragType]); table.setDraggingSourceOperationMask(.move, forLocal: true)
        let scroll = UI.scrollTable(table, height: 300)
        delete.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil); delete.imagePosition = .imageLeading
        delete.identifier = NSUserInterfaceItemIdentifier("mishmash.menuBarItems.delete")
        delete.toolTip = "Remove the selected shortcut from this menu. Its feature keeps running."
        delete.handler = { [weak self] in
            guard let self, let entry = self.selected else { return }
            var layout = self.preferences.menuBarLayout; layout.deleted.insert(entry.id)
            self.preferences.menuBarLayout = layout
        }
        restore.handler = { [weak self] in
            guard let self else { return }; var layout = self.preferences.menuBarLayout
            layout.deleted.removeAll(); self.preferences.menuBarLayout = layout
        }
        let content = UI.vertical([scroll, empty, UI.horizontal([delete, NSView(), restore])])
        UI.pin(content, in: self)
        for child in content.arrangedSubviews {
            child.translatesAutoresizingMaskIntoConstraints = false
            child.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        }
        refresh()
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }
    private var selected: MenuBarEntry? { entries.indices.contains(table.selectedRow) ? entries[table.selectedRow] : nil }
    func refresh() {
        let selection = selected?.id
        let updated = source(), hidden = preferences.menuBarLayout.hidden
        let updatedSignature = updated.map { $0.id + "\n" + $0.title + (hidden.contains($0.id) ? " hidden" : "") }
        entries = updated
        if signature != updatedSignature {
            signature = updatedSignature
            table.reloadData()
            if let selection, let index = entries.firstIndex(where: { $0.id == selection }) {
                table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            }
        }
        delete.isEnabled = selected != nil
        restore.isEnabled = !preferences.menuBarLayout.deleted.isEmpty
        empty.isHidden = !entries.isEmpty
    }
    func numberOfRows(in tableView: NSTableView) -> Int { entries.count }
    func tableViewSelectionDidChange(_ notification: Notification) { delete.isEnabled = selected != nil }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard entries.indices.contains(row) else { return nil }
        let entry = entries[row], hidden = preferences.menuBarLayout.hidden.contains(entry.id)
        let grip = NSImageView(image: NSImage(systemSymbolName: "line.3.horizontal", accessibilityDescription: "Drag to reorder")!)
        grip.contentTintColor = .tertiaryLabelColor
        grip.widthAnchor.constraint(equalToConstant: 16).isActive = true
        let title = NSTextField(labelWithString: entry.title)
        title.font = .systemFont(ofSize: 12); title.lineBreakMode = .byTruncatingTail
        title.textColor = hidden ? .secondaryLabelColor : .labelColor
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let hide = MenuRowIconButton(symbol: hidden ? "eye.slash" : "eye", label: "\(hidden ? "Show" : "Hide") \(entry.title)") { [weak self] in
            guard let self else { return }; var layout = self.preferences.menuBarLayout
            if layout.hidden.contains(entry.id) { layout.hidden.remove(entry.id) } else { layout.hidden.insert(entry.id) }
            self.preferences.menuBarLayout = layout
        }
        hide.identifier = NSUserInterfaceItemIdentifier("mishmash.menuBarItems.\(entry.id).hide")
        let settings = MenuRowIconButton(symbol: "gearshape", label: "Settings for \(entry.title)") { [weak self] in self?.navigate(entry.destination) }
        settings.identifier = NSUserInterfaceItemIdentifier("mishmash.menuBarItems.\(entry.id).settings")
        let cell = NSView(), content = UI.horizontal([grip, title, NSView(), hide, settings], spacing: 6)
        UI.pin(content, in: cell, inset: 4)
        return cell
    }
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        guard entries.indices.contains(row) else { return nil }
        let item = NSPasteboardItem(); item.setString(dragToken + "\n" + entries[row].id, forType: dragType); return item
    }
    private func draggedID(_ info: NSDraggingInfo) -> String? {
        guard (info.draggingSource as? NSTableView) === table,
              let value = info.draggingPasteboard.string(forType: dragType), value.hasPrefix(dragToken + "\n") else { return nil }
        let id = String(value.dropFirst(dragToken.count + 1))
        return entries.contains { $0.id == id } ? id : nil
    }
    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
        guard draggedID(info) != nil else { return [] }
        tableView.setDropRow(row, dropOperation: .above); return .move
    }
    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation operation: NSTableView.DropOperation) -> Bool {
        guard let id = draggedID(info), (0...entries.count).contains(row) else { return false }
        let next = entries.dropFirst(row).first { $0.id != id }?.id
        var layout = preferences.menuBarLayout
        layout.move(id, before: next, available: entries.map(\.id)); preferences.menuBarLayout = layout
        return true
    }
}
