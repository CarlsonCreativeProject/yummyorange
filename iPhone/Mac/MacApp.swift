import AppKit
import CloudKit
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

/// The Mac side for testing the iPhone app before YummyOrange itself has it (App Review uses this). Same sync, same pairing.
/// Quiet launch options for local tests only: -board <name> (a private clipboard), -suite <name>, -noCloud YES, -noBluetooth YES, -headless YES.
let args = UserDefaults.standard
let me = "Mac"
let store = args.string(forKey: "suite").flatMap { UserDefaults(suiteName: $0) } ?? .standard
let home = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(args.string(forKey: "suite") ?? "com.yummyorange.mactest")
let sync: Sync = {
    Pairing.store = store; Pairing.useCloud = !args.bool(forKey: "noCloud")
    let n = MacNear(); n.name = Pairing.tag; n.useBluetooth = !args.bool(forKey: "noBluetooth")
    let c = args.bool(forKey: "noCloud") ? nil : Cloud(Pairing.container, zone: Pairing.zone, defaults: store)
    let b = MacBoard(args.string(forKey: "board").map { NSPasteboard(name: .init($0)) } ?? .general)
    let s = Sync(me: me, board: b, near: n, cloud: c, defaults: store, folder: home.appendingPathComponent("Copies"))
    b.log = { [weak s] in s?.say($0) }; return s
}()

