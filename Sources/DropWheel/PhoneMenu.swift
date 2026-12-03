import AppKit
import QuickLookThumbnailing
import Quartz
import UniformTypeIdentifiers

/// The menu's iPhone row. Hidden while Sync with iPhone is off, so the menu is exactly as it was. On, it heads the menu
/// as "iPhone 17 Pro Max ›", and its submenu holds how the iPhone is linked, a search field and what went either way
/// (PhoneHistory), newest first. Each copy opens a submenu: Open, Quick Look, Copy, Show in Finder and Share… (text:
/// Copy and Share…).
///
/// The row comes and goes only while the menu is closed (as UpdateMenu's does), so no row moves under the pointer.
final class PhoneMenu: NSObject, NSMenuDelegate, NSSearchFieldDelegate {
    static let shared = PhoneMenu()
    static let rowTag = 4811, separatorTag = 4812
    /// Rows listed with no search, and at most with one.
    static let recent = 10, found = 20

    private weak var row: NSMenuItem?, separator: NSMenuItem?
    private var field: NSSearchField?
    /// The open submenu, while it is open.
    private weak var list: NSMenu?
    /// The list as last filled (a thumbnail that comes later finds its row there).
    private weak var filled: NSMenu?
    private var thumbs: [UUID: NSImage] = [:]
    private var observers: [NSObjectProtocol] = []

    private override init() {
        super.init()
        observers = [PhoneSync.changed, Settings.didChange].map {
            NotificationCenter.default.addObserver(forName: $0, object: nil, queue: .main) { [weak self] _ in self?.follow() }
        }
    }

    /// The row and the separator under it, for the top of the menu (AppDelegate.makeMenu).
    func topItems() -> [NSMenuItem] {
        let item = NSMenuItem(title: "iPhone", action: nil, keyEquivalent: "")
        item.tag = Self.rowTag
        item.image = NSImage(systemSymbolName: "iphone", accessibilityDescription: nil)
        let sub = NSMenu(title: "iPhone")
        sub.delegate = self
        item.submenu = sub
        let line = NSMenuItem.separator()
        line.tag = Self.separatorTag
        row = item; separator = line
        refresh(force: true)
        return [item, line]
    }

    /// Sync or the switch changed: the row's name follows at once (it moves nothing), its showing or hiding waits for
    /// the menu to close; an open list follows too.
    private func follow() {
        refresh(force: false)
        if let list { fill(list) }
    }

    /// The menu closed: the row catches up (AppDelegate.didClose).
    func menuClosed() { refresh(force: true) }

    private func refresh(force: Bool) {
        guard let row else { return }
        row.title = PhoneSync.shared.phoneName
        let hidden = !PhoneSync.shared.isOn
        guard row.isHidden != hidden else { return }
        if !force, let menu = row.menu, UpdateMenu.isOpen(menu) { return }
        row.isHidden = hidden
        separator?.isHidden = hidden
    }

    // MARK: The list

    func menuNeedsUpdate(_ menu: NSMenu) {
        if let id = menu.identifier.flatMap({ UUID(uuidString: $0.rawValue) }) { return actions(menu, id) }
        if field == nil { field = makeField() }
        field?.stringValue = ""
        fill(menu)
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu.identifier == nil else { return }
        list = menu
        // Typing goes into the search field, not to the menu's own type-to-select.
        DispatchQueue.main.async { [weak self] in
            guard let field = self?.field else { return }
            field.window?.makeFirstResponder(field)
        }
    }

    func menuDidClose(_ menu: NSMenu) { if menu === list { list = nil } }

    func controlTextDidChange(_ note: Notification) { if let list { fill(list) } }

    /// Types into the search field (`--snapshot phone-menu --opt search=…`, self-tests).
    func search(_ words: String, in menu: NSMenu) {
        field?.stringValue = words
        fill(menu)
    }

