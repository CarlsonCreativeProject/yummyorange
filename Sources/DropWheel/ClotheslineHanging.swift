import AppKit

/// When the Clothesline hangs (Show Clothesline in the menu-bar menu): one of the two.
enum ClotheslineHanging: String, CaseIterable {
    /// On screen all the time, empty or not (not over full-screen apps).
    case always
    /// Away in the notch; the pointer resting there, or a new file, brings it out for a moment.
    case hover

    var title: String {
        switch self {
        case .always: return "Keep Always Hanging"
        case .hover: return ResultsDestination.hasNotch() ? "Hang on Notch Hover" : "Hang on Menu Bar Hover"
        }
    }

    var detail: String {
        switch self {
        case .always: return "The Clothesline stays on screen, except over full-screen apps."
        case .hover:
            return ResultsDestination.hasNotch()
                ? "The Clothesline comes out for new files, and while the pointer rests on the notch."
                : "The Clothesline comes out for new files, and while the pointer rests on the middle of the menu bar."
        }
    }
}

/// The menu bar's Show Clothesline submenu: the two ways it can hang, with a checkmark on the current one, and Show Now.
/// The two are dimmed while Show Files In isn't Clothesline (there is no line then).
final class ClotheslineMenu: NSObject, NSMenuDelegate, NSMenuItemValidation {
    /// Menu items hold their target weakly, so the target lives here for good.
    static let shared = ClotheslineMenu()
    static let showNow = "Show Now"

    func makeItem() -> NSMenuItem {
        let item = NSMenuItem(title: ClotheslineMenuTarget.title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: ClotheslineMenuTarget.title)
        for choice in ClotheslineHanging.allCases {
            let entry = NSMenuItem(title: choice.title, action: #selector(choose(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = choice.rawValue
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        let now = NSMenuItem(title: Self.showNow, action: #selector(ClotheslineMenuTarget.showLine), keyEquivalent: "")
        now.target = ClotheslineMenuTarget.shared
        now.toolTip = "Drops the Clothesline with the files on it."
        menu.addItem(now)
        menu.delegate = self
        item.submenu = menu
        update(menu)
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) { update(menu) }

    private var isAvailable: Bool { Settings.resultsDestination == .clothesline }

    /// Checks the current choice and unchecks the other; the words follow the displays (a notch or none). Only what
    /// changed is set: this runs as the submenu opens.
    func update(_ menu: NSMenu) {
        let current = isAvailable ? Settings.clotheslineHanging : nil
        for entry in menu.items {
            guard let choice = (entry.representedObject as? String).flatMap(ClotheslineHanging.init(rawValue:)) else { continue }
            let state: NSControl.StateValue = choice == current ? .on : .off
            if entry.state != state { entry.state = state }
            let title = choice.title, tip = isAvailable ? choice.detail : ScreenshotsMenu.elsewhere
            if entry.title != title { entry.title = title }
            if entry.toolTip != tip { entry.toolTip = tip }
        }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool { isAvailable }

    @objc func choose(_ sender: NSMenuItem) {
        guard isAvailable, let choice = (sender.representedObject as? String).flatMap(ClotheslineHanging.init(rawValue:)) else { return }
        Settings.clotheslineHanging = choice
        sender.menu.map(update)
    }
}

/// macOS 27's own window in the notch (the black pill, wider while it shows something): it takes the mouse before every
/// other window there, whatever their level.
enum SystemNotch {
    static let owner = "com.apple.MenuBarAgent"

    /// Whether it is under `p` (global screen coordinates), live. A drag's picture lies over it.
    static func isAt(_ p: CGPoint) -> Bool {
        var below = 0
        for _ in 0..<3 {
            let number = NSWindow.windowNumber(at: p, belowWindowWithWindowNumber: below)
            guard number > 0, let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(number)) as? [[String: Any]],
                  let window = list.first else { return false }
            if let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
               NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == owner { return true }
            guard let layer = (window[kCGWindowLayer as String] as? NSNumber)?.intValue,
                  layer >= Int(CGWindowLevelForKey(.draggingWindow)) else { return false }
            below = number
        }
        return false
    }
}

/// Whether a full-screen app has a display: a line that always hangs goes away for it (a film, a presentation).
enum FullScreenApp {
    /// Live, for the line's display.
    static func isOn(_ screen: NSScreen?) -> Bool {
        guard let screen, let main = NSScreen.screens.first?.frame,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return false }
        // Window bounds have their origin at the top left of the main display.
        let f = screen.frame
        let display = CGRect(x: f.minX, y: main.maxY - f.maxY, width: f.width, height: f.height)
        return covers(display, windows: windows, front: NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }

    /// A full-screen Space has no desktop: neither Finder's desktop window nor the Dock's is in it (unless the Dock was
    /// called up there; macOS 27 then still has its full-screen backdrop, just over the wallpaper), and a window runs from
    /// the menu bar to the bottom edge (a maximised one does too while the Dock is hidden, over a desktop). Without a Space of its own (a game), the app in front fills the whole display.
    static func covers(_ display: CGRect, windows: [[String: Any]], front: pid_t?) -> Bool {
        let icons = Int(CGWindowLevelForKey(.desktopIconWindow)), dock = Int(CGWindowLevelForKey(.dockWindow))
        let backdropLayer = Int(CGWindowLevelForKey(.desktopWindow)) + 1
        var desktop = false, backdrop = false, tall = false
        for window in windows {
            guard let layer = (window[kCGWindowLayer as String] as? NSNumber)?.intValue,
                  let raw = window[kCGWindowBounds as String], CFGetTypeID(raw as CFTypeRef) == CFDictionaryGetTypeID(),
                  let bounds = CGRect(dictionaryRepresentation: raw as! CFDictionary) else { continue }
            let on = bounds.intersection(display)
            guard !on.isNull, on.width > 1, on.height > 1 else { continue }
            if layer == dock || (icons...icons + 1).contains(layer) { desktop = true }
            if layer == backdropLayer { backdrop = true }
            guard layer == 0 else { continue }
            if abs(bounds.maxY - display.maxY) <= 1, bounds.minY - display.minY <= 60 { tall = true }
            if let front, (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == front,
               abs(bounds.minX - display.minX) <= 1, abs(bounds.minY - display.minY) <= 1,
               abs(bounds.width - display.width) <= 1, abs(bounds.height - display.height) <= 1 { return true }
        }
        return tall && (backdrop || !desktop)
    }
}