@main enum Main {
    static func main() {
        _ = sync     // first: it reads the launch options (no iCloud in a local test build)
        Pairing.settle(log: { sync.say($0) })
        NotificationCenter.default.addObserver(forName: Pairing.changed, object: nil, queue: .main) { _ in
            (sync.near as? MacNear)?.name = Pairing.tag; if sync.on { sync.on = false; sync.on = true }
        }
        guard args.bool(forKey: "headless") else { return ClipApp.main() }
        precondition(args.string(forKey: "board") != nil, "tests never use the real clipboard")
        // Starts the way the app does (resume: the launch look at the clipboard included), so tests see what a person's Mac does.
        NSApplication.shared.setActivationPolicy(.prohibited); if sync.on { sync.resume() } else { sync.on = true }
        NSApplication.shared.run()
    }
}
struct ClipApp: App {
    @StateObject private var s = sync
    @NSApplicationDelegateAdaptor(Keeper.self) var keeper
    var body: some Scene {
        Window("YummyOrange Sync Test", id: "main") { MacScreen(sync: s) }.defaultSize(width: 440, height: 640)
    }
}
final class Keeper: NSObject, NSApplicationDelegate {
    private var awake: NSObjectProtocol?
    func applicationDidFinishLaunching(_ n: Notification) {
        awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Syncs the clipboard"); sync.resume()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in sync.cloud?.nudge() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { false }
}
struct MacScreen: View {
    @ObservedObject var sync: Sync
    @Environment(\.accessibilityReduceMotion) private var calm
    /// The copy in Quick Look, and the files it is (the arrows step through three photos).
    @State private var looking: URL?
    @State private var files: [URL] = []
    /// A text copy being read: its words in a window of their own, never a file.
    @State private var reading: Reading?
    struct Reading: Identifiable { let id: UUID, text: String, row: Row }
    /// The words of a text copy (one thing, plain text), or nil for photos, videos, files and several things at once.
    private func words(_ r: Row) -> String? {
        guard r.copy.items == 1, ["Text", "Link"].contains(r.copy.kind),
              let d = try? Data(contentsOf: sync.file(r.copy), options: .alwaysMapped), let ps = r.copy.pieces(d),
              let t = ps.first(where: { $0.name == nil && $0.ut.conforms(to: .plainText) }) else { return nil }
        return String(decoding: t.data, as: UTF8.self)
    }
    private func read(_ r: Row) { if let w = words(r) { reading = Reading(id: r.id, text: w, row: r) } else { look(r) } }
    /// The files of a copy, cut out of its block if it holds several things: off the main thread, a big video can take a moment.
    private func withFiles(_ r: Row, _ then: @escaping ([URL]) -> Void) {
        let c = r.copy, s = sync
        Task.detached(priority: .userInitiated) { let u = s.openable(c); await MainActor.run { if u.isEmpty { s.say("open: \(c.id.short) has no file here") } else { then(u) } } }
    }
    private func look(_ r: Row) { withFiles(r) { u in files = u; looking = u[0] } }
    private func open(_ r: Row) { withFiles(r) { u in u.forEach { NSWorkspace.shared.open($0) } } }
    private func reveal(_ r: Row) { withFiles(r) { NSWorkspace.shared.activateFileViewerSelecting($0) } }
    /// Into Downloads, under a name not already taken there, then shown in Finder.
    private func save(_ r: Row) {
        withFiles(r) { u in
            let fm = FileManager.default, down = fm.urls(for: .downloadsDirectory, in: .userDomainMask)[0]; var saved: [URL] = []
            for f in u {
                var d = down.appendingPathComponent(f.lastPathComponent), n = 2
                while fm.fileExists(atPath: d.path) { d = down.appendingPathComponent("\(f.deletingPathExtension().lastPathComponent) \(n)").appendingPathExtension(f.pathExtension); n += 1 }
                if (try? fm.copyItem(at: f, to: d)) != nil { saved.append(d) }
            }
            if !saved.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(saved) }
        }
    }
    /// The share menu (AirDrop, Messages, Mail, Photos, Notes), under the pointer.
    private func share(_ r: Row) {
        withFiles(r) { u in
            guard let w = NSApp.keyWindow, let v = w.contentView else { return }
            let p = v.convert(w.mouseLocationOutsideOfEventStream, from: nil)
            NSSharingServicePicker(items: u).show(relativeTo: NSRect(origin: p, size: CGSize(width: 1, height: 1)), of: v, preferredEdge: .minY)
        }
    }
    /// Dragged out to Finder, Mail, Messages or any app: the file itself (several things: their folder). Cut out right here if it has to be.
    private func drag(_ r: Row) -> NSItemProvider {
        if let w = words(r) { return NSItemProvider(object: w as NSString) }
        let u = sync.openable(r.copy)
        guard let f = u.first else { return NSItemProvider() }
        return NSItemProvider(contentsOf: u.count == 1 ? f : f.deletingLastPathComponent()) ?? NSItemProvider()
    }
    var body: some View {
        Form {
            Section { Toggle("Sync Clipboard", isOn: $sync.on) }
            LinkSection(sync: sync, bluetooth: sync.ways.contains(.bluetooth) ? "Connected" : sync.on ? "Looking" : "Off")
            Section {
                if sync.rows.isEmpty { Text(sync.on ? "Copy something on either device." : "Turn on sync to start.").foregroundStyle(.secondary) }
                ForEach(sync.rows) { r in
                    Group {
                        if sync.kept(r.copy) {
                            // Click: a text shows its words; anything else opens in Quick Look (videos play, photos and documents show).
                            // Right-click: everything else. Drag: the text itself, or the file.
                            let text = ["Text", "Link"].contains(r.copy.kind) && r.copy.items == 1
                            RowView(row: r, me: sync.me).contentShape(Rectangle())
                                .onTapGesture { read(r) }
                                .onDrag { drag(r) }
                                .help(text ? "Click to read it, drag it out, or right-click for more" : "Click to look at it, drag it out, or right-click for more")
                                .contextMenu {
                                    if text {
                                        Button("Show Text") { read(r) }
                                        Button("Copy Again") { sync.again(r) }
                                    } else {
                                        Button("Quick Look") { look(r) }
                                        Button("Open") { open(r) }
                                        Button("Show in Finder") { reveal(r) }
                                        Divider()
                                        Button("Copy Again") { sync.again(r) }
                                        Button("Save to Downloads") { save(r) }
                                        Button("Share…") { share(r) }
                                    }
                                }
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAction { read(r) }
                                .accessibilityAction(named: "Open") { open(r) }
                                .accessibilityAction(named: "Show in Finder") { reveal(r) }
                                .accessibilityAction(named: "Copy Again") { sync.again(r) }
                        } else { RowView(row: r, me: sync.me) }
                    }
                    .transition(calm ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            } header: { Text("Recent") } footer: {
                if let r = sync.rows.first, r.end == .waiting, r.copy.origin == sync.me { Text("The iPhone has it. It goes on the iPhone’s clipboard when YummyOrange is open there, or its small window is showing.") }
            }
        }
        .formStyle(.grouped).frame(minWidth: 320, minHeight: 320)
        .quickLookPreview($looking, in: files)
        .sheet(item: $reading) { t in
            VStack(alignment: .leading, spacing: 12) {
                ScrollView { Text(t.text).font(.body).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(4) }
                HStack {
                    Text("From \(t.row.copy.origin) · \(t.row.copy.date.formatted(date: .abbreviated, time: .shortened))").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Button("Copy Again") { sync.again(t.row); reading = nil }
                    Button("Done") { reading = nil }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(20).frame(minWidth: 460, idealWidth: 520, minHeight: 280, idealHeight: 380)
        }
    }
}