    /// How the iPhone is linked, the search field, then the copies (or why there are none).
    private func fill(_ menu: NSMenu) {
        filled = menu
        let sync = PhoneSync.shared, query = field?.stringValue ?? ""
        var items: [NSMenuItem] = []

        let header = sync.connected ? "\(sync.status) · In Sync" : sync.status == "Off" ? "Off" : "Looking for \(sync.phoneName)…"
        let status = NSMenuItem(title: header, action: nil, keyEquivalent: "")
        status.isEnabled = false
        status.image = Self.symbol(for: sync.status).flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        items.append(status)

        // The field's row stays as it is (it holds the typing); everything around it is replaced.
        let search = menu.items.first { $0.view != nil && $0.view === field?.superview } ?? {
            let item = NSMenuItem(); item.view = field?.superview; return item
        }()
        items.append(search)

        let moving = query.isEmpty ? sync.moving : []
        let kept = sync.history.search(query).prefix(query.isEmpty ? Self.recent - min(moving.count, Self.recent) : Self.found)
        for r in moving.prefix(Self.recent) { items.append(movingItem(r)) }
        for i in kept { items.append(keptItem(i)) }
        if moving.isEmpty, kept.isEmpty {
            let none = NSMenuItem(title: query.isEmpty ? "Nothing Copied Yet" : "No Results", action: nil, keyEquivalent: "")
            none.isEnabled = false
            items.append(none)
        }
        for item in menu.items where item !== search { menu.removeItem(item) }
        if search.menu == nil { menu.addItem(search) }
        for (n, item) in items.enumerated() where item !== search { menu.insertItem(item, at: n) }
    }

    private func makeField() -> NSSearchField {
        let box = NSView(frame: CGRect(x: 0, y: 0, width: 280, height: 30))
        let field = NSSearchField(frame: CGRect(x: 14, y: 4, width: 252, height: 22))
        field.placeholderString = "Search"
        field.setAccessibilityLabel("Search copies")
        field.delegate = self
        field.sendsSearchStringImmediately = true
        field.autoresizingMask = [.width]
        box.addSubview(field)
        return field
    }

    static func symbol(for status: String) -> String? {
        switch status {
        case "Wi-Fi": return "wifi"
        case "Cable": return "cable.connector"
        case "Bluetooth": return "dot.radiowaves.left.and.right"
        case "iCloud": return "icloud"
        default: return nil
        }
    }

    /// A copy still on its way (or that didn't go): shown, not chosen.
    private func movingItem(_ r: Row) -> NSMenuItem {
        let to = r.copy.origin == "Mac"
        let item = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        Self.label(item, r.copy.name ?? r.copy.kind, r.end == .failed ? "Not Sent" : (to ? "Sending to iPhone…" : "Coming from iPhone…"))
        item.image = NSImage(systemSymbolName: r.copy.symbol, accessibilityDescription: nil)
        item.isEnabled = false
        return item
    }

    private func keptItem(_ i: PhoneHistory.Item) -> NSMenuItem {
        let item = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        let way = i.fromIPhone ? "From iPhone" : "To iPhone"
        let detail = i.isText ? "\(way) · \(Self.when(i.date))" : "\(way) · \(ByteCountFormatter.string(fromByteCount: Int64(i.size), countStyle: .file))"
        Self.label(item, Self.title(i), detail)
        item.image = thumbs[i.id] ?? Self.placeholder(i)
        if thumbs[i.id] == nil, !i.isText { thumbnail(i) }
        let sub = NSMenu(title: Self.title(i))
        sub.identifier = NSUserInterfaceItemIdentifier(i.id.uuidString)
        sub.delegate = self
        item.submenu = sub
        item.representedObject = i.id
        return item
    }

    /// The first line of a text, the name of a file, or "3 Photos".
    static func title(_ i: PhoneHistory.Item) -> String {
        if let t = i.text {
            let line = t.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            return line.count > 48 ? String(line.prefix(47)) + "…" : (line.isEmpty ? i.kind : line)
        }
        return i.files.count == 1 ? i.files[0] : (i.name ?? i.kind)
    }

    static func when(_ d: Date) -> String {
        Calendar.current.isDateInToday(d) ? d.formatted(date: .omitted, time: .shortened) : d.formatted(.dateTime.day().month(.abbreviated))
    }

