import AppKit
import UniformTypeIdentifiers

// How YummyOrange notices a screenshot nobody copied: the file macOS saves (ScreenshotFolderWatcher).
//
// Measured on macOS 27.2 (windows, processes and the folder sampled every 20 ms):
//   macOS's floating preview off   the file is saved 0.05 s after the shot (⌘⇧4, let go; ⌘⇧3 as soon as it is taken).
//   … on                           macOS keeps the screenshot in memory and saves it when the preview goes, 5.5 s later.
// So only one of the two shows a screenshot: the Clothesline (macOS's preview is turned off and the card flies up at
// once) or macOS's preview (and the file goes on the line quietly when it is saved). MacScreenshotPreview does that.
//
//   Control   never a file: the clipboard changes 0.05 s after the shot. `screencapture`, which SystemUIServer starts for
//             every screenshot shortcut (through ⌘⇧4's selection; 0.1 s for ⌘⇧3), is still running, or just gone.

// MARK: - macOS's settings

enum ScreenshotPreferences {
    private static let domain = "com.apple.screencapture" as CFString
    private static let thumbnail = "show-thumbnail" as CFString

    private static func value(_ key: String) -> Any? {
        CFPreferencesAppSynchronize(domain)
        return CFPreferencesCopyAppValue(key as CFString, domain)
    }

    /// The folder macOS saves screenshots to: the one set in the Screenshot app's Options, else the Desktop.
    static func folder() -> URL {
        let desktop = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
        guard let raw = value("location") as? String, !raw.isEmpty else { return desktop }
        let url = URL(fileURLWithPath: (raw as NSString).expandingTildeInPath, isDirectory: true)
        // A folder that is gone: macOS saves to the Desktop.
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && isFolder.boolValue ? url : desktop
    }

    /// Show Floating Thumbnail in the Screenshot app's Options; nil: never set (macOS shows it).
    static func showsThumbnail() -> Bool? { value("show-thumbnail") as? Bool }

    static func setShowsThumbnail(_ on: Bool?) {
        CFPreferencesSetAppValue(thumbnail, on.map { $0 as CFBoolean }, domain)
        CFPreferencesAppSynchronize(domain)
    }
}

/// What shows a screenshot as it is taken: one or the other, never both.
enum ScreenshotPreview: String, CaseIterable, Identifiable {
    /// The Clothesline drops and the screenshot flies up to it; macOS's preview is off. The default.
    case clothesline
    /// macOS's floating preview, in the corner. The screenshot is put on the line quietly when macOS saves it.
    case macOS = "macos"

    var id: String { rawValue }

    /// The menu item and pop-up title.
    var title: String {
        switch self {
        case .clothesline: return "Clothesline"
        case .macOS: return "macOS Screenshot Preview"
        }
    }

    var detail: String {
        switch self {
        case .clothesline: return "The Clothesline drops with each screenshot. macOS’s own preview is off."
        case .macOS: return "macOS shows its preview in the corner. Screenshots still go on the Clothesline, without dropping it."
        }
    }
}

/// Turns macOS's floating preview off while the Clothesline shows screenshots, and gives it back the way it was when it
/// doesn't: another choice, Hang screenshots off, files shown elsewhere, or YummyOrange quitting. Someone who turns it
/// on again in the Screenshot app's Options has chosen it: the choice here follows. Main thread.
final class MacScreenshotPreview {
    static let shared = MacScreenshotPreview()

    var read: () -> Bool? = { ScreenshotPreferences.showsThumbnail() }
    var write: (Bool?) -> Void = { ScreenshotPreferences.setShowsThumbnail($0) }
    /// Screenshots hang on the Clothesline: the person wants them to, and the folder they are saved to isn't refused
    /// (nothing would show them then).
    var isActive: () -> Bool = {
        Settings.resultsDestination == .clothesline && Settings.hangScreenshots && Settings.screenshotFolderRefused == nil
    }
    private var observers: [NSObjectProtocol] = []
    /// Only a running app changes macOS's setting (not the command line, snapshots or self-tests' Settings windows).
    private var isFollowing: Bool { !observers.isEmpty }

