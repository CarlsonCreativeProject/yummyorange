#if DEBUG
// Self-tests: built into debug builds only (Tests/test.sh); the shipped app leaves them out.
import AppKit
import CoreText
import PDFKit

/// Tables for the Edit PDF tests, made like a customer's invoice: ruled cells, numbers set to the right with a space
/// between thousands, Cyrillic beside them, an embedded Arial subset, and values placed in several pieces.
enum PDFEditTables {
    static let size: CGFloat = 10.5
    /// Column borders, left to right, and row borders, top to bottom.
    static let xs: [CGFloat] = [40, 75, 215, 275, 365, 455, 555]
    static let ys: [CGFloat] = [720, 700, 676, 652, 628]
    /// The space between a cell's border and its text.
    static let pad: CGFloat = 3

    static func width(_ t: String, _ f: CTFont) -> CGFloat {
        var chars = Array(t.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: chars.count)
        CTFontGetGlyphsForCharacters(f, &chars, &glyphs, chars.count)
        return CGFloat(CTFontGetAdvancesForGlyphs(f, .horizontal, glyphs, nil, glyphs.count))
    }

    /// Text drawn piece by piece, each piece placed on its own (its own Tm), from `x` on.
    static func draw(_ pieces: [String], x: CGFloat, y: CGFloat, font: CTFont, in ctx: CGContext) {
        var at = x
        for p in pieces {
            var chars = Array(p.utf16)
            var glyphs = [CGGlyph](repeating: 0, count: chars.count)
            CTFontGetGlyphsForCharacters(font, &chars, &glyphs, chars.count)
            var positions: [CGPoint] = []
            for g in glyphs {
                positions.append(CGPoint(x: at, y: y))
                at += CGFloat(CTFontGetAdvancesForGlyphs(font, .horizontal, [g], nil, 1))
            }
            CTFontDrawGlyphs(font, glyphs, positions, glyphs.count, ctx)
        }
    }

    enum Align { case left, centre, right }

    /// A Quartz PDF with an embedded Arial subset.
    static func quartz(_ value: [String] = ["8 632.", "79"]) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let ctx = CGContext(consumer: CGDataConsumer(data: data as CFMutableData)!, mediaBox: &box, nil)!
        ctx.beginPDFPage(nil)
        let font = CTFontCreateWithName("ArialMT" as CFString, size, nil)
        ctx.setLineWidth(0.75)
        for x in xs { ctx.move(to: CGPoint(x: x, y: ys.last!)); ctx.addLine(to: CGPoint(x: x, y: ys.first!)); ctx.strokePath() }
        for y in ys { ctx.move(to: CGPoint(x: xs.first!, y: y)); ctx.addLine(to: CGPoint(x: xs.last!, y: y)); ctx.strokePath() }
        func cell(_ row: Int, _ col: Int, _ pieces: [String], _ align: Align) {
            let w = width(pieces.joined(), font)
            let l = xs[col], r = xs[col + 1]
            let x: CGFloat
            switch align { case .left: x = l + pad; case .centre: x = (l + r - w) / 2; case .right: x = r - pad - w }
            draw(pieces, x: x, y: ys[row + 1] + 8, font: font, in: ctx)
        }
        for c in 0..<6 { cell(0, c, ["\(c + 1)"], .centre) }
        cell(1, 0, ["1"], .centre); cell(1, 1, ["Поставка", " оборудования"], .left); cell(1, 2, ["шт."], .centre)
        cell(1, 3, ["8 632.", "79"], .right); cell(1, 4, value, .right); cell(1, 5, ["Без НДС"], .left)
        cell(2, 0, ["2"], .centre); cell(2, 1, ["Монтаж"], .left); cell(2, 2, ["усл."], .centre)
        cell(2, 3, ["512.00"], .right); cell(2, 4, ["1 024.", "00"], .right); cell(2, 5, ["Без НДС"], .left)
        // A line of several pieces, set left, and a centred title.
        draw(["Всего: ", "9 656.", "79", " руб."], x: 40, y: 600, font: font, in: ctx)
        let title = CTFontCreateWithName("ArialMT" as CFString, 14, nil)
        draw(["Ведомость", " № 7"], x: (595 - width("Ведомость № 7", title)) / 2, y: 760, font: title, in: ctx)
        ctx.endPDFPage()
        ctx.closePDF()
        return data as Data
    }

    // MARK: Hand-written pages

    /// One page of `content`, Helvetica as /F1 and Helvetica-Oblique as /F2.
    static func page(_ content: String, rotate: Int = 0, extra: String = "") -> Data {
        var g = PDFEditTests.Gen()
        g.add(1, "<< /Type /Catalog /Pages 2 0 R >>")
        g.add(2, "<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 595 842] >>")
        g.add(3, "<< /Type /Page /Parent 2 0 R /Rotate \(rotate) /Resources << /Font << /F1 5 0 R /F2 6 0 R >> \(extra) >> /Contents 4 0 R >>")
        g.stream(4, content)
        g.add(5, PDFEditTests.helvetica)
        g.add(6, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Oblique /Encoding /WinAnsiEncoding >>")
        return g.classic()
    }

    /// A cell from x 100 to 200 (a thin filled rectangle on each side), with `content` in it.
    static func cell(_ content: String) -> Data {
        page("0 g 99.5 480 1 60 re f 199.5 480 1 60 re f 99.5 479.5 101 1 re f 99.5 539.5 101 1 re f\n" + content)
    }

    /// The width of Helvetica text, as the engine measures it.
    static func helvetica(_ t: String, _ size: CGFloat) -> Double { Double(width(t, CTFontCreateWithName("Helvetica" as CFString, size, nil))) }

    /// The characters shown in a page-space box of a file, left to right (or along `axis`), as drawn.
    struct Shown {
        var text = ""
        var minX = 0.0, maxX = 0.0, baseline = 0.0
        /// The widest overlap between one character and the next.
        var overlap = 0.0
    }

    static func shown(_ data: Data, page i: Int = 0, in box: CGRect) -> Shown {
        guard let f = try? PDFObjectFile(data) else { return Shown() }
        let c = PDFPageContent(file: f, page: f.pages()[i], fonts: PDFEditFontCache(f))
        var list: [(t: String, x0: Double, x1: Double, y: Double)] = []
        for r in c.runs where r.renderMode != 3 {
            for g in r.glyphs where !g.text.allSatisfy(\.isWhitespace) {
                let a = CGPoint(x: g.x0, y: r.rise).applying(r.trm), b = CGPoint(x: g.x0 + g.width, y: r.rise).applying(r.trm)
                if box.contains(CGPoint(x: (a.x + b.x) / 2, y: a.y + 1)) { list.append((g.text, Double(a.x), Double(b.x), Double(a.y))) }
            }
        }
        list.sort { $0.x0 < $1.x0 }
        var s = Shown(text: list.map(\.t).joined(), minX: list.map(\.x0).min() ?? 0, maxX: list.map(\.x1).max() ?? 0, baseline: list.first?.y ?? 0)
        for k in 1..<max(1, list.count) { s.overlap = max(s.overlap, list[k - 1].x1 - list[k].x0) }
        return s
    }

    /// The text PDFKit reads in a box, spaces left out.
    static func read(_ data: Data, page i: Int = 0, in box: CGRect) -> String {
        PDFEditVerify.normalized(PDFDocument(data: data)?.page(at: i)?.selection(for: box)?.string ?? "")
    }
}

/// `--selftest pdf-edit-table` (also part of pdf-edit and pdf-edit-ui): longer and shorter text in table cells, lines
/// placed in pieces, text that outgrows its cell or the box it is clipped to, and moving a line.
enum PDFEditTableTests {
    typealias Checker = PDFEditTests.Checker
    typealias T = PDFEditTables