    /// Two lines: the name, and where it went with its time or size under it.
    static func label(_ item: NSMenuItem, _ title: String, _ detail: String) {
        if #available(macOS 14.4, *) {
            item.title = title
            item.subtitle = detail
        } else {
            let s = NSMutableAttributedString(string: title, attributes: [.font: NSFont.menuFont(ofSize: 0)])
            s.append(NSAttributedString(string: "\n" + detail, attributes: [.font: NSFont.menuFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]))
            item.attributedTitle = s
            item.title = title
        }
        item.setAccessibilityLabel("\(title), \(detail)")
    }

    /// Finder's icon for its kind, until Quick Look's picture comes (and for text, for good).
    private static func placeholder(_ i: PhoneHistory.Item) -> NSImage? {
        let type: UTType = i.kind == "Link" ? .url : i.isText ? .plainText
            : i.files.first.flatMap { UTType(filenameExtension: ($0 as NSString).pathExtension) } ?? .data
        let image = NSWorkspace.shared.icon(for: type)
        image.size = CGSize(width: 28, height: 28)
        return image
    }

    /// Quick Look's small picture of its first file, made once and kept; the row takes it when it comes.
    private func thumbnail(_ i: PhoneHistory.Item) {
        guard let url = PhoneSync.shared.history.urls(i).first else { return }
        let r = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 28, height: 28), scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: r) { [weak self] rep, _ in
            guard let rep else { return }
            let image = Self.square(rep.nsImage, fill: i.kind.contains("Photo") || i.kind.contains("Video"))
            DispatchQueue.main.async {
                guard let self else { return }
                self.thumbs[i.id] = image
                self.filled?.items.first { $0.representedObject as? UUID == i.id }?.image = image
            }
        }
    }

    /// 28 pt with rounded corners: a photo or video fills the square, a document's page fits in it.
    static func square(_ image: NSImage, fill: Bool) -> NSImage {
        let side: CGFloat = 28, w = max(image.size.width, 1), h = max(image.size.height, 1)
        let k = fill ? max(side / w, side / h) : min(side / w, side / h)
        let size = CGSize(width: w * k, height: h * k)
        return NSImage(size: CGSize(width: side, height: side), flipped: false) { rect in
            let box = CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height)
            NSBezierPath(roundedRect: fill ? rect : box, xRadius: 5, yRadius: 5).addClip()
            image.draw(in: box)
            return true
        }
    }

    // MARK: One copy

    private func actions(_ menu: NSMenu, _ id: UUID) {
        menu.removeAllItems()
        guard let i = PhoneSync.shared.history.items.first(where: { $0.id == id }) else { return }
        let urls = PhoneSync.shared.history.urls(i)
        func add(_ title: String, _ action: Selector) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = id
            menu.addItem(item)
        }
        if !urls.isEmpty {
            add("Open", #selector(open(_:)))
            add("Quick Look", #selector(look(_:)))
        }
        if i.text != nil || !urls.isEmpty { add("Copy", #selector(copy(_:))) }
        if !urls.isEmpty { add("Show in Finder", #selector(reveal(_:))) }
        let things: [Any] = i.text.map { [$0] } ?? urls
        if !things.isEmpty {
            menu.addItem(.separator())
            menu.addItem(NSSharingServicePicker(items: things).standardShareMenuItem)
        }
        if menu.items.isEmpty {
            let gone = NSMenuItem(title: "File Is Gone", action: nil, keyEquivalent: "")
            gone.isEnabled = false
            menu.addItem(gone)
        }
    }

    private func item(_ sender: NSMenuItem) -> PhoneHistory.Item? {
        guard let id = sender.representedObject as? UUID else { return nil }
        return PhoneSync.shared.history.items.first { $0.id == id }
    }

    @objc private func open(_ sender: NSMenuItem) {
        guard let i = item(sender) else { return }
        PhoneSync.shared.history.urls(i).forEach { NSWorkspace.shared.open($0) }
    }

    @objc private func look(_ sender: NSMenuItem) {
        guard let i = item(sender) else { return }
        QuickLookFiles.shared.show(PhoneSync.shared.history.urls(i))
    }

    @objc private func copy(_ sender: NSMenuItem) {
        guard let i = item(sender) else { return }
        PhoneSync.shared.copyAgain(i)
    }

    @objc private func reveal(_ sender: NSMenuItem) {
        guard let i = item(sender) else { return }
        NSWorkspace.shared.activateFileViewerSelecting(PhoneSync.shared.history.urls(i))
    }
}

/// Quick Look's panel for a few files, from a menu (YummyOrange has no window of its own to answer for them).
final class QuickLookFiles: NSObject, QLPreviewPanelDataSource {
    static let shared = QuickLookFiles()
    private var urls: [URL] = []

    func show(_ urls: [URL]) {
        guard !urls.isEmpty, let panel = QLPreviewPanel.shared() else { return }
        self.urls = urls
        NSApp.activate(ignoringOtherApps: true)
        panel.dataSource = self
        panel.reloadData()
        panel.currentPreviewItemIndex = 0
        panel.makeKeyAndOrderFront(nil)
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { urls.count }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { urls[index] as NSURL }
}
