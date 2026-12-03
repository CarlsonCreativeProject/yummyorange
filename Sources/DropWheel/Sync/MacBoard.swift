#if os(macOS)
import AppKit
import UniformTypeIdentifiers

/// The Mac's clipboard, as Sync reads and fills it. Files copied in Finder go as files (a folder as a zip file);
/// what YummyOrange puts here from the iPhone is for this Mac only, so Universal Clipboard doesn't send it back.
final class MacBoard: Board {
    let pb: NSPasteboard
    init(_ pb: NSPasteboard) { self.pb = pb }
    var count: Int { pb.changeCount }
    var any: Bool { !(pb.types ?? []).isEmpty }
    var remote: Bool { (pb.types ?? []).contains(.init("com.apple.is-remote-clipboard")) }
    var shape: String { "\(pb.changeCount) " + (pb.pasteboardItems ?? []).map { $0.types.map(\.rawValue).joined(separator: ",") }.joined(separator: "|") }
    private(set) var skipped: [(name: String, why: String)] = []
    /// Where its notes go (Sync.say).
    var log: (String) -> Void = { _ in }
    func read(_ done: @escaping ([Piece]?) -> Void) {
        skipped = []
        let items = pb.pasteboardItems ?? [], types = (pb.types ?? []) + items.flatMap(\.types)
        let marks = Set(types.map(\.rawValue)).intersection(ClipPicker.secret)
        guard marks.isEmpty else { log("marked \(marks.sorted())"); return done([]) }
        // Cleared but not filled yet: give the app that is copying a moment.
        if types.isEmpty { return DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { (self.pb.types ?? []).isEmpty ? done(nil) : self.read(done) } }
        let every = (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? [], urls = every.prefix(ClipPicker.most)
        if !urls.isEmpty {
            return DispatchQueue.global(qos: .userInitiated).async {
                var out: [Piece] = [], room = Near.limit, left: [(name: String, why: String)] = []
                for u in urls { if let p = Self.file(u, out.count, room) { out.append(p); room -= p.data.count } else { left.append((u.lastPathComponent, Self.why(u, room))) } }
                if every.count > urls.count { left.append(("\(every.count - urls.count) more files", "More than \(ClipPicker.most) at once")) }
                DispatchQueue.main.async { self.skipped = left; done(out.isEmpty ? nil : out) }
            }
        }
        let out = items.prefix(ClipPicker.most).enumerated().flatMap { i, it in
            ClipPicker.pick(i, it.types.map(\.rawValue), text: { it.string(forType: .string) }, picture: {
                for t in ClipPicker.pictures { if let d = it.data(forType: .init(t)), !d.isEmpty { return (t, d) } }
                return it.data(forType: .tiff).flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }.map { ("public.png", $0) }
            }, data: { it.data(forType: .init($0)) })
        }
        done(out.isEmpty ? nil : out)
    }
    /// Why a file was left out: it doesn't fit what one copy may carry, or it couldn't be read (permissions, or an iCloud Drive file not downloaded).
    private static func why(_ u: URL, _ room: Int) -> String {
        let v = try? u.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
        return v?.isDirectory == true || (v?.fileSize ?? 0) >= room ? "Not sent: over the 1 GB a copy can carry" : "Not sent: couldn’t be read"
    }
    /// A file, or a folder packed into a zip file.
    private static func file(_ u: URL, _ item: Int, _ room: Int) -> Piece? {
        let v = try? u.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isPackageKey, .fileSizeKey])
        if v?.isRegularFile == true { return (v?.fileSize ?? .max) < room ? (try? Data(contentsOf: u)).map { Piece(item: item, type: (UTType(filenameExtension: u.pathExtension) ?? .data).identifier, name: u.lastPathComponent, data: $0) } : nil }
        guard v?.isDirectory == true else { return nil }
        var total = 0
        for case let f as URL in FileManager.default.enumerator(at: u, includingPropertiesForKeys: [.fileSizeKey]) ?? .init() { total += (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0; if total >= room { return nil } }
        var d: Data?, e: NSError?
        NSFileCoordinator().coordinate(readingItemAt: u, options: .forUploading, error: &e) { d = try? Data(contentsOf: $0) }
        return d.map { Piece(item: item, type: "public.zip-archive", name: u.lastPathComponent + ".zip", data: $0) }
    }
    private func split(_ c: Copy, _ d: Data) -> [[Piece]] { var out: [[Piece]] = []; for p in c.pieces(d) ?? [] { if let l = out.last?.first, l.item == p.item { out[out.count - 1].append(p) } else { out.append([p]) } }; return out }
    /// For this Mac only, so Apple's Universal Clipboard doesn't send it back.
    func write(_ c: Copy, _ d: Data, _ file: URL) -> Bool {
        let groups = split(c, d); guard !groups.isEmpty else { return false }
        var taken: Set<String> = [], all: [NSPasteboardItem] = []
        for g in groups {
            let it = NSPasteboardItem(), p = g[0]; all.append(it)
            if p.ut.conforms(to: .text), p.name == nil { for q in g { if q.type == ClipPicker.plain || q.ut.conforms(to: .plainText) { it.setString(String(decoding: q.data, as: UTF8.self), forType: .string) } else { it.setData(q.data, forType: .init(q.type)) } }; continue }
            let picture = p.ut.conforms(to: .image)
            if picture { it.setData(p.data, forType: .init(p.type)); if p.data.count < 20 << 20, groups.count == 1, let t = NSImage(data: p.data)?.tiffRepresentation { it.setData(t, forType: .tiff) } }
            guard !picture || p.name != nil || groups.count > 1 else { continue }
            var u = file
            if c.parts != nil {
                var n = ((p.name ?? "") as NSString).lastPathComponent; if n.isEmpty || n == "." || n == ".." || n == "/" { n = "\(Copy.kind(p.ut)) \(p.item + 1).\(p.ut.preferredFilenameExtension ?? "data")" }
                let dir = taken.insert(n).inserted ? file.deletingLastPathComponent() : file.deletingLastPathComponent().appendingPathComponent("\(p.item)")
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); u = dir.appendingPathComponent(n)
                guard (try? p.data.write(to: u)) != nil else { return false }
            }
            it.setString(u.absoluteString, forType: .fileURL)
        }
        pb.prepareForNewContents(with: .currentHostOnly)
        return pb.writeObjects(all)
    }
    func holds(_ c: Copy, _ d: Data) -> Bool {
        let items = pb.pasteboardItems ?? [], groups = split(c, d); guard items.count == groups.count else { return false }
        return zip(items, groups).allSatisfy { it, g in
            g.allSatisfy { p in
                if p.ut.conforms(to: .plainText), p.name == nil { return it.string(forType: .string).map { Data($0.utf8) == p.data } ?? false }
                if let s = it.string(forType: .fileURL), let u = URL(string: s) { return (try? Data(contentsOf: u)) == p.data && (p.name == nil || u.lastPathComponent == p.name) }
                return it.data(forType: .init(p.type)) == p.data
            }
        }
    }
}
#endif
