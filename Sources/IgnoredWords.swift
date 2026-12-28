import Cocoa

/// A small window to view, add and remove words PimPid must never auto-correct.
final class IgnoredWordsController: NSObject, NSTableViewDataSource, NSTextFieldDelegate {
    private let window: NSWindow
    private let table = NSTableView()
    private let field = NSTextField()
    private var words: [String]
    private let onChange: (Set<String>) -> Void
    private var placed = false

    init(words: Set<String>, onChange: @escaping (Set<String>) -> Void) {
        self.words = words.sorted()
        self.onChange = onChange
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 420),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.title = "PimPid: Ignored Words"
        window.isReleasedWhenClosed = false
        build()
    }

    private func build() {
        let content = window.contentView!

        let label = NSTextField(wrappingLabelWithString: "PimPid never auto-corrects these words. Words you undo with Backspace or ⌃⌥Z are added here automatically.")
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabelColor
        label.frame = NSRect(x: 16, y: 372, width: 328, height: 36)
        content.addSubview(label)

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("word"))
        col.title = "Ignored word"
        col.isEditable = false
        col.width = 300
        table.addTableColumn(col)
        table.dataSource = self
        table.allowsMultipleSelection = true
        table.usesAlternatingRowBackgroundColors = true
        let scroll = NSScrollView(frame: NSRect(x: 16, y: 100, width: 328, height: 262))
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        content.addSubview(scroll)

        let remove = NSButton(title: "Remove Selected", target: self, action: #selector(removeSelected))
        remove.frame = NSRect(x: 16, y: 62, width: 140, height: 28)
        content.addSubview(remove)
        let removeAll = NSButton(title: "Remove All", target: self, action: #selector(removeAll))
        removeAll.frame = NSRect(x: 164, y: 62, width: 110, height: 28)
        content.addSubview(removeAll)

        field.placeholderString = "Type a word to ignore"
        field.frame = NSRect(x: 16, y: 22, width: 252, height: 24)
        field.target = self
        field.action = #selector(addWord)
        content.addSubview(field)
        let add = NSButton(title: "Add", target: self, action: #selector(addWord))
        add.frame = NSRect(x: 276, y: 20, width: 68, height: 28)
        add.bezelColor = NSColor(srgbRed: 48/255, green: 111/255, blue: 199/255, alpha: 1)   // CP AXTRA blue
        add.keyEquivalent = ""
        content.addSubview(add)
    }

    func show() {
        table.reloadData()
        if !placed { window.center(); placed = true }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Called when the app itself changes the list (e.g. after an undo).
    func reload(_ new: Set<String>) {
        words = new.sorted()
        table.reloadData()
    }

    // MARK: actions

    @objc private func addWord() {
        let w = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !w.isEmpty, !words.contains(w) else { field.stringValue = ""; return }
        words.append(w); words.sort()
        field.stringValue = ""
        commit()
        if let i = words.firstIndex(of: w) { table.scrollRowToVisible(i) }
    }

    @objc private func removeSelected() {
        let rows = table.selectedRowIndexes
        guard !rows.isEmpty else { NSSound.beep(); return }
        for i in rows.sorted(by: >) { words.remove(at: i) }
        commit()
    }

    @objc private func removeAll() {
        guard !words.isEmpty else { return }
        let a = NSAlert()
        a.messageText = "Remove all \(words.count) ignored words?"
        a.informativeText = "PimPid may auto-correct them again."
        a.addButton(withTitle: "Remove All")
        a.addButton(withTitle: "Cancel")
        a.beginSheetModal(for: window) { [weak self] r in
            guard r == .alertFirstButtonReturn, let self else { return }
            self.words.removeAll()
            self.commit()
        }
    }

    private func commit() {
        table.reloadData()
        onChange(Set(words))
    }

    // MARK: data source

    func numberOfRows(in tableView: NSTableView) -> Int { words.count }
    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? { words[row] }
}