    static func run() -> String {
        let c = Checker()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dropwheel-pdftable-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try engine(c, dir)
            try PDFEditUITests.movingLines(c, dir)
        } catch {
            c.check(false, "error: \(error.localizedDescription)")
        }
        return (c.failed == 0 ? "PASS" : "FAIL") + " pdf-edit-table (\(c.count - c.failed)/\(c.count) checks)\n" + c.lines.joined(separator: "\n")
    }

    static func engine(_ c: Checker, _ dir: URL) throws {
        try cells(c, dir)
        try pieces(c, dir)
        try clips(c, dir)
        try alignments(c, dir)
        try moving(c, dir)
    }

    /// The cell of a row and column of the Quartz table.
    static func box(_ row: Int, _ col: Int) -> CGRect {
        CGRect(x: T.xs[col], y: T.ys[row + 1], width: T.xs[col + 1] - T.xs[col], height: T.ys[row] - T.ys[row + 1])
    }

    static func rowBox(_ row: Int) -> CGRect { CGRect(x: 0, y: T.ys[row + 1], width: 595, height: T.ys[row] - T.ys[row + 1]) }

    /// The line of the Quartz table in a cell.
    static func line(_ s: PDFEditSession, _ row: Int, _ col: Int) -> PDFLineID? {
        s.lines(page: 0).first { box(row, col).contains(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY)) }.map { PDFLineID(page: 0, line: $0.index) }
    }

    // MARK: Cells

    static func cells(_ c: Checker, _ dir: URL) throws {
        c.section("table cells: text stays set as it was, and inside its cell")
        // The customer's case, the value placed in pieces as their PDF has it and in other ways.
        for (what, parts) in [("in two pieces, 8 632. and 79", ["8 632.", "79"]), ("in one piece", ["8 632.79"]),
                              ("in five pieces", ["8", " ", "632", ".", "79"]), ("one character at a time", "8 632.79".map(String.init)),
                              ("with a no-break space", ["8\u{00A0}632.", "79"])] {
            let data = T.quartz(parts)
            PDFEditTests.dump(data, "table-\(parts.count).pdf")
            let s = try PDFEditTests.session(data, "cells.pdf", dir)
            guard let id = line(s, 1, 4) else { c.check(false, "\(what): line found"); continue }
            let old = s.line(id)!.text, before = T.shown(data, in: box(1, 4))
            c.check(s.placement(id)?.alignment == .right, "\(what): “\(old)” is set to the right")
            for new in ["1" + old, "1 23" + old, "5" + old.dropFirst(2)] {
                try s.setText(new, for: id)
                let d = s.candidateData
                let after = T.shown(d, in: box(1, 4)), want = PDFEditVerify.normalized(new)
                c.check(after.text == want && after.overlap < 0.05, "\(what): “\(new)” reads \(after.text), no character on another (\(PDFNumber.format(after.overlap)))")
                c.check(abs(after.maxX - before.maxX) < 0.06 && after.minX > Double(box(1, 4).minX), "\(what): its right edge stays (\(PDFNumber.format(after.maxX - before.maxX)) pt off)")
                c.check(s.info(id)?.overflowMessage == nil && abs(after.baseline - before.baseline) < 0.001, "\(what): no warning, same baseline")
                c.check(T.read(d, in: box(1, 4).insetBy(dx: 1, dy: 4)) == want, "\(what): PDFKit reads “\(T.read(d, in: box(1, 4).insetBy(dx: 1, dy: 4)))”")
                let saved = try Data(contentsOf: try s.save())
                c.check(T.shown(saved, in: rowBox(1)).text.contains("8632.79" + want + "БезНДС"), "\(what): the saved row reads in order")
            }
            s.revert(id)
            c.check(s.candidateData == data, "\(what): Revert gives the original back")
        }
        // Left and centred cells, Cyrillic, in pieces.
        let data = T.quartz()
        let s = try PDFEditTests.session(data, "cells.pdf", dir)
        guard let left = line(s, 1, 1), let mid = line(s, 2, 2), let head = line(s, 0, 4), let right = line(s, 1, 4), let title = s.find("Ведомость").first,
              let total = s.find("Всего").first else { c.check(false, "table lines found"); return }
        c.check(s.placement(left)?.alignment == .left && s.placement(mid)?.alignment == .centre && s.placement(head)?.alignment == .centre
                && s.placement(title)?.alignment == .centre && s.placement(total)?.alignment == .left,
                "left, centred (a cell, a heading, a title) and left lines are told apart")
        let l0 = T.shown(data, in: box(1, 1)), m0 = T.shown(data, in: box(2, 2))
        try s.setText("Поставка и ремонт обор", for: left)
        try s.setText("усл. ед.", for: mid)
        try s.setText("Ведомость № 12345", for: title)
        try s.setText("Всего за год: 19 656.79 руб.", for: total)
        let d = s.candidateData
        let l1 = T.shown(d, in: box(1, 1)), m1 = T.shown(d, in: box(2, 2)), t1 = T.shown(d, in: CGRect(x: 0, y: 750, width: 595, height: 30))
        let z1 = T.shown(d, in: CGRect(x: 0, y: 595, width: 595, height: 20))
        c.check(l1.text == "Поставкаиремонтобор" && abs(l1.minX - l0.minX) < 0.06 && l1.overlap < 0.1, "left: “\(l1.text)” keeps its left edge")
        c.check(m1.text == "усл.ед." && abs((m1.minX + m1.maxX) - (m0.minX + m0.maxX)) < 0.1 && m1.overlap < 0.1, "centred: “\(m1.text)” keeps its middle")
        c.check(t1.text == "Ведомость№12345" && abs((t1.minX + t1.maxX) / 2 - 297.5) < 0.2, "a centred title stays centred (\(PDFNumber.format((t1.minX + t1.maxX) / 2)))")
        c.check(z1.text == "Всегозагод:19656.79руб." && abs(z1.minX - 40) < 1 && z1.overlap < 0.1, "a line of four pieces reads “\(z1.text)”, every piece moved along")
        _ = try s.save()
        c.check(true, "left, centred and in pieces: saved through the gate")
        // Too long for the cell: it keeps its right edge and says so; Fit Width squeezes all of it the same.
        let r0 = T.shown(data, in: box(1, 4))
        if let beside = line(s, 1, 3) { try s.deleteLine(beside) }
        try s.setText("1 238 918 632 000.79", for: right)
        let r1 = T.shown(s.candidateData, in: CGRect(x: 300, y: T.ys[2], width: 155, height: 24))
        let over = s.info(right)?.overflow ?? 0
        c.check(r1.text.hasSuffix("1238918632000.79") && abs(r1.maxX - r0.maxX) < 0.06 && r1.overlap < 0.1 && abs(over - (Double(T.xs[4]) + 0.375 - (r0.maxX - width(s, right)))) < 0.1,
                "too long: “\(r1.text)” keeps its right edge, and says “\(s.info(right)?.overflowMessage ?? "nothing")”")
        _ = try s.save()
        try s.setSpacing(.fit, for: right)
        let build = try s.currentBuildAndAnalysis().build
        let f = try PDFObjectFile(build.data)
        let pc = PDFPageContent(file: f, page: f.pages()[0], fonts: PDFEditFontCache(f))
        let scales = Set(pc.runs.filter { r in r.glyphs.contains { box(1, 4).contains(CGPoint(x: $0.x0, y: r.rise + 1).applying(r.trm)) } }.map { ($0.hScale * 1000).rounded() })
        let r2 = T.shown(build.data, in: box(1, 4))
        c.check(scales == [700] && r2.text == "1238918632000.79" && abs(r2.maxX - r0.maxX) < 0.06 && r2.minX > Double(T.xs[4]) && s.info(right)?.overflowMessage == nil,
                "Fit Width squeezes every piece alike (\(scales)), inside the cell, right edge kept")
        try s.setText("18 632.79", for: right)
        let r3 = T.shown(s.candidateData, in: box(1, 4))
        c.check(abs(r3.minX - r0.minX) < 0.06 && abs(r3.maxX - r0.maxX) < 0.06 && r3.overlap < 0.1, "Fit Width: a digit more takes the old width (\(PDFNumber.format(s.info(right)?.fitScale ?? 1)))")
        // Keep Position: what comes after stays, and a longer start grows the other way instead of over it.
        try s.setSpacing(.keep, for: right)
        let k = T.shown(s.candidateData, in: box(1, 4))
        c.check(k.text == "18632.79" && k.overlap < 0.1 && abs(k.maxX - r0.maxX) < 0.06, "Keep Position with more in front: “\(k.text)”, nothing on top of it")
        _ = try s.save()
        // Bold in a right-aligned cell keeps its right edge.
        s.revert(right)
        var st = s.style(of: right)!
        st.fontName = "Arial-BoldMT"; st.size = 12
        try s.setStyle(st, for: right)
        let b = T.shown(s.candidateData, in: box(1, 4))
        c.check(b.text == "8632.79" && abs(b.maxX - r0.maxX) < 0.1 && b.minX < r0.minX - 1, "restyled bold and bigger: the right edge stays (\(PDFNumber.format(b.maxX - r0.maxX)))")
        _ = try s.save()
    }

    /// The width of a line as it is now.
    static func width(_ s: PDFEditSession, _ id: PDFLineID) -> Double {
        Double(PDFEditGeometry.bounds(s.info(id)?.quad ?? []).width)
    }

    // MARK: Lines in pieces

    static func pieces(_ c: Checker, _ dir: URL) throws {
        c.section("lines in pieces")
        func x(_ data: Data, _ text: String) -> Double? {
            guard let f = try? PDFObjectFile(data) else { return nil }
            let pc = PDFPageContent(file: f, page: f.pages()[0], fonts: PDFEditFontCache(f))
            return pc.runs.first { $0.text == text }.flatMap { r in r.glyphs.first.map { Double(CGPoint(x: $0.x0, y: 0).applying(r.trm).x) } }
        }
        // A whole row in one text object, each piece placed relative to the last: only the edited cell moves.
        let w = T.helvetica("8 632.", 10)
        let row = T.page("BT /F1 10 Tf 110 500 Td (8 632.) Tj \(w) 0 Td (79) Tj 120 0 Td (512.) Tj \(T.helvetica("512.", 10)) 0 Td (00) Tj -300 -20 Td (Next row) Tj ET")
        let s = try PDFEditTests.session(row, "row.pdf", dir)
        if let id = s.find("8 632.79").first {
            try s.setText("8 632 000.79", for: id)
            let d = s.candidateData
            c.check(T.shown(d, in: CGRect(x: 100, y: 495, width: 100, height: 15)).text == "8632000.79" && T.shown(d, in: CGRect(x: 100, y: 495, width: 100, height: 15)).overlap < 0.05,
                    "Td pieces: reads “\(T.shown(d, in: CGRect(x: 100, y: 495, width: 100, height: 15)).text)”")
            c.check(x(d, "512.") == x(row, "512.") && x(d, "00") == x(row, "00") && x(d, "Next row") == x(row, "Next row"), "Td pieces: the next cell and the next row don’t move")
            _ = try s.save()
        } else { c.check(false, "row: line found (\(s.lines(page: 0).map(\.text)))") }
        // Runs that follow one another with no position of their own, and one set far off with a kerning number.
        let chain = T.page("BT /F1 12 Tf 72 700 Td (Alpha) Tj (Beta) Tj [-9000 (Far)] TJ (away) Tj ET")
        let sc = try PDFEditTests.session(chain, "chain.pdf", dir)
        if let id = sc.find("AlphaBeta").first {
            c.check(sc.line(id)?.text == "AlphaBeta", "chained: “Far away” is a line of its own")
            try sc.setText("AlphabetBeta", for: id)
            let d = sc.candidateData
            c.check(abs((x(d, "Beta") ?? 0) - (x(chain, "Beta") ?? 0) - T.helvetica("bet", 12)) < 0.05 && abs((x(d, "Far") ?? 0) - (x(chain, "Far") ?? 1)) < 0.01
                    && abs((x(d, "away") ?? 0) - (x(chain, "away") ?? 1)) < 0.01, "chained: “Beta” moves along, what is set apart stays")
            try sc.setOffset(CGVector(dx: 7, dy: 3), for: id)
            let m = sc.candidateData
            c.check(abs((x(m, "Beta") ?? 0) - (x(d, "Beta") ?? 0) - 7) < 0.01 && abs((x(m, "Far") ?? 0) - (x(chain, "Far") ?? 1)) < 0.01, "chained: moving the line moves it alone")
            _ = try sc.save()
        } else { c.check(false, "chained: line found (\(sc.lines(page: 0).map(\.text)))") }
        // A superscript that follows on (a line of its own here) and the words after it read on from what grew before.
        for widths in [false, true] {
            let sup = T.page("BT /F1 12 Tf 72 700 Td (The area is 25 m) Tj /F1 8 Tf 6 Ts (2) Tj /F1 12 Tf 0 Ts ( for each room.) Tj ET")
            let ss = try PDFEditTests.session(sup, "sup.pdf", dir)
            guard let id = ss.find("25 m").first else { c.check(false, "superscript: line found"); continue }
            try ss.setText("The area is 1,250 square m" + (widths ? "eters" : ""), for: id)
            let t = T.shown(ss.candidateData, in: CGRect(x: 60, y: 690, width: 400, height: 25))
            c.check(t.text == "Theareais1,250squarem\(widths ? "eters" : "")2foreachroom." && t.overlap < 0.05, "superscript: “\(t.text)”")
            _ = try ss.save()
            try ss.setText("The area is 25 m", for: id)
            try ss.setOffset(CGVector(dx: 30, dy: 4), for: id)
            c.check(abs((x(ss.candidateData, "2") ?? 0) - (x(sup, "2") ?? 1)) < 0.01, "superscript: moving the line leaves it")
            _ = try ss.save()
        }
        // What follows on, set apart, is put back where it was: saved whatever this Mac's widths round to.
        var refused = 0
        for k in 0..<24 {
            let far = T.page("BT /F1 \(9 + Double(k) * 0.37) Tf \(60 + Double(k) * 3.31) \(400 + Double(k) * 7.3) Td (Alpha beta) Tj [-\(5000 + k * 131) (Far away text)] TJ ( and more) Tj ET")
            let sf = try PDFEditTests.session(far, "far.pdf", dir)
            if let id = sf.find("Alpha beta").first { try sf.setText("Alpha betas xx", for: id); if (try? sf.save()) == nil { refused += 1 } }
        }
        c.check(refused == 0, "text set apart after an edit: saved every time (\(refused) of 24 refused)")
        // A digit typed in front of a number placed after its label (which ends in a space) joins the number.
        for (what, content) in [("placed", "(Total: ) Tj 45 0 Td (8 632.) Tj \(T.helvetica("8 632.", 12)) 0 Td (79) Tj"), ("kerned", "[(Total: ) -800 (8 632.)] TJ (79) Tj"),
                                ("after spaces", "(Total:    ) Tj (8 632.) Tj (79) Tj 0 -20 Td (Next) Tj")] {
            let label = T.page("BT /F1 12 Tf 72 500 Td \(content) ET")
            let sl = try PDFEditTests.session(label, "label.pdf", dir)
            guard let id = sl.find("8 632.79").first, let t = sl.line(id)?.text else { c.check(false, "label \(what): line found (\(sl.lines(page: 0).map(\.text)))"); continue }
            for (from, to) in [("8 632", "18 632"), ("8 632", "5 632"), ("8 632", "32"), ("632.79", "6.5")] {
                try sl.setText(t.replacingOccurrences(of: from, with: to), for: id)
                let shown = T.shown(sl.candidateData, in: CGRect(x: 60, y: 495, width: 300, height: 15))
                let number = t.replacingOccurrences(of: from, with: to).components(separatedBy: ":").last!.trimmingCharacters(in: .whitespaces)
                // Its characters stand as close as they would in one piece.
                let digits = PDFEditVerify.normalized(number)
                let f = try PDFObjectFile(sl.candidateData)
                let pc = PDFPageContent(file: f, page: f.pages()[0], fonts: PDFEditFontCache(f))
                var xs: [(Double, Double)] = []
                for r in pc.runs where abs(Double(r.trm.ty) - 500) < 1 { for g in r.glyphs where !g.text.allSatisfy(\.isWhitespace) { let a = Double(CGPoint(x: g.x0, y: 0).applying(r.trm).x); xs.append((a, a + g.width * Double(r.trm.a))) } }
                let tail = xs.sorted { $0.0 < $1.0 }.suffix(digits.count)
                c.check(shown.text == "Total:" + digits && shown.overlap < 0.05 && abs((tail.last!.1 - tail.first!.0) - T.helvetica(number, 12)) < 0.1, "label \(what): “\(number)” in one piece (\(PDFNumber.format(tail.last!.1 - tail.first!.0)) pt)")
            }
            _ = try sl.save()
        }
        // An operator that shows nothing between two pieces.
        for empty in ["[-100] TJ", "() Tj"] {
            let e = T.page("BT /F1 12 Tf 72 700 Td (8 632.) Tj \(empty) (79) Tj ET")
            let se = try PDFEditTests.session(e, "empty.pdf", dir)
            if let id = se.find("8 632").first {
                let w0 = T.shown(e, in: CGRect(x: 60, y: 690, width: 200, height: 20))
                try se.setText((se.line(id)?.text ?? "").replacingOccurrences(of: "8 632", with: "18 632"), for: id)
                let w1 = T.shown(se.candidateData, in: CGRect(x: 60, y: 690, width: 200, height: 20))
                c.check(w1.text == "18632.79" && abs((w1.maxX - w1.minX) - (w0.maxX - w0.minX) - T.helvetica("1", 12)) < 0.05, "\(empty) between pieces: a digit's width longer")
            }
        }
        // A text object that goes on in the page's next content stream: what's set apart in it stays.
        let two = PDFEditTests.Gen.twoStreams("BT /F1 12 Tf 72 700 Td (8 632.) Tj ", " [-9000 (far)] TJ 0 -20 Td (Next) Tj ET")
        let s2 = try PDFEditTests.session(two, "two.pdf", dir)
        if let id = s2.find("8 632").first {
            try s2.setOffset(CGVector(dx: 50, dy: 30), for: id)
            c.check(abs((x(s2.candidateData, "far") ?? 0) - (x(two, "far") ?? 1)) < 0.01 && x(s2.candidateData, "Next") == x(two, "Next"), "text object over two streams: what follows stays")
            _ = try s2.save()
        }
        // Word spacing counts for a space from another font.
        let t3 = PDFEditTests.type3Words("BT /T3 12 Tf 4 Tw 72 500 Td (aab) Tj 33.6 0 Td (ba) Tj [-5000 (b)] TJ ET")
        let s3 = try PDFEditTests.session(t3, "t3tw.pdf", dir)
        if let id = s3.lines(page: 0).first(where: { $0.text.hasPrefix("aab") }).map({ PDFLineID(page: 0, line: $0.index) }) {
            try s3.setText((s3.line(id)?.text ?? "").replacingOccurrences(of: "aab", with: "aax yb"), for: id)
            let t = T.shown(s3.candidateData, in: CGRect(x: 60, y: 480, width: 150, height: 40))
            c.check(t.overlap < 0.3, "a space from another font is as wide as word spacing makes it (overlap \(PDFNumber.format(t.overlap)))")
        }
        // White tags and pale words that only move along needn't show; what's typed must.
        for (what, tag) in [("a white tag", "1 g (/sn1/)"), ("a pale word", "0.95 g (draft)")] {
            let pale = T.page("BT /F1 12 Tf 72 700 Td (Signature:) Tj 60 0 Td \(tag) Tj 0 g ET")
            let sp = try PDFEditTests.session(pale, "pale.pdf", dir)
            guard let id = sp.find("Signature:").first, let t = sp.line(id)?.text else { c.check(false, "\(what): line found"); continue }
            try sp.setText(t.replacingOccurrences(of: "Signature:", with: "Signature here:"), for: id)
            c.check((try? sp.save()) != nil, "\(what) beside edited text: saved")
            try sp.setOffset(CGVector(dx: 0, dy: 20), for: id)
            c.check((try? sp.save()) != nil, "\(what): moved and saved")
        }
        // A letter per operator, and many lines edited: the read-back stays quick.
        let letters = T.page("BT /F1 8 Tf " + (0..<100).flatMap { l in (0..<160).map { "1 0 0 1 \(20 + $0 * 4) \(830 - l * 8) Tm (\($0 % 9 + 1)) Tj" } }.joined(separator: " ") + " ET")
        let sq = try PDFEditTests.session(letters, "letters.pdf", dir)
        let t0 = Date()
        for k in 0..<4 { try sq.setText("9" + sq.lines(page: 0)[k * 20].text, for: PDFLineID(page: 0, line: k * 20)); _ = sq.info(PDFLineID(page: 0, line: k * 20)) }
        c.check(Date().timeIntervalSince(t0) < 12, "16,000 one-letter operators, four lines edited: \(String(format: "%.1f", Date().timeIntervalSince(t0))) s (debug build)")
        // Keep Position: all of a line replaced starts where it did.
        let all = T.page("BT /F1 12 Tf 150 700 Td (Report) Tj ET BT /F1 12 Tf 150 680 Td (Another line) Tj ET")
        let sall = try PDFEditTests.session(all, "all.pdf", dir)
        if let id = sall.find("Report").first {
            try sall.setText("A new one", for: id, spacing: .keep)
            c.check(x(sall.candidateData, "A new one") == 150, "Keep Position: a whole line replaced keeps its start (\(x(sall.candidateData, "A new one") ?? 0))")
        }
        // A line that starts with a run of spaces still starts there.
        let lead = T.page("BT /F1 12 Tf 72 700 Td (    ) Tj (Hello world) Tj ET")
        let sl = try PDFEditTests.session(lead, "lead.pdf", dir)
        if let id = sl.find("Hello").first {
            try sl.setText("    Hello worlds", for: id)
            c.check(abs((sl.info(id)?.origin.x ?? 0) - 72) < 0.01 && sl.placement(id) != nil, "an indent of spaces is part of the line (starts at \(sl.info(id)?.origin.x ?? 0))")
        }
        // A form's line edited on every page is laid out once.
        let forms = PDFEditTests.Gen.twoPagesWithForm("BT /F1 12 Tf 1 0 0 1 72 700 Tm (Shared ) Tj 1 0 0 1 \(72 + T.helvetica("Shared ", 12)) 700 Tm (header) Tj ET",
                                                      first: ["One of them", "Two", "The third"].enumerated().map { "BT /F1 12 Tf \(72 + T.helvetica("Shared header", 12) - T.helvetica($0.element, 12)) \(670 - $0.offset * 30) Td (\($0.element)) Tj ET" }.joined(separator: " "), second: "")
        let formURL = dir.appendingPathComponent("forms.pdf")
        try forms.write(to: formURL)
        let formOut = try Data(contentsOf: try PDFEditTool.run(formURL, options: ["edits": #"[{"find":"Shared header","replace":"Shared headers of it","all":true}]"#]) { _ in })
        for pg in 0..<2 {
            let h = T.shown(formOut, page: pg, in: CGRect(x: 0, y: 695, width: 400, height: 15))
            c.check(h.text == "Sharedheadersofit" && abs((h.maxX - h.minX) - T.helvetica("Shared headers of it", 12)) < 0.05, "a form’s line on all pages stays in one piece (page \(pg + 1): \(PDFNumber.format(h.maxX - h.minX)))")
        }
        // A gap instead of a space character, between runs and inside one: it stays, and goes when it's deleted.
        for (what, content) in [("between pieces", "BT /F1 10 Tf 110 500 Td (8) Tj 8.34 0 Td (632.79) Tj ET"), ("inside one", "BT /F1 10 Tf 110 500 Td [(8) -278 (632.79)] TJ ET")] {
            let g = T.page(content)
            let sg = try PDFEditTests.session(g, "gap.pdf", dir)
            guard let id = sg.find("8 632.79").first else { c.check(false, "gap \(what): line reads “8 632.79” (\(sg.lines(page: 0).map(\.text)))"); continue }
            let area = CGRect(x: 60, y: 495, width: 200, height: 15)
            try sg.setText("18 632.79", for: id)
            let a = T.shown(sg.candidateData, in: area)
            c.check(a.text == "18632.79" && a.overlap < 0.05 && abs((a.maxX - a.minX) - (T.helvetica("18632.79", 10) + 2.78)) < 0.05, "gap \(what): kept when a digit is added")
            try sg.setText("8632.79", for: id)
            let b = T.shown(sg.candidateData, in: area)
            c.check(abs((b.maxX - b.minX) - T.helvetica("8632.79", 10)) < 0.05, "gap \(what): closed when it's deleted (\(PDFNumber.format(b.maxX - b.minX)))")
            try sg.setText("8-632.79", for: id)
            let e = T.shown(sg.candidateData, in: area)
            c.check(e.text == "8-632.79" && abs((e.maxX - e.minX) - T.helvetica("8-632.79", 10)) < 0.05, "gap \(what): replaced by a character")
            _ = try sg.save()
        }
        // Parts set apart by a wide gap: the rest stays, until it would be run into.
        let wide = T.page("BT /F1 12 Tf 72 500 Td (Total:) Tj 45 0 Td (8 632.) Tj \(T.helvetica("8 632.", 12)) 0 Td (79) Tj ET")
        let sw = try PDFEditTests.session(wide, "wide.pdf", dir)
        if let id = sw.find("Total:").first, sw.line(id)?.text == "Total: 8 632.79" {
            let area = CGRect(x: 60, y: 495, width: 300, height: 15)
            try sw.setText("Totals: 8 632.79", for: id)
            c.check(x(sw.candidateData, "8 632.") == x(wide, "8 632."), "wide gap: the number stays while there's room")
            try sw.setText("Total of it all: 8 632.79", for: id)
            let p = T.shown(sw.candidateData, in: area)
            c.check(p.text == "Totalofitall:8632.79" && p.overlap < 0.05 && (x(sw.candidateData, "8 632.") ?? 0) > (x(wide, "8 632.") ?? 0) + 10, "wide gap: and is pushed along when there isn't")
            try sw.setText("Total: 18 632.79", for: id)
            let q = T.shown(sw.candidateData, in: area)
            c.check(q.text == "Total:18632.79" && q.overlap < 0.05 && x(sw.candidateData, "Total:") == x(wide, "Total:"), "wide gap: a change after it leaves what's before it")
            _ = try sw.save()
        } else { c.check(false, "wide gap: one line (\(sw.lines(page: 0).map(\.text)))") }
        // A whole row in one operator, its cells set apart by kerning: only the cell that changes moves.
        func rowText(_ list: [(String, Double)]) -> String {
            var out = "", at = 72.0
            for (t, right) in list {
                let w = T.helvetica(t, 10), start = right - w
                if !out.isEmpty || start != 72 { out += " \(PDFNumber.format(-(start - at) * 100)) " }
                out += "(\(t))"
                at = right
            }
            return "[\(out)] TJ"
        }
        let rows = [[("12.00", 130.0), ("8 632.79", 200), ("1.50", 260)], [("7.25", 130.0), ("512.00", 200), ("33.10", 260)], [("140.00", 130.0), ("99.00", 200), ("2.75", 260)]]
        let tex = T.page("BT /F1 10 Tf " + rows.enumerated().map { "1 0 0 1 72 \(500 - $0.offset * 14) Tm \(rowText($0.element)) " }.joined() + "ET")
        let sx = try PDFEditTests.session(tex, "tex.pdf", dir)
        if let id = sx.find("8 632.79").first, sx.line(id)?.text == "12.00 8 632.79 1.50" {
            let row = CGRect(x: 60, y: 495, width: 300, height: 14)
            func cellBox(_ x0: Double, _ x1: Double) -> CGRect { CGRect(x: x0, y: 495, width: x1 - x0, height: 14) }
            let b0 = T.shown(tex, in: cellBox(140, 210)), a0 = T.shown(tex, in: cellBox(60, 140)), c0 = T.shown(tex, in: cellBox(210, 300))
            for (new, text) in [("12.00 18 632.79 1.50", "18632.79"), ("12.00 8 632.795 1.50", "8632.795"), ("12.00 32.79 1.50", "32.79")] {
                try sx.setText(new, for: id)
                let d = sx.candidateData
                let a1 = T.shown(d, in: cellBox(60, 140)), b1 = T.shown(d, in: cellBox(140, 210)), c1 = T.shown(d, in: cellBox(210, 300))
                c.check(b1.text == text && abs(b1.maxX - b0.maxX) < 0.05 && a1.text == "12.00" && abs(a1.minX - a0.minX) < 0.02 && c1.text == "1.50" && abs(c1.minX - c0.minX) < 0.02,
                        "row in one operator: “\(b1.text)” keeps its right edge (\(PDFNumber.format(b1.maxX - b0.maxX))), the cells beside it stay (\(PDFNumber.format(a1.minX - a0.minX)), \(PDFNumber.format(c1.minX - c0.minX)))")
                _ = try sx.save()
            }
            try sx.setText("12.00 8 632 918 632.79 1.50", for: id)
            let far = T.shown(sx.candidateData, in: row)
            c.check(far.text == "12.008632918632.791.50" && far.overlap < 0.05, "row in one operator: much longer, the rest is pushed along (“\(far.text)”)")
            _ = try sx.save()
            try sx.setText("112.00 8 632.79 1.50", for: id)
            let first = T.shown(sx.candidateData, in: cellBox(60, 140)), second = T.shown(sx.candidateData, in: cellBox(140, 210))
            c.check(first.text == "112.00" && second.text == "8632.79" && abs(second.minX - b0.minX) < 0.02, "row in one operator: a change in the first cell leaves the second")
            try sx.setOffset(CGVector(dx: 5, dy: 0), for: id)
            c.check(abs(T.shown(sx.candidateData, in: cellBox(140, 210)).minX - b0.minX - 5) < 0.02, "row in one operator: moved as one")
            _ = try sx.save()
            // Deleting a value with the wide gap beside it leaves the rest of the row where it was.
            sx.revert(id)
            for (new, left) in [("12.00 8 632.79", ["12.00", "8632.79", ""]), ("8 632.79 1.50", ["", "8632.79", "1.50"]), ("12.00 1.50", ["12.00", "", "1.50"]), ("12.0032.79 1.50", ["12.00", "32.79", "1.50"])] {
                try sx.setText(new, for: id)
                let d = sx.candidateData
                let now = [cellBox(60, 140), cellBox(140, 210), cellBox(210, 300)].map { T.shown(d, in: $0) }
                let was = [a0, b0, c0]
                c.check(zip(now, left).allSatisfy { $0.text == $1 } && zip(now, was).allSatisfy { $0.text.isEmpty || abs($0.maxX - $1.maxX) < 0.05 }, "row in one operator: “\(new)” leaves the other cells (\(now.map(\.text)))")
                _ = try sx.save()
            }
        } else { c.check(false, "row in one operator: found (\(sx.lines(page: 0).map(\.text)))") }
        // The same with the cells placed on their own.
        let placed = T.page("BT /F1 10 Tf 60 500 Td (Net) Tj 27 0 Td (512.) Tj \(T.helvetica("512.", 10)) 0 Td (00) Tj ET")
        let spl = try PDFEditTests.session(placed, "placed.pdf", dir)
        if let id = spl.find("Net").first, spl.line(id)?.text == "Net 512.00" {
            for (new, net, value) in [("Net", true, false), ("512.00", false, true), ("Net 12.00", true, true)] {
                try spl.setText(new, for: id)
                let a = T.shown(spl.candidateData, in: CGRect(x: 55, y: 495, width: 30, height: 12)), b = T.shown(spl.candidateData, in: CGRect(x: 85, y: 495, width: 60, height: 12))
                c.check((a.text == "Net") == net && (!net || abs(a.minX - 60) < 0.05) && !b.text.isEmpty == value && (!value || new.hasSuffix(" 12.00") || abs(b.minX - 87) < 0.05), "set apart: “\(new)” leaves what stays where it was (\(a.text) \(b.text))")
                _ = try spl.save()
            }
        } else { c.check(false, "set apart: one line (\(spl.lines(page: 0).map(\.text)))") }
        // A running head spread by its own spaces; dots that just follow on.
        let head = T.page("BT /F1 10 Tf 420 Tw 72 700 Td (BASH\\(1\\) BASH\\(1\\)) Tj ET " + (0..<6).map { "BT /F1 10 Tf 72 \(660 - $0 * 12) Td (Some words of text that run on to the line) Tj ET" }.joined(separator: " "))
        let sh = try PDFEditTests.session(head, "head.pdf", dir)
        if let id = sh.find("BASH").first {
            try sh.setText("BASH(1) BASH(123)", for: id)
            c.check(abs((sh.info(id)?.origin.x ?? 0) - 72) < 0.05, "a running head: its left end stays")
        } else { c.check(false, "running head: found") }
        let dots = T.page("BT /F1 12 Tf 72 700 Td (Total ) Tj (........................) Tj ( ) Tj (1 234.00) Tj ET")
        let sd = try PDFEditTests.session(dots, "dots.pdf", dir)
        if let id = sd.find("Total").first, let t = sd.line(id)?.text {
            try sd.setText(t.replacingOccurrences(of: "Total", with: "Grand total for the year"), for: id)
            let d = T.shown(sd.candidateData, in: CGRect(x: 60, y: 690, width: 500, height: 20))
            c.check(d.text.hasPrefix("Grandtotalfortheyear....") && d.text.hasSuffix("....1234.00") && d.overlap < 0.05, "dots that follow on move along")
            _ = try sd.save()
        }
        let placedDots = T.page("BT /F1 12 Tf 72 700 Td (Total) Tj ET BT /F1 12 Tf 106 700 Td (........) Tj ET BT /F1 12 Tf 140 700 Td (1 234.00) Tj ET")
        let sdp = try PDFEditTests.session(placedDots, "placed-dots.pdf", dir)
        if let id = sdp.find("Total").first, let t = sdp.line(id)?.text {
            try sdp.setText(t.replacingOccurrences(of: "Total", with: "Grand total for the year"), for: id)
            c.check((x(sdp.candidateData, "1 234.00") ?? 0) > 72 + T.helvetica("Grand total for the year", 12) && x(sdp.candidateData, "........") == 106, "dots placed on their own stay, the amount isn’t run into")
        }
        // Keep Position over several pieces: the new text grows by what it really adds.
        let kp = T.page("BT /F1 10 Tf 150 500 Td (8 632.) Tj \(T.helvetica("8 632.", 10)) 0 Td (79) Tj ET")
        let skp = try PDFEditTests.session(kp, "keep-pieces.pdf", dir)
        if let id = skp.find("8 632.79").first {
            try skp.setText("1 234.59", for: id, spacing: .keep)
            let k = T.shown(skp.candidateData, in: CGRect(x: 100, y: 495, width: 150, height: 12))
            c.check(k.text == "1234.59" && abs(k.minX - 150) < 0.05 && k.overlap < 0.05, "Keep Position over two pieces: “\(k.text)” starts where it did (\(PDFNumber.format(k.minX)))")
        }
        // Text past its neighbours still reads back, in whatever order PDFKit puts it.
        // Two cells closer than that, with a border between them, are two lines; without the border one, as before.
        for border in [true, false] {
            let near = T.page((border ? "0.5 w 106 490 m 106 520 l S\n" : "") + "BT /F1 10 Tf 72 500 Td (Amount) Tj 40 0 Td (12.00) Tj ET")
            let sn = try PDFEditTests.session(near, "near.pdf", dir)
            c.check(sn.lines(page: 0).map(\.text) == (border ? ["Amount", "12.00"] : ["Amount 12.00"]), "cells \(border ? "with" : "without") a border between: \(sn.lines(page: 0).map(\.text))")
        }
    }

    // MARK: Clipped cells

    static func clips(_ c: Checker, _ dir: URL) throws {
        c.section("text clipped to its cell")
        func value(_ clip: String, _ state: String = "") -> Data {
            let w = T.helvetica("8 632.79", 10)
            return T.page("q \(clip) re W n BT /F1 10 Tf \(state) 0.1 0.2 0.6 rg 1 0 0 1 \(197 - w) 500 Tm (8 632.) Tj 1 0 0 1 \(197 - w + T.helvetica("8 632.", 10)) 500 Tm (79) Tj ET Q\nBT /F1 10 Tf 300 500 Td (After) Tj ET")
        }
        let area = CGRect(x: 60, y: 480, width: 180, height: 60)
        // A clip the size of the cell, no borders: that's the cell. A longer value stays in it and in its place.
        let cellClip = value("140 490 60 24")
        let s = try PDFEditTests.session(cellClip, "clip.pdf", dir)
        guard let id = s.find("8 632.79").first else { c.check(false, "clip: line found"); return }
        let before = T.shown(cellClip, in: area)
        c.check(s.placement(id)?.alignment == .right, "clip: set to the right in the box it's clipped to")
        try s.setText("18 632.79", for: id)
        var d = s.candidateData
        c.check(T.shown(d, in: area).text == "18632.79" && abs(T.shown(d, in: area).maxX - before.maxX) < 0.06 && !hasAppended(d), "clip: a digit more fits, drawn in its place")
        // Too long for it: drawn unclipped instead of cut off, in the same font and colour.
        try s.setText("1 238 918 632.79", for: id)
        d = s.candidateData
        let long = T.shown(d, in: area)
        c.check(long.text == "1238918632.79" && long.overlap < 0.05 && abs(long.maxX - before.maxX) < 0.06 && hasAppended(d), "clip: too long, all of it is drawn (“\(long.text)”)")
        let ink = PDFEditTests.meanColor(d, page: 0, in: CGRect(x: 118, y: 499, width: 20, height: 9))
        c.check(ink.count == 3 && ink[2] > ink[0] + 0.1, "clip: what left the box shows, in its own blue (\(ink.map { PDFNumber.format($0) }))")
        var saved = try Data(contentsOf: try s.save())
        c.check(T.read(saved, in: CGRect(x: 100, y: 495, width: 110, height: 16)) == "1238918632.79", "clip: saved and reads back")
        c.check(T.shown(saved, in: CGRect(x: 290, y: 490, width: 60, height: 20)).text == "After", "clip: the text after it is as it was")
        s.removeReplacedText = true
        _ = try s.save()
        s.removeReplacedText = false
        // Moved out of the box: the same.
        try s.setText("8 632.79", for: id)
        try s.setOffset(CGVector(dx: -60, dy: 30), for: id)
        saved = try Data(contentsOf: try s.save())
        let moved = T.shown(saved, in: CGRect(x: 60, y: 520, width: 180, height: 30))
        c.check(moved.text == "8632.79" && abs(moved.maxX - before.maxX + 60) < 0.05 && abs(moved.baseline - 530) < 0.01, "clip: moved out of its box, it still shows")
        // A line that ends in a run of only a space.
        let space = T.page("q 72 600 200 100 re W n BT /F1 12 Tf 80 630 Td (Some text in a box that ends here) Tj ( ) Tj ET Q")
        let ssp = try PDFEditTests.session(space, "space.pdf", dir)
        if let t = ssp.find("ends here").first {
            try ssp.setText("Some text in a box that ends here today", for: t)
            c.check(hasAppended(ssp.candidateData), "a line that ends in a space: longer text is drawn whole")
            _ = try ssp.save()
        }
        // Cells with a clip box each and no borders are cells: the neighbour stays, the number keeps its edge.
        let cells = T.page([("8 632.79", "Delivery to site"), ("12.00", "Pallets"), ("1 024.50", "Insurance")].enumerated().map { i, e in
            let y = 500 - i * 16
            return "q 100 \(y) 60 16 re W n BT /F1 10 Tf \(PDFNumber.format(158 - T.helvetica(e.0, 10))) \(y + 4) Td (\(e.0)) Tj ET Q q 160 \(y) 120 16 re W n BT /F1 10 Tf 162 \(y + 4) Td (\(e.1)) Tj ET Q " }.joined())
        let scl = try PDFEditTests.session(cells, "clip-cells.pdf", dir)
        if let t = scl.find("8 632.79").first {
            c.check(scl.line(t)?.text == "8 632.79" && scl.placement(t)?.alignment == .right, "clip boxes side by side are two cells (“\(scl.line(t)?.text ?? "")”)")
            try scl.setText("18 632.79", for: t)
            let n = T.shown(scl.candidateData, in: CGRect(x: 90, y: 500, width: 70, height: 16)), d = T.shown(scl.candidateData, in: CGRect(x: 160, y: 500, width: 130, height: 16))
            c.check(n.text == "18632.79" && abs(n.maxX - 158) < 0.05 && abs(d.minX - 162) < 0.01, "and the neighbour stays")
            _ = try scl.save()
        } else { c.check(false, "clip cells: found") }
        // A clip fitted tightly to the text, and text state that must come along.
        let tight = value("\(197 - T.helvetica("8 632.79", 10)) 497 \(T.helvetica("8 632.79", 10)) 11", "0.3 Tc 90 Tz 2 Ts")
        let st = try PDFEditTests.session(tight, "tight.pdf", dir)
        if let t = st.find("8 632.").first {
            let was = T.shown(tight, in: area)
            try st.setText((st.line(t)?.text ?? "") + "55", for: t)
            let now = T.shown(st.candidateData, in: area)
            c.check(now.text == was.text + "55" && abs(now.baseline - was.baseline) < 0.01, "tight clip: “\(now.text)” drawn whole, spacing, width and rise kept")
            _ = try st.save()
        } else { c.check(false, "tight clip: line found") }
        // Text that was cut off at its box to begin with stays cut off there, and can still be saved.
        let cut = T.page("q 100 490 40 24 re W n BT /F1 10 Tf 102 500 Td (A long description) Tj ET Q")
        let sc = try PDFEditTests.session(cut, "cut.pdf", dir)
        if let t = sc.find("A long description").first {
            try sc.setText("Any long description", for: t)
            c.check(!hasAppended(sc.candidateData), "cut off before: still cut off at its box")
            _ = try sc.save()
            c.check(true, "cut off before: saved (letters that were cut off aren’t asked for)")
            try sc.setText("A long descriptions", for: t)
            do { _ = try sc.save(); c.check(false, "cut off: letters typed where they don’t show are refused") } catch { c.check(error.localizedDescription.contains("show"), "cut off: letters typed where they don’t show are refused") }
            // Moved out of its box, what showed still shows.
            sc.revert(t)
            try sc.setOffset(CGVector(dx: 120, dy: 0), for: t)
            let there = try Data(contentsOf: try sc.save())
            c.check(PDFEditTests.pixels(there, page: 0, in: CGRect(x: 222, y: 499, width: 40, height: 8)).min() ?? 255 < 120, "cut off: moved out of its box, it shows there")
        } else { c.check(false, "cut: line found") }
        // Only a letter's side bearing past the box isn't cut off: longer text is drawn whole.
        let edge = T.page("q 138 490 62 24 re W n BT /F1 10 Tf \(PDFNumber.format(200.7 - T.helvetica("Delivery note", 10))) 500 Td (Delivery note) Tj ET Q")
        let se = try PDFEditTests.session(edge, "edge.pdf", dir)
        if let t = se.find("Delivery note").first {
            try se.setText("Delivery note and invoice", for: t)
            c.check(hasAppended(se.candidateData), "over the edge by a hair: the rest is drawn, not cut off")
            _ = try se.save()
        }
        // A font set huge in a tiny coordinate system comes out as it was.
        let tiny = T.page("q 72 690 60 25 re W n 0.00004 0 0 0.00004 0 0 cm BT /F1 250000 Tf 1850000 17500000 Td (Name value) Tj ET Q")
        let sty = try PDFEditTests.session(tiny, "tiny.pdf", dir)
        if let t = sty.find("Name value").first {
            let w0 = T.shown(tiny, in: CGRect(x: 60, y: 690, width: 300, height: 25))
            try sty.setText("Name value longer text", for: t)
            let w1 = T.shown(sty.candidateData, in: CGRect(x: 60, y: 690, width: 300, height: 25))
            c.check(hasAppended(sty.candidateData) && w1.text == "Namevaluelongertext" && abs(w1.minX - w0.minX) < 0.05 && abs((w1.maxX - w1.minX) - T.helvetica("Name value longer text", 10)) < 0.3, "tiny coordinates: drawn at its own size (\(PDFNumber.format(w1.maxX - w1.minX)))")
            _ = try sty.save()
        }
        // Transparency comes along; a soft mask or a layer can't, so that text stays where it is.
        for (what, extra, pre, ok) in [("transparency", "/ExtGState << /G1 << /ca 0.35 >> >>", "/G1 gs", true),
                                       ("a soft mask", "/ExtGState << /G1 << /SMask << /Type /Mask /S /Luminosity >> >> >>", "/G1 gs", false)] {
            let alpha = T.page("q \(pre) 140 490 60 24 re W n BT /F1 10 Tf 150 500 Td (8 632.79) Tj ET Q", extra: extra)
            let sa = try PDFEditTests.session(alpha, "alpha.pdf", dir)
            if let t = sa.find("8 632.79").first {
                try sa.setText("8 632.79 and more", for: t)
                c.check(hasAppended(sa.candidateData) == ok, "\(what): \(ok ? "drawn unclipped with it" : "left in its box")")
                if ok {
                    let dark = PDFEditTests.pixels(sa.candidateData, page: 0, in: CGRect(x: 205, y: 499, width: 30, height: 8)).min() ?? 0
                    c.check(dark > 130 && dark < 220, "\(what): still as light as it was (\(dark))")
                }
            }
        }
        // ActualText over two lines keeps the other one's part.
        let at = T.page("/Span << /ActualText (Delivery note received today) >> BDC q 138 490 70 40 re W n BT /F1 10 Tf 142 515 Td (Delivery note) Tj 0 -14 Td (received today) Tj ET Q EMC")
        let sat = try PDFEditTests.session(at, "at.pdf", dir)
        if let t = sat.find("received").first {
            try sat.setOffset(CGVector(dx: 0, dy: 40), for: t)
            c.check(PDFEditTests.allDecoded(sat.candidateData).contains("/ActualText (Delivery note )"), "lifted: ActualText keeps the other line")
        }
        // Keep Position, lifted: nothing on top of the rest.
        let kl = T.page("q 140 490 60 24 re W n BT /F1 10 Tf 157.5 500 Td (8 632.79) Tj ET Q")
        let skl = try PDFEditTests.session(kl, "keeplift.pdf", dir)
        if let t = skl.find("8 632.79").first {
            try skl.setText("1 238 918 632.79", for: t, spacing: .keep)
            let k = T.shown(skl.candidateData, in: area)
            c.check(k.text == "1238918632.79" && k.overlap < 0.05, "Keep Position, drawn unclipped: “\(k.text)”")
        }
        // Text that can't be drawn outside its box (in a form with a box of its own) stays in it when it's moved.
        let boxed = PDFEditTests.Gen.twoPagesWithForm("BT /F1 12 Tf 100 700 Td (In its box) Tj ET", first: "", second: "", box: "[90 690 200 730]")
        let sb = try PDFEditTests.session(boxed, "boxed.pdf", dir)
        if let t = sb.find("In its box").first {
            try sb.setOffset(CGVector(dx: 300, dy: -200), for: t)
            let o = sb.offset(of: t)
            c.check(abs(o.dx - (100 - T.helvetica("In its box", 12))) < 0.1 && abs(o.dy + 10) < 0.1, "text in a form is kept in its box (\(o))")
            _ = try sb.save()
        }
        // A colour the stream at the end of the page can't give again keeps the text where it is.
        let spot = T.page("/Sp cs 1 scn q 140 490 60 24 re W n BT /F1 10 Tf 150 500 Td (8 632.79) Tj ET Q",
                          extra: "/ColorSpace << /Sp [/Separation /Spot /DeviceCMYK << /FunctionType 2 /Domain [0 1] /C0 [0 0 0 0] /C1 [0 1 1 0] /N 1 >>] >>")
        let sp = try PDFEditTests.session(spot, "spot.pdf", dir)
        if let t = sp.find("8 632.79").first {
            try sp.setText("8 632.79 and more", for: t)
            c.check(!hasAppended(sp.candidateData), "a spot colour isn't redrawn in another colour")
        }
    }

    /// The page has the stream Edit PDF adds at its end.
    static func hasAppended(_ d: Data) -> Bool { ((try? PDFObjectFile(d))?.pages().first?.contents.count ?? 0) > 1 }

    // MARK: Alignment

    static func alignments(_ c: Checker, _ dir: URL) throws {
        c.section("how lines are set")
        func alignment(_ data: Data, _ text: String) throws -> PDFTextAlignment? {
            let s = try PDFEditTests.session(data, "align.pdf", dir)
            return s.find(text).first.flatMap { s.placement($0)?.alignment }
        }
        func at(_ x: Double, _ y: Double, _ t: String, size: Double = 10) -> String { "BT /F1 \(PDFNumber.format(size)) Tf \(PDFNumber.format(x)) \(PDFNumber.format(y)) Td (\(t)) Tj ET\n" }
        func right(_ x: Double, _ y: Double, _ t: String) -> String { at(x - T.helvetica(t, 10), y, t) }
        // No borders: a column of numbers by their right edges, and paragraphs left.
        let columns = T.page(at(72, 700, "Item") + right(300, 700, "Amount") + at(72, 680, "Bolts") + right(300, 680, "8 632.79") + at(72, 660, "Nuts") + right(300, 660, "12.00")
                             + at(72, 640, "Washers, plain") + right(300, 640, "1 024.50"))
        c.check(try alignment(columns, "8 632.79") == .right && alignment(columns, "12.00") == .right && alignment(columns, "Washers") == .left && alignment(columns, "Bolts") == .left,
                "no borders: numbers by the edge they share, words left")
        let s = try PDFEditTests.session(columns, "columns.pdf", dir)
        if let id = s.find("12.00").first {
            try s.setText("100 112.00", for: id)
            let a = T.shown(s.candidateData, in: CGRect(x: 200, y: 655, width: 200, height: 15))
            c.check(a.text == "100112.00" && abs(a.maxX - 300) < 0.05, "no borders: the column keeps its right edge (\(PDFNumber.format(a.maxX)))")
        }
        let para = T.page(at(72, 700, "The quick brown fox jumps over the lazy dog and runs") + at(72, 686, "into the woods, where it finds a quiet place to rest") + at(72, 672, "until the evening."))
        c.check(try alignment(para, "The quick") == .left && alignment(para, "until") == .left, "a paragraph is set to the left")
        let dates = T.page(at(72, 700, "12.05.2026") + at(72, 686, "13.05.2026") + at(72, 672, "14.05.2026"))
        c.check(try alignment(dates, "13.05") == .left, "numbers of one width on their own: left")
        let years = T.page(at(72, 700, "2019") + at(72, 686, "Year") + at(72, 672, "Last year"))
        c.check(try alignment(years, "2019") == .left, "a number among words set left is left")
        let heads = T.page(at(297.5 - T.helvetica("Annual report", 10) / 2, 780, "Annual report") + at(297.5 - T.helvetica("of the society", 10) / 2, 766, "of the society") + at(72, 700, "First line of text that is set to the left"))
        c.check(try alignment(heads, "Annual") == .centre && alignment(heads, "society") == .centre && alignment(heads, "First") == .left, "centred headings")
        // In a cell.
        for (text, x, want) in [("8 632.79", 198 - T.helvetica("8 632.79", 10), PDFTextAlignment.right), ("Widgets", 102.5, .left),
                                ("Widgets", 150 - T.helvetica("Widgets", 10) / 2, .centre), ("42", 103, .left), ("Sum", 197 - T.helvetica("Sum", 10), .right)] {
            let a = try alignment(T.cell(at(x, 505, text)), text)
            c.check(a == want, "in a cell: “\(text)” at \(PDFNumber.format(x)) is \(a?.rawValue ?? "?")")
        }
        // Running text, however it is set, never slides: justified and indented, a list, a contents list, a grid behind it.
        func words(_ x: Double, _ y: Double, _ t: String, to right: Double) -> String {
            let n = t.filter { $0 == " " }.count
            return "BT /F1 10 Tf \(n > 0 ? PDFNumber.format((right - x - T.helvetica(t, 10)) / Double(n)) : "0") Tw \(PDFNumber.format(x)) \(PDFNumber.format(y)) Td (\(t)) Tj 0 Tw ET\n"
        }
        let just = T.page(words(100, 700, "The parties agree that all of the goods named below are delivered free", to: 420) + words(72, 686, "of charge to the address of the buyer and that the seller bears the cost of", to: 420)
                          + words(72, 672, "their insurance until they are unloaded there. The buyer inspects them on", to: 420) + at(72, 658, "the day they arrive.")
                          + words(100, 644, "A second paragraph begins here, indented as the first one was and as wide", to: 420) + at(72, 630, "as it is."))
        for t in ["The parties", "of charge", "their insurance", "the day", "A second", "as it is"] { c.check(try alignment(just, t) == .left, "justified: “\(t)…” stays left") }
        let toc = T.page([("1 Introduction", 72.0, "3"), ("1.1 Scope", 90, "3"), ("1.2 Terms used here", 90, "4"), ("2 Method", 72, "7"), ("2.1 The first part", 90, "7"), ("2.1.1 Detail", 108, "9")].enumerated().map { i, e -> String in
            let y = 700 - Double(i) * 16, dots = String(repeating: ".", count: Int((400 - e.1 - T.helvetica(e.0, 10)) / 2.78) - 2)
            return at(e.1, y, e.0) + at(400 - T.helvetica(dots, 10), y, dots) + right(420, y, e.2)
        }.joined())
        let stoc = try PDFEditTests.session(toc, "toc.pdf", dir)
        if let id = stoc.find("1.1 Scope").first, let line = stoc.line(id) {
            try stoc.setText(line.text.replacingOccurrences(of: "Scope", with: "Scope and limits"), for: id)
            let l = T.shown(stoc.candidateData, in: CGRect(x: 60, y: 680, width: 500, height: 12))
            c.check(abs(l.maxX - 420) < 0.05 && abs(l.minX - 90) < 0.05 && stoc.info(id)?.overflowMessage != nil, "contents list: the title stays, its page number too (\(PDFNumber.format(l.minX))…\(PDFNumber.format(l.maxX)))")
        }
        let grid = T.page((0..<30).map { "0.3 w \($0 * 17) 300 m \($0 * 17) 800 l S\n" }.joined() + "BT /F1 10 Tf 130 500 Td (Highest) Tj ET BT /F1 10 Tf 167 500 Td (value) Tj ET BT /F1 10 Tf 195 500 Td (reached in June) Tj ET")
        let sgrid = try PDFEditTests.session(grid, "grid.pdf", dir)
        c.check(sgrid.find("Highest value reached in June").count == 1, "a grid behind words doesn’t split them (\(sgrid.lines(page: 0).map(\.text)))")
        if let id = sgrid.find("Highest").first {
            try sgrid.setText("Highest value reached in June 2024", for: id)
            c.check(abs((sgrid.info(id)?.origin.x ?? 0) - 130) < 0.05 && sgrid.info(id)?.overflowMessage == nil, "nor does it hold them")
            try sgrid.setOffset(CGVector(dx: 1, dy: 0), for: id)
            c.check(sgrid.info(id)?.overflowMessage == nil, "nor warn when they’re moved")
        }
        // A number at the right of the page with its label beside it grows to the free side when it reaches the label.
        let totals = T.page([("Subtotal", "8 632.79"), ("VAT 20 %", "726.56"), ("Shipping and handling", "15.00"), ("Total", "9 374.35")].enumerated().map { i, e in
            at(400, 300 - Double(i) * 16, e.0) + right(540, 300 - Double(i) * 16, e.1) }.joined())
        let st = try PDFEditTests.session(totals, "totals.pdf", dir)
        if let id = st.find("15.00").first {
            try st.setText("12 115.00", for: id)
            let t = T.shown(st.candidateData, in: CGRect(x: 390, y: 265, width: 200, height: 12))
            c.check(st.placement(id)?.alignment == .right && t.text == "Shippingandhandling12115.00" && t.overlap < 0.05, "totals: “\(t.text)”, not over its label")
            try st.setText("115.00", for: id)
            c.check(abs(T.shown(st.candidateData, in: CGRect(x: 500, y: 265, width: 90, height: 12)).maxX - 540) < 0.05, "totals: the right edge while there’s room")
        }
        // A column of numbers under a heading set left over the widest of them.
        let wideNumbers = T.page(at(540 - T.helvetica("9 100.00", 10), 320, "Amount") + ["9 100.00", "1 024.00", "80.00", "1 300.00", "512.40"].enumerated().map { right(540, 300 - Double($0.offset) * 16, $0.element) }.joined())
        for t in ["9 100.00", "1 024.00", "80.00"] { c.check(try alignment(wideNumbers, t) == .right, "numbers go by the numbers of their column: \(t)") }
        // A page border is no cell for a paragraph; an indented row isn't set to the right.
        let bordered = T.page("1 w 40 40 515 760 re S " + at(100, 700, "Some are thought own by those who") + at(72, 686, "made them and others by those who found") + at(72, 672, "them lying about, which is a different") + at(72, 658, "thing."))
        c.check(try alignment(bordered, "Some are") == .left && alignment(bordered, "thing") == .left, "a page border: paragraphs stay left")
        let indented = T.page("0.5 w " + [100.0, 250].map { "\($0) 400 m \($0) 500 l S " }.joined() + (0...5).map { "100 \(500 - $0 * 20) m 250 \(500 - $0 * 20) l S " }.joined()
                              + ["Indicator", "Revenue", "", "Costs", "Profit"].enumerated().filter { !$0.element.isEmpty }.map { at(104, 486 - Double($0.offset) * 20, $0.element) }.joined() + at(245 - T.helvetica("of which: domestic buyers", 10), 446, "of which: domestic buyers"))
        c.check(try alignment(indented, "of which") == .left, "an indented row in a column set left stays left")
        // Wrapped words in a cell: the edge they share says left, though the first line nearly fills it.
        let wrapped = T.cell(at(103, 525, "A description that") + at(103, 513, "wraps onto three") + at(103, 501, "lines"))
        c.check(try alignment(wrapped, "A description") == .left && alignment(wrapped, "lines") == .left, "words wrapped in a cell are set to the left")
        // Longer text in a cell moves into the space at its other side before it crosses a border.
        let near = T.cell(at(106, 505, "A fairly wide val"))
        let sn = try PDFEditTests.session(near, "near.pdf", dir)
        if let id = sn.find("A fairly").first {
            try sn.setText("A fairly wide value Mi", for: id)
            let a = T.shown(sn.candidateData, in: CGRect(x: 60, y: 495, width: 200, height: 30))
            c.check(a.minX > 100 && a.maxX < 199.5 && a.minX < 106 && sn.info(id)?.overflowMessage == nil, "fits its cell: moved into the space on its left (\(PDFNumber.format(a.minX))…\(PDFNumber.format(a.maxX)))")
            try sn.setText("A fairly wide value that cannot fit", for: id)
            let b = T.shown(sn.candidateData, in: CGRect(x: 60, y: 495, width: 400, height: 30))
            c.check(abs(b.minX - 106) < 0.05 && (sn.info(id)?.overflow ?? 0) > 20, "doesn't fit: keeps its left edge, says “\(sn.info(id)?.overflowMessage ?? "nothing")”")
            _ = try sn.save()
        }
        // Rotated pages and text: the same, along the text's own direction.
        let w = T.helvetica("8 632.79", 10)
        for (what, rotate, matrix, frame) in [("a page turned 90°", 90, "0 1 -1 0 500", "0 g 480 99.5 60 1 re f 480 199.5 60 1 re f"),
                                              ("text turned 180°", 0, "-1 0 0 -1", "0 g 99.5 480 1 60 re f 199.5 480 1 60 re f")] {
            let place = rotate == 90 ? "\(matrix) \(PDFNumber.format(197 - w)) Tm" : "\(matrix) \(PDFNumber.format(103 + w)) 510 Tm"
            let t = T.page("\(frame)\nBT /F1 10 Tf \(place) (8 632.79) Tj ET", rotate: rotate)
            let sr = try PDFEditTests.session(t, "turned.pdf", dir)
            guard let id = sr.find("8 632.79").first else { c.check(false, "\(what): line found"); continue }
            let q0 = sr.line(id)!.quad
            try sr.setText("18 632.79", for: id)
            let q1 = sr.info(id)!.quad
            c.check(sr.placement(id)?.alignment == .right && hypot(q0[1].x - q1[1].x, q0[1].y - q1[1].y) < 0.05 && hypot(q0[0].x - q1[0].x, q0[0].y - q1[0].y) > 4,
                    "\(what): set to the right, its end stays")
            _ = try sr.save()
        }
    }

    // MARK: Moving

    static func moving(_ c: Checker, _ dir: URL) throws {
        c.section("moving a line")
        let data = T.quartz()
        let s = try PDFEditTests.session(data, "move.pdf", dir)
        let um = UndoManager()
        um.groupsByEvent = false
        s.undoManager = um
        func step(_ body: () throws -> Void) rethrows { um.beginUndoGrouping(); defer { um.endUndoGrouping() }; try body() }
        guard let id = line(s, 1, 4) else { c.check(false, "line found"); return }
        let q0 = s.line(id)!.quad, before = T.shown(data, in: box(1, 4))
        func at() -> CGPoint { let q = s.info(id)!.quad; return CGPoint(x: q[0].x - q0[0].x, y: q[0].y - q0[0].y) }
        func near(_ p: CGPoint, _ x: Double, _ y: Double) -> Bool { abs(p.x - x) < 0.02 && abs(p.y - y) < 0.02 }
        // Only moved.
        try step { try s.setOffset(CGVector(dx: -6.5, dy: 2.25), for: id) }
        c.check(near(at(), -6.5, 2.25) && s.info(id)?.isEdited == true && s.info(id)?.hasTextChange == false && s.info(id)?.isMoved == true, "moved by −6.5, 2.25 (\(at()))")
        c.check(s.statusText == "1 change on 1 page" && um.undoActionName == "Move Text" && s.pagesWithChanges == [0], "one change, “Move Text”, nothing about replaced text: “\(s.statusText)”")
        var d = s.candidateData
        let a = T.shown(d, in: CGRect(x: 300, y: T.ys[2], width: 160, height: 24))
        c.check(a.text.hasSuffix("8632.79") && abs(a.maxX - before.maxX + 6.5) < 0.02, "every piece moved alike")
        c.check(T.shown(d, in: box(2, 4)).text == "1024.00" && PDFEditTests.pixelDiff(data, d, page: 0, outside: [box(1, 4)]) == 0, "nothing else changed")
        // Moved and edited, in either order; the edit keeps the line where it was moved to.
        try step { try s.setText("18 632.79", for: id) }
        d = s.candidateData
        let b = T.shown(d, in: box(1, 4))
        c.check(b.text == "18632.79" && abs(b.maxX - before.maxX + 6.5) < 0.02 && abs(b.baseline - before.baseline - 2.25) < 0.01 && s.statusText.hasPrefix("1 change on 1 page"),
                "edited after moving: right edge kept where it was moved to")
        let saved = try Data(contentsOf: try s.save())
        let z = T.shown(saved, in: box(1, 4))
        c.check(z.text == "18632.79" && abs(z.maxX - before.maxX + 6.5) < 0.02 && abs(z.baseline - before.baseline - 2.25) < 0.01, "the moved position is what's saved")
        c.check(T.read(saved, in: box(1, 4).insetBy(dx: 1, dy: 2)) == "18632.79" && saved.prefix(data.count) == data, "and reads back, as an update after the original")
        // The saved file opens again and can be edited and moved on.
        let again = try PDFEditTests.session(saved, "again.pdf", dir)
        if let id2 = line(again, 1, 4) {
            c.check(again.line(id2)?.text == "18 632.79", "reopened: reads “\(again.line(id2)?.text ?? "")”")
            try again.setText("218 632.79", for: id2)
            try again.setOffset(CGVector(dx: 3, dy: 0), for: id2)
            let d2 = try Data(contentsOf: try again.save())
            let y = T.shown(d2, in: box(1, 4))
            c.check(y.text == "218632.79" && y.overlap < 0.05 && abs(y.maxX - z.maxX - 3) < 0.02, "reopened: edited and moved again")
        } else { c.check(false, "reopened: line found") }
        // Undo and redo, Reset, Revert.
        um.undo(); c.check(near(at(), -6.5, 2.25) && s.info(id)?.text == "8 632.79", "undo: the typing, the move stays")
        um.undo(); c.check(s.edits.isEmpty && s.candidateData == data, "undo: the move, byte for byte")
        um.redo(); um.redo(); c.check(s.info(id)?.text == "18 632.79" && s.offset(of: id) == CGVector(dx: -6.5, dy: 2.25), "redo: both")
        try step { try s.setOffset(.zero, for: id) }
        c.check(!s.info(id)!.isMoved && s.info(id)!.hasTextChange, "Reset puts it back and keeps the typing")
        try step { try s.setOffset(CGVector(dx: 4, dy: 0), for: id) }
        try step { s.revert(id) }
        c.check(s.edits.isEmpty && s.candidateData == data, "Revert takes back the typing and the move")
        um.undo(); c.check(s.info(id)?.text == "18 632.79" && s.offset(of: id).dx == 4, "undo brings both back")
        // Deleting a moved line; a deleted line can't be moved.
        try step { try s.deleteLine(id) }
        c.check(T.shown(s.candidateData, in: rowBox(1)).text.contains("8632.79БезНДС"), "deleting a moved line")
        do { try s.setOffset(CGVector(dx: 9, dy: 9), for: id); c.check(false, "a deleted line isn't moved") } catch { c.check(true, "a deleted line isn't moved: \(error.localizedDescription)") }
        um.undo()
        s.undoManager = nil
        // Kept on the page.
        try s.setOffset(CGVector(dx: 5000, dy: -5000), for: id)
        let onPage = PDFEditGeometry.bounds(s.info(id)!.quad)
        c.check(onPage.maxX <= 595.01 && onPage.minY >= -0.01, "kept on the page (\(onPage.integral))")
        _ = try s.save()
        let hello = try PDFEditTests.session(T.page("BT /F1 12 Tf 72 700 Td (Hello) Tj ET"), "hello.pdf", dir)
        if let h = hello.find("Hello").first {
            try hello.setOffset(CGVector(dx: 1000, dy: 0), for: h)
            try hello.setText("Hello, longer", for: h)
            c.check((hello.info(h)?.overflow ?? 0) > 5, "moved to the page's edge and then made longer: says it runs over (“\(hello.info(h)?.overflowMessage ?? "nothing")”)")
        }
        try s.setOffset(CGVector(dx: Double.nan, dy: 1), for: id)
        c.check(s.offset(of: id).dx.isFinite, "a nonsense offset is ignored")
        // Moved onto other text: it still saves, and says nothing is too wide.
        s.revert(id)
        try s.setOffset(CGVector(dx: 0, dy: -24), for: id)
        c.check(s.info(id)?.overflowMessage == nil, "moved onto other text: no “too wide”")
        _ = try s.save()
        c.check(true, "moved onto other text: saved")
        try s.setOffset(CGVector(dx: 60, dy: 0), for: id)
        c.check(s.info(id)?.overflowMessage == nil, "moved over a border: your choice, no warning")
        s.revert(id)
        // Restyled and moved.
        var st = s.style(of: id)!
        st.fontName = "Arial-BoldMT"
        try s.setStyle(st, for: id)
        let r0 = T.shown(s.candidateData, in: box(1, 4))
        try s.setOffset(CGVector(dx: -10, dy: 1), for: id)
        let r1 = T.shown(s.candidateData, in: box(1, 4))
        c.check(r1.text == "8632.79" && abs(r1.maxX - r0.maxX + 10) < 0.02 && abs(r1.baseline - r0.baseline - 1) < 0.01, "restyled text moves too")
        _ = try s.save()
        // Turned, slanted and mirrored text, spacing, rise, ' and ", and a page turned 270°.
        let odd = T.page("""
        BT /F1 14 Tf 0.866 0.5 -0.5 0.866 300 300 Tm (Tilted text) Tj ET
        BT /F2 14 Tf 1 0 0.3 1 72 600 Tm 2 Ts 80 Tz 0.4 Tc (Slanted) Tj ( words) Tj 0 Ts 100 Tz 0 Tc ET
        q 1 0 0 -1 0 1000 cm BT /F1 14 Tf 1 0 0 -1 72 500 Tm (Flipped twice) Tj ET Q
        BT /F1 12 Tf 14 TL 72 400 Td (First) Tj (Second) ' 2 1 (Third) " ET
        BT 10 0 0 10 72 200 Tm /F1 1 Tf (Sized by its matrix) Tj ET
        """, rotate: 270)
        let so = try PDFEditTests.session(odd, "odd.pdf", dir)
        for text in ["Tilted text", "Slanted words", "Flipped twice", "Second", "Third", "Sized by its matrix"] {
            guard let k = so.find(text).first else { c.check(false, "odd: “\(text)” found"); continue }
            let was = so.info(k)!.origin
            try so.setOffset(CGVector(dx: 11, dy: -7), for: k)
            let now = so.info(k)!.origin
            let off = hypot(now.x - was.x - 11, now.y - was.y + 7)
            c.check(off < 0.01, "“\(text)” moves by exactly that much (\(PDFNumber.format(Double(off))) pt off)")
        }
        if let first = so.find("First").first { c.check(so.info(first)!.quad == so.line(first)!.quad, "and what is set from it doesn't move with it") }
        _ = try so.save()
        c.check(true, "odd text: saved through the gate")
        // Text in a form drawn on two pages: on this page, or on all.
        let shared = PDFEditUITests.sharedFormPDF()
        let sf = try PDFEditTests.session(shared, "form.pdf", dir)
        if let k = sf.find("Shared footer").first {
            try sf.setOffset(CGVector(dx: 20, dy: 5), for: k)
            let d1 = sf.candidateData
            let foot = CGRect(x: 60, y: 30, width: 200, height: 30)
            c.check(abs(T.shown(d1, page: 0, in: foot).minX - 92) < 0.5 && abs(T.shown(d1, page: 1, in: foot).minX - 72) < 0.5, "shared text: moved on this page only")
            try sf.setScope(.allPages, for: k)
            let d2 = sf.candidateData
            c.check(abs(T.shown(d2, page: 1, in: foot).minX - 92) < 0.5, "shared text: moved on all pages")
            _ = try sf.save()
        }
        // Words in a scan: covered where they were, drawn where they go.
        let scan = try PDFEditTests.session(PDFEditTests.scannedTextPDF(), "scan.pdf", dir)
        if let k = scan.find("Scanned words").first {
            let was = PDFEditGeometry.bounds(scan.line(k)!.quad)
            try scan.setOffset(CGVector(dx: 0, dy: -60), for: k)
            let out = try Data(contentsOf: try scan.save())
            let here = PDFEditTests.pixels(out, page: 0, in: was).min() ?? 0, there = PDFEditTests.pixels(out, page: 0, in: was.offsetBy(dx: 0, dy: -60)).min() ?? 255
            c.check(here > 120 && there < 120, "scanned words: gone from there (\(here)), drawn here (\(there))")
        } else { c.check(false, "scan: line found") }
        // Read-only documents, and the command line.
        let cert = try PDFEditTests.session(PDFEditTests.signedPDF(certified: true), "cert.pdf", dir)
        if let k = cert.find("Signed").first {
            do { try cert.setOffset(CGVector(dx: 5, dy: 0), for: k); c.check(false, "certified: not moved") } catch { c.check(cert.edits.isEmpty, "certified: not moved") }
        }
        let input = dir.appendingPathComponent("cli.pdf")
        try data.write(to: input)
        let out = try PDFEditTool.run(input, options: ["edits": ##"[{"page":1,"find":"1 024.00","replace":"11 024.00","dx":-4,"dy":2},{"page":1,"move":"512.00","dx":-8}]"##]) { _ in }
        let cli = try Data(contentsOf: out)
        let o1 = T.shown(data, in: box(2, 4)), o2 = T.shown(cli, in: box(2, 4)), p1 = T.shown(data, in: box(2, 3)), p2 = T.shown(cli, in: box(2, 3))
        c.check(o2.text == "11024.00" && abs(o2.maxX - o1.maxX + 4) < 0.06 && abs(o2.baseline - o1.baseline + 2) < 0.01 && abs(p2.maxX - p1.maxX + 8) < 0.06, "CLI: dx and dy (down), with a replacement and alone")
        do { _ = try PDFEditTool.run(input, options: ["edits": #"[{"page":1,"move":"512.00"}]"#]) { _ in }; c.check(false, "CLI: move needs dx or dy") }
        catch { c.check(error.localizedDescription.contains("dx"), "CLI: \(error.localizedDescription)") }
    }
}
#endif