    /// For as long as the app runs (launch).
    func start() {
        guard observers.isEmpty else { return }
        let nc = NotificationCenter.default
        observers = [
            nc.addObserver(forName: Settings.didChange, object: nil, queue: .main) { [weak self] _ in self?.update() },
            nc.addObserver(forName: ClotheslineScreenshots.accessDidChange, object: nil, queue: .main) { [weak self] _ in self?.update() },
            nc.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
                self?.giveBack()
            },
        ]
        update()
    }

    /// Stops following Settings (tests).
    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    /// Brings macOS's preview in line with the choice.
    func update() {
        guard isFollowing else { return }
        followMacOS()
        if isActive() && Settings.screenshotPreview == .clothesline {
            let value = read()
            if Settings.macPreviewWas == nil { Settings.macPreviewWas = value.map { $0 ? "on" : "off" } ?? "unset" }
            if value ?? true { write(false) }
        } else {
            giveBack()
        }
    }

    /// Off while the Clothesline shows screenshots, and on now: the person did that (⌘⇧5 › Options › Show Floating
    /// Thumbnail).
    func followMacOS() {
        guard isFollowing, Settings.macPreviewWas != nil, read() ?? true else { return }
        Settings.macPreviewWas = nil
        if Settings.screenshotPreview == .clothesline { Settings.screenshotPreview = .macOS }
    }

    /// The person chose one, in the menu or Settings. macOS's is turned on even if it was off before YummyOrange.
    func choose(_ preview: ScreenshotPreview) {
        if Settings.screenshotPreview != preview { Settings.screenshotPreview = preview }
        if !Settings.hangScreenshots { Settings.hangScreenshots = true }
        update()
        if isFollowing, preview == .macOS, isActive(), !(read() ?? true) { write(true) }
    }

    /// Back the way it was, if YummyOrange turned it off.
    func giveBack() {
        guard isFollowing, let was = Settings.macPreviewWas else { return }
        Settings.macPreviewWas = nil
        // Turned on by the person meanwhile, or off before: theirs.
        if was != "off", read() == false { write(was == "unset" ? nil : true) }
    }
}

// MARK: - The saved file

/// Watches the folder macOS saves screenshots to and reports each new screenshot in it once it is whole. A screenshot is
/// a picture with macOS's screen-capture mark that was made just now: an older one that is renamed, edited, tagged or
/// synced is not reported, and neither is a screen recording.
///
/// The kernel tells when something directly in the folder changes (nothing is polled). Not file-system events: those
/// cover everything below, and a Desktop can hold millions of files.
final class ScreenshotFolderWatcher {
    let folder: URL
    var onFile: ((URL) -> Void)?
    /// The folder could be read, or not (the person refused the Desktop, or it is gone).
    var onReadable: ((Bool) -> Void)?
    /// A file made longer ago than this when it is noticed is not a new screenshot.
    static let fresh = 8.0
    var now: () -> Date = Date.init
    /// Screenshots made before this are not new.
    let since: Date
    private var source: DispatchSourceFileSystemObject?
    private var stopped = false
    private var scanQueued = false
    private let queue = DispatchQueue(label: "DropWheel.ScreenshotFolder", qos: .userInitiated)

    init(folder: URL, since: Date = Date()) {
        self.folder = folder
        self.since = since
    }
    deinit { source?.cancel() }

    var isWatching: Bool { source != nil }

