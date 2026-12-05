import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

/// The menu's iPhone row. Hidden while Sync with iPhone is off, so the menu is exactly as it was. On, it heads the menu
/// as "iPhone 17 Pro Max ›", and its submenu holds a search field and what went either way (PhoneHistory), newest first.
/// No line about how the iPhone is linked (the user, 5 Dec 2026: "we don't need to tell stupid info to user"); Settings ›
/// iPhone says why, when something is wrong. Each copy drags straight out of the list (PhoneMenuRow), opens on a click (a text is
/// copied), and a right-click shows Open, Copy and Show in Finder (a text: Copy) under its row, in the list, which stays
/// open. Nothing more (the user, 5 Dec 2026: "only open, copy and show in finder").
///
/// The row comes and goes only while the menu is closed (as UpdateMenu's does), so no row moves under the pointer.
final class PhoneMenu: NSObject, NSMenuDelegate, NSSearchFieldDelegate {
    static let shared = PhoneMenu()
    static let rowTag = 4811, separatorTag = 4812, optionTag = 4813
    /// Rows listed with no search, and at most with one.
    static let recent = 10, found = 20

    private weak var row: NSMenuItem?, separator: NSMenuItem?
    private var field: NSSearchField?
    /// The field's place at the top of the list (its menu item's view). Kept here: a view doesn't keep its superview.
    private var well: SearchWell?
    /// The open submenu, while it is open.
    private weak var list: NSMenu?
    /// The list as last filled (a thumbnail that comes later finds its row there).
    private weak var filled: NSMenu?
    private var thumbs: [UUID: NSImage] = [:]
    /// The copy whose options show under its row (right-clicked), while the list is open.
    private var expanded: UUID?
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
        if field == nil { let w = SearchWell(makeField()); well = w; field = w.field }
        field?.stringValue = ""
        expanded = nil
        fill(menu)
    }

    func menuWillOpen(_ menu: NSMenu) {
        list = menu
        // Typing goes into the search field, not to the menu's own type-to-select.
        DispatchQueue.main.async { [weak self] in
            guard let field = self?.field else { return }
            field.window?.makeFirstResponder(field)
        }
    }

    func menuDidClose(_ menu: NSMenu) { if menu === list { list = nil } }

    /// The copies' rows draw their own highlight: told here as the pointer or the arrow keys move.
    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        for i in menu.items { (i.view as? PhoneMenuRow)?.setHighlighted(i === item) }
    }

    func controlTextDidChange(_ note: Notification) { if let list { fill(list) } }

    /// Types into the search field (`--snapshot phone-menu --opt search=…`, self-tests).
    func search(_ words: String, in menu: NSMenu) {
        field?.stringValue = words
        fill(menu)
    }

    /// The search field, then the copies (or why there are none).
    private func fill(_ menu: NSMenu) {
        filled = menu
        let sync = PhoneSync.shared, query = field?.stringValue ?? ""
        var items: [NSMenuItem] = []

        // The field's row stays as it is (it holds the typing); everything around it is replaced.
        let search = menu.items.first { $0.view != nil && $0.view === well } ?? {
            let item = NSMenuItem(); item.view = well; return item
        }()
        items.append(search)

        let moving = query.isEmpty ? sync.moving : []
        let kept = sync.history.search(query).prefix(query.isEmpty ? Self.recent - min(moving.count, Self.recent) : Self.found)
        for r in moving.prefix(Self.recent) { items.append(movingItem(r)) }
        for i in kept {
            items.append(keptItem(i))
            if i.id == expanded { items += optionItems(i.id) }
        }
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
        let field = NSSearchField(frame: .zero)
        field.placeholderString = "Search"
        field.setAccessibilityLabel("Search copies")
        field.delegate = self
        field.sendsSearchStringImmediately = true
        return field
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
        // Drawn by a view of its own so it can be dragged out (a menu's own rows can't). No submenu: press and pull to drag it
        // out, click to open it (a text is copied), right-click for the rest.
        let id = i.id
        let row = PhoneMenuRow(id: id, title: Self.title(i), detail: detail, image: item.image, isFile: !i.isText) {
            guard let i = PhoneSync.shared.history.items.first(where: { $0.id == id }) else { return ([], nil) }
            return (PhoneSync.shared.history.urls(i), i.text)
        }
        row.click = { [weak self] in self?.choose(id) }
        row.rightClick = { [weak self] in self?.toggleOptions(id) }
        item.view = row
        // Return on a row chosen with the arrow keys does what a click does.
        item.target = self
        item.action = #selector(chosen(_:))
        if thumbs[i.id] == nil, !i.isText { thumbnail(i) }
        item.representedObject = i.id
        return item
    }

    /// A right-click on a copy's row: its options show under it (another's close), or hide if they showed. Only those
    /// items move; the rows stay as they are under the pointer.
    private func toggleOptions(_ id: UUID) {
        guard let menu = list ?? filled else { return }
        for item in menu.items where item.tag == Self.optionTag { menu.removeItem(item) }
        if expanded == id { expanded = nil; return }
        expanded = id
        guard let at = menu.items.firstIndex(where: { $0.view is PhoneMenuRow && ($0.representedObject as? UUID) == id }) else { return }
        for (n, item) in optionItems(id).enumerated() { menu.insertItem(item, at: at + 1 + n) }
    }

    /// A copy's options as rows of the list: indented under it, each with its symbol.
    func optionItems(_ id: UUID) -> [NSMenuItem] {
        let m = NSMenu(title: "")
        actions(m, id)
        let items = m.items
        m.removeAllItems()
        let symbols: [Selector: String] = [#selector(open(_:)): "arrow.up.forward.app", #selector(copy(_:)): "doc.on.doc",
                                           #selector(reveal(_:)): "folder"]
        for item in items {
            item.tag = Self.optionTag
            item.indentationLevel = 1
            item.image = item.action.flatMap { symbols[$0] }.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        }
        return items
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
                let row = self.filled?.items.first { $0.representedObject as? UUID == i.id }
                row?.image = image
                (row?.view as? PhoneMenuRow)?.image = image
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
        if !urls.isEmpty { add("Open", #selector(open(_:))) }
        if i.text != nil || !urls.isEmpty { add("Copy", #selector(copy(_:))) }
        if !urls.isEmpty { add("Show in Finder", #selector(reveal(_:))) }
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

    /// A row clicked (or chosen with Return): a file opens, a text is copied.
    private func choose(_ id: UUID) {
        guard let i = PhoneSync.shared.history.items.first(where: { $0.id == id }) else { return }
        if i.text != nil { PhoneSync.shared.copyAgain(i) } else { PhoneSync.shared.history.urls(i).forEach { NSWorkspace.shared.open($0) } }
    }
    @objc private func chosen(_ sender: NSMenuItem) { if let id = sender.representedObject as? UUID { choose(id) } }


    @objc private func open(_ sender: NSMenuItem) {
        guard let i = item(sender) else { return }
        PhoneSync.shared.history.urls(i).forEach { NSWorkspace.shared.open($0) }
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

/// The search field's place at the top of the iPhone list. It takes the list's full width (NSMenu widens a view that
/// resizes with its width; the old fixed 280 pt box left the field short of the rows' right edge), and draws a quiet
/// filled shape whose edges are the rows' highlight: 5 pt in on both sides, 6 pt corners, 28 pt tall like the rows'
/// pictures, in a row as tall as theirs. The field inside has no bezel: its grey line read as a form field dropped into
/// the menu (the user, 5 Dec 2026: "ugly"). System fills follow light, dark and Increase Contrast, which adds an outline.
final class SearchWell: NSView {
    static let height: CGFloat = 36, inset: CGFloat = 5, side: CGFloat = 28, radius: CGFloat = 6
    let field: NSSearchField
    private var observer: NSObjectProtocol?

    init(_ field: NSSearchField) {
        self.field = field
        super.init(frame: CGRect(x: 0, y: 0, width: 280, height: Self.height))
        autoresizingMask = [.width]
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none   // the caret shows where typing goes; a ring round a fill looked boxed in
        field.font = .menuFont(ofSize: 13)
        // Without a bezel the cell draws its magnifier and Clear button in solid black (lost in dark mode): the system's
        // greys instead, as a bezelled search field shows them.
        if let cell = field.cell as? NSSearchFieldCell {
            func symbol(_ name: String, _ color: NSColor, _ label: String?) -> NSImage? {
                NSImage(systemSymbolName: name, accessibilityDescription: label)?.withSymbolConfiguration(
                    NSImage.SymbolConfiguration(pointSize: 13, weight: .regular).applying(NSImage.SymbolConfiguration(paletteColors: [color])))
            }
            // The alternate images too: the cell shows those once there is text (and while Clear is pressed).
            for (button, name, color, pressed, label) in [(cell.searchButtonCell, "magnifyingglass", NSColor.secondaryLabelColor, NSColor.secondaryLabelColor, nil),
                                                          (cell.cancelButtonCell, "xmark.circle.fill", .tertiaryLabelColor, .secondaryLabelColor, "Clear")] {
                button?.image = symbol(name, color, label)
                button?.alternateImage = symbol(name, pressed, label)
            }
        }
        addSubview(field)
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.needsDisplay = true
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit { observer.map(NSWorkspace.shared.notificationCenter.removeObserver) }

    /// The filled shape, in the row: the rows' highlight's edges, centred top to bottom.
    var shape: CGRect {
        CGRect(x: Self.inset, y: ((bounds.height - Self.side) / 2).rounded(), width: bounds.width - 2 * Self.inset, height: Self.side)
    }

    override func layout() {
        super.layout()
        // The field at its own height, centred in the shape, so its text and magnifier sit on the shape's middle.
        let h = ceil(field.intrinsicContentSize.height), s = shape
        field.frame = CGRect(x: s.minX + 2, y: (s.midY - h / 2).rounded(), width: s.width - 4, height: h)
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: shape, xRadius: Self.radius, yRadius: Self.radius)
        if #available(macOS 14, *) { NSColor.tertiarySystemFill.setFill() } else { NSColor.quaternaryLabelColor.setFill() }
        path.fill()
        if NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast {
            let line = NSBezierPath(roundedRect: shape.insetBy(dx: 0.5, dy: 0.5), xRadius: Self.radius - 0.5, yRadius: Self.radius - 0.5)
            line.lineWidth = 1
            NSColor.separatorColor.setStroke()
            line.stroke()
        }
    }
}