    /// Starts watching. Opening the Desktop the first time is when macOS asks for it, so this waits for a screenshot
    /// unless it was read before.
    func start() {
        guard source == nil, !stopped else { return }
        let path = folder.path
        queue.async { [weak self] in
            let fd = open(path, O_EVTONLY)
            DispatchQueue.main.async {
                guard let self, !self.stopped, self.source == nil, fd >= 0 else {
                    if fd >= 0 { close(fd) }
                    return
                }
                let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .delete, .rename, .revoke], queue: .main)
                s.setEventHandler { [weak self] in
                    guard let self else { return }
                    // The folder itself went (or its disk): it is opened again with the next screenshot.
                    if !s.data.isDisjoint(with: [.delete, .rename, .revoke]) { self.source?.cancel(); self.source = nil }
                    self.scanSoon()
                }
                s.setCancelHandler { close(fd) }
                self.source = s
                s.resume()
                // One saved before it opened.
                self.scan()
            }
        }
    }

    func stop() {
        stopped = true
        source?.cancel()
        source = nil
    }

    /// Several changes at once are one look.
    private func scanSoon() {
        guard !scanQueued else { return }
        scanQueued = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            guard let self else { return }
            self.scanQueued = false
            self.scan()
        }
    }

    /// Looks through the folder for new screenshots, off the main thread.
    func scan(within seconds: Double = fresh, then done: (() -> Void)? = nil) {
        let folder = self.folder, since = self.since, at = now()
        queue.async { [weak self] in
            let all = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                                                   options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants])
            let found = (all ?? []).filter { Self.isNewScreenshot($0, since: since, now: at, within: seconds) }
            DispatchQueue.main.async {
                if let self, !self.stopped {
                    self.onReadable?(all != nil)
                    found.sorted { $0.lastPathComponent < $1.lastPathComponent }.forEach { self.onFile?($0) }
                }
                done?()
            }
        }
    }

    /// A picture macOS marked as a screen capture, made after `since` and at most `within` seconds ago.
    static func isNewScreenshot(_ url: URL, since: Date, now: Date, within: Double) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()),
              type.conforms(to: .image) || type.conforms(to: .pdf) else { return false }
        var st = Darwin.stat()
        guard lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG, st.st_size > 0 else { return false }
        let made = Double(st.st_birthtimespec.tv_sec) + Double(st.st_birthtimespec.tv_nsec) / 1e9
        guard made >= since.timeIntervalSince1970, now.timeIntervalSince1970 - made <= within else { return false }
        return ScreenshotMetadata.isMarked(url)
    }
}

// MARK: - The moment of the shot

enum ScreenshotProcess {
    static let parentName = "SystemUIServer", parentID = "com.apple.systemuiserver"

    /// The `screencapture` processes that run for a screenshot shortcut: those SystemUIServer started (a script's own
    /// doesn't count; one stays for as long as ⌘⇧5 records). About 0.1 ms.
    static func captures() -> Set<pid_t> {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(getuid())]
        let stride = MemoryLayout<kinfo_proc>.stride
        var size = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        var list = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 16)
        size = list.count * stride
        guard sysctl(&mib, 4, &list, &size, nil, 0) == 0 else { return [] }
        func name(_ p: kinfo_proc) -> String {
            var comm = p.kp_proc.p_comm
            return withUnsafeBytes(of: &comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
        let running = list.prefix(size / stride)
        // ("s" first: names are made for few of them.)
        let found = running.filter { $0.kp_proc.p_comm.0 == 0x73 && name($0) == "screencapture" }
        guard !found.isEmpty else { return [] }
        return Set(found.filter { c in
            running.first { $0.kp_proc.p_pid == c.kp_eproc.e_ppid }.map { name($0) == parentName } ?? false
        }.map(\.kp_proc.p_pid))
    }
}

/// Says when SystemUIServer starts a process (each screenshot shortcut starts one): the kernel tells, nothing is polled.
final class ScreenshotProcessWatch {
    var onStart: (() -> Void)?
    private var source: DispatchSourceProcess?
    private var stopped = true
    var isWatching: Bool { source != nil }

    func start() {
        stopped = false
        arm()
    }

    func stop() {
        stopped = true
        source?.cancel()
        source = nil
    }

    private func arm() {
        guard !stopped, source == nil else { return }
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: ScreenshotProcess.parentID).first?.processIdentifier,
              pid > 0 else { return }
        let s = DispatchSource.makeProcessSource(identifier: pid, eventMask: [.fork, .exit], queue: .main)
        s.setEventHandler { [weak self] in
            guard let self else { return }
            if s.data.contains(.exit) {
                // macOS starts it again.
                self.source?.cancel()
                self.source = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.arm() }
            } else {
                self.onStart?()
            }
        }
        source = s
        s.resume()
    }
}
