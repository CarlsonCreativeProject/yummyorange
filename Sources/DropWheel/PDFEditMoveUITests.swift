#if DEBUG
import AppKit
import PDFKit

/// Moving a line in the Edit PDF window, driven as a person would, and typing in a right-aligned cell (part of
/// `--selftest pdf-edit-ui` and `pdf-edit-table`).
extension PDFEditUITests {
    static func movingLines(_ c: Checker, _ dir: URL) throws {
        c.section("the window: typing in a cell, and moving a line")
        let data = PDFEditTables.quartz()
        let url = dir.appendingPathComponent("window.pdf")
        try data.write(to: url)
        let d = try Driver(url)
        let ctl = d.controller, canvas = d.canvas, session = d.session
        guard let id = PDFEditTableTests.line(session, 1, 4), let other = PDFEditTableTests.line(session, 2, 4) else { c.check(false, "cells found"); return }
        let home = session.line(id)!
        let endX = canvas.viewPoint(home.quad[1]).x
        func textEnd() -> CGFloat {
            guard let tv = canvas.editor?.textView, let lm = tv.layoutManager, let tc = tv.textContainer else { return 0 }
            return tv.convert(CGPoint(x: lm.usedRect(for: tc).maxX, y: 0), to: canvas).x
        }
        func handle() -> PDFEditMoveHandle? { canvas.moveHandle.flatMap { $0.isHidden ? nil : $0 } }
        func handleEvent(_ t: NSEvent.EventType, _ p: CGPoint, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.mouseEvent(with: t, location: canvas.convert(p, to: nil), modifierFlags: flags, timestamp: 0, windowNumber: d.window.windowNumber,
                               context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        func dragHandle(_ dx: CGFloat, _ dy: CGFloat, _ flags: NSEvent.ModifierFlags = [], release: Bool = true) {
            guard let h = handle() else { return }
            let p = CGPoint(x: h.frame.midX, y: h.frame.midY)
            h.mouseDown(with: handleEvent(.leftMouseDown, p))
            for k in 1...4 { h.mouseDragged(with: handleEvent(.leftMouseDragged, CGPoint(x: p.x + dx * CGFloat(k) / 4, y: p.y + dy * CGFloat(k) / 4), flags)) }
            if release { h.mouseUp(with: handleEvent(.leftMouseUp, CGPoint(x: p.x + dx, y: p.y + dy))) }
        }
        func isAt(_ o: CGVector, _ x: CGFloat, _ y: CGFloat) -> Bool { abs(o.dx - x) < 0.011 && abs(o.dy - y) < 0.011 }

        // Typing: the text grows to the left, away from the border, and is applied just where it was typed.
        c.check(handle() == nil, "no handle before anything is selected")
        for zoom: CGFloat in [1, 2] {
            canvas.setZoom(zoom)
            canvas.scrollToVisible(canvas.viewBounds(.line(id), grow: 120))
            d.click(d.point(id))
            let end = canvas.viewPoint(home.quad[1]).x
            c.check(canvas.editor?.lineID == id && abs(textEnd() - end) < 0.75, "\(Int(zoom * 100))%: the editor ends at the value's right edge (\(String(format: "%.2f", textEnd() - end)))")
            canvas.editor?.textView.insertText("1 23", replacementRange: NSRange(location: 0, length: 0))
            c.check(d.editorText == "1 238 632.79" && abs(textEnd() - end) < 0.75, "\(Int(zoom * 100))%: and still does while digits are typed in front (\(String(format: "%.2f", textEnd() - end)))")
            if let h = handle(), let ed = canvas.editor {
                let q = PDFEditCanvas.bounds(canvas.editorQuad(ed, grow: 2))
                let disc = h.frame.insetBy(dx: 4, dy: 4)
                c.check(h.frame.width >= 28 && !disc.intersects(q) && !canvas.otherText(than: id).contains { $0.intersects(disc) } && canvas.visibleRect.contains(disc),
                        "\(Int(zoom * 100))%: the move handle sits beside the line, over no other text, 28 pt to press")
            } else { c.check(false, "\(Int(zoom * 100))%: the move handle shows while typing") }
            d.escape(); d.escape()
        }
        canvas.setZoom(1)
        d.click(d.point(id))
        canvas.editor?.textView.insertText("1", replacementRange: NSRange(location: 0, length: 0))
        let typedAt = textEnd()
        // Dragging the handle applies the typing, then moves the line: its words follow the pointer.
        dragHandle(-12, 6, release: false)
        c.check(canvas.editor == nil && session.info(id)?.text == "18 632.79" && canvas.lineDrag?.moved == true && ctl.undo.undoActionName == "Edit Text",
                "pressing the handle applies the typing")
        c.check(abs(canvas.lineDrag!.now.dx + 12) < 0.02 && abs(canvas.lineDrag!.now.dy + 6) < 0.02 && session.offset(of: id) == .zero, "the line follows the pointer; nothing is changed until it's let go")
        let drawn = canvas.bitmapImageRepForCachingDisplay(in: canvas.pageFrame).map { rep -> NSBitmapImageRep in canvas.cacheDisplay(in: canvas.pageFrame, to: rep); return rep }
        if let dir = ProcessInfo.processInfo.environment["PDFEDIT_DUMP"], let png = drawn?.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("dragging.png"))
        }
        // Its ink is where it was dragged to, and gone from where it was.
        func inkAt(_ o: CGVector) -> Int {
            let b = PDFEditCanvas.bounds(canvas.viewQuad(home.quad.map { CGPoint(x: $0.x + o.dx, y: $0.y + o.dy) })).insetBy(dx: 2, dy: 5)
            guard let rep = canvas.bitmapImageRepForCachingDisplay(in: b) else { return -1 }
            canvas.cacheDisplay(in: b, to: rep)
            var n = 0
            for y in 0..<rep.pixelsHigh { for x in 0..<rep.pixelsWide where (rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)).map({ max($0.redComponent, $0.greenComponent, $0.blueComponent) < 0.4 }) == true { n += 1 } }
            return n
        }
        c.check(drawn != nil && inkAt(CGVector(dx: -12, dy: -6)) > 40, "the canvas draws the line where it is being dragged (\(inkAt(CGVector(dx: -12, dy: -6))) dark pixels)")
        d.escape()
        c.check(canvas.lineDrag == nil && session.offset(of: id) == .zero && canvas.selection == .line(id), "Esc while dragging puts it back")
        dragHandle(-12, 6)
        c.check(isAt(session.offset(of: id), -12, -6) && ctl.undo.undoActionName == "Move Text" && canvas.selection == .line(id) && canvas.editor == nil,
                "dragging the handle moves the line (“\(ctl.undo.undoActionName)”, \(session.offset(of: id)))")
        let q = session.info(id)!.quad
        c.check(abs(canvas.viewPoint(q[1]).x - endX + 12) < 0.1 && abs(typedAt - endX) < 0.75, "it lands where it was dropped")
        // Sideways it stays on its own baseline; ⇧ keeps it to one axis.
        d.command("z")
        dragHandle(-20, 3)
        c.check(isAt(session.offset(of: id), -20, 0), "dragged sideways it keeps its baseline (\(session.offset(of: id)))")
        dragHandle(4, 30, .shift)
        c.check(isAt(session.offset(of: id), -20, -30), "⇧ keeps a drag straight (\(session.offset(of: id)))")
        d.command("z"); d.command("z")
        c.check(session.offset(of: id) == .zero && canvas.flashView != nil, "⌘Z undoes each move and shows where")
        d.command("z", shift: true)
        c.check(isAt(session.offset(of: id), -20, 0), "⇧⌘Z moves it again")
        d.command("z")
        // A click on the handle selects the line for the arrow keys.
        if let h = handle() {
            let p = CGPoint(x: h.frame.midX, y: h.frame.midY)
            h.mouseDown(with: handleEvent(.leftMouseDown, p)); h.mouseUp(with: handleEvent(.leftMouseUp, p))
        }
        c.check(canvas.selection == .line(id) && canvas.editor == nil && d.window.firstResponder === canvas && session.offset(of: id) == .zero, "a click on the handle selects the line")
        // Arrow keys: 1 pt, ⇧ 10 pt; a burst is one undo step.
        let steps = ctl.undo.undoActionName
        d.key("\u{F702}", 123); d.key("\u{F702}", 123); d.key("\u{F701}", 125)
        c.check(isAt(session.offset(of: id), -2, -1), "← ← ↓ moves 2 pt left and 1 pt down (\(session.offset(of: id)))")
        d.key("\u{F703}", 124, .shift); d.key("\u{F700}", 126, .shift)
        c.check(isAt(session.offset(of: id), 8, 9), "⇧ moves 10 pt (\(session.offset(of: id)))")
        c.check(ctl.undo.undoActionName == "Move Text" && ctl.status.left.stringValue.hasPrefix("1 change on 1 page"), "“Move Text”; still one change")
        d.command("z")
        c.check(session.offset(of: id) == .zero && ctl.undo.undoActionName == steps && session.info(id)?.text == "18 632.79", "one ⌘Z undoes the burst, not the typing")
        d.command("z", shift: true)
        c.check(isAt(session.offset(of: id), 8, 9), "and ⇧⌘Z redoes it")
        d.key("\u{F702}", 123)
        c.check(isAt(session.offset(of: id), 7, 9), "a nudge after a redo is a step of its own")
        d.command("z")
        c.check(isAt(session.offset(of: id), 8, 9), "and undoes alone")
        d.command("z")
        // Tab still walks the lines; with nothing selected the arrows pick one.
        d.window.makeFirstResponder(canvas)
        canvas.select(.line(id))
        d.tab()
        c.check(canvas.selection != .line(id) && canvas.editor == nil && session.offset(of: id) == .zero, "Tab goes on to the next line")
        canvas.select(nil)
        d.key("\u{F701}", 125)
        c.check({ if case .line? = canvas.selection { return true }; return false }(), "↓ with nothing selected picks a line")
        // The selected line itself can be dragged; a click on it starts typing.
        canvas.select(.line(other))
        let p = d.point(other)
        d.drag(p, CGPoint(x: p.x - 15, y: p.y + 10))
        c.check(isAt(session.offset(of: other), -15, -10) && canvas.editor == nil, "the selected line can be dragged by its text")
        d.click(d.point(other))
        c.check(canvas.editor?.lineID == other && abs(textEnd() - canvas.viewPoint(session.info(other)!.quad[1]).x) < 0.75, "a click on it types, where it is now")
        d.escape()
        // A press and drag on a line that isn't selected still opens it for typing, and doesn't move it.
        guard let left = PDFEditTableTests.line(session, 1, 1) else { return }
        d.drag(d.point(left, at: 0.2), CGPoint(x: d.point(left, at: 0.2).x + 40, y: d.point(left).y + 10))
        c.check(canvas.editor?.lineID == left && session.offset(of: left) == .zero, "a drag across a line that isn't selected doesn't move it")
        d.escape()
        // The inspector: X and Y, Reset.
        canvas.select(.line(other))
        let ins = ctl.inspector
        c.check(ins.sections == ["Text", "Style", "Position", "Spacing", "Saving"] && ins.positionX.doubleValue == -15 && ins.positionY.doubleValue == 10 && ins.resetButton?.isEnabled == true,
                "inspector: Position shows −15, 10 (down), Reset on")
        c.check(ins.spacingButtons[.fit]?.isEnabled == false, "inspector: spacing waits for a change of text")
        ins.positionX.doubleValue = 2.5
        ins.positionX.sendAction(ins.positionX.action, to: ins.positionX.target)
        c.check(isAt(session.offset(of: other), 2.5, -10), "inspector: typing X moves it (\(session.offset(of: other)))")
        ins.stepperY.doubleValue += 1
        ins.stepperY.sendAction(ins.stepperY.action, to: ins.stepperY.target)
        c.check(isAt(session.offset(of: other), 2.5, -11) && ins.positionY.doubleValue == 11, "inspector: the stepper goes 1 pt down")
        ins.resetButton?.performClick(nil)
        c.check(session.offset(of: other) == .zero && ins.resetButton?.isEnabled == false && ins.positionX.doubleValue == 0, "inspector: Reset")
        d.command("z")
        c.check(isAt(session.offset(of: other), 2.5, -11) && ins.positionY.doubleValue == 11, "inspector: ⌘Z shows the position again")
        ctl.perform("") { session.revert(other) }
        // VoiceOver.
        canvas.select(.line(id))
        let spoken = (canvas.accessibilityChildren() ?? []).compactMap { $0 as? PDFEditMoveHandle }.first
        c.check(spoken?.accessibilityLabel() == "Move text" && spoken?.accessibilityRole() == .button && spoken?.accessibilityCustomActions()?.map(\.name) == ["Move Left", "Move Right", "Move Up", "Move Down"],
                "VoiceOver: “Move text”, with actions for each direction")
        _ = spoken?.accessibilityCustomActions()?.first { $0.name == "Move Right" }?.handler?()
        c.check(isAt(session.offset(of: id), 1, 0), "VoiceOver: Move Right")
        d.command("z")
        // Added text nudges too; other modes have no handle.
        ctl.perform("") { _ = try session.addText("Stamp", page: 0, at: CGPoint(x: 100, y: 300), style: PDFTextStyle()) }
        guard let added = session.addedTexts.first?.id else { c.check(false, "added text"); return }
        canvas.select(.added(added))
        d.window.makeFirstResponder(canvas)
        d.key("\u{F703}", 124); d.key("\u{F700}", 126)
        c.check(session.addedTexts.first.map { abs($0.origin.x - 101) < 0.01 && abs($0.origin.y - 301) < 0.01 } == true, "arrow keys move added text too")
        ctl.perform("") { session.removeAddedText(added) }
        canvas.select(.line(id))
        c.check(handle() != nil, "the handle shows for a selected line")
        ctl.setMode(.highlight)
        c.check(handle() == nil, "not while highlighting")
        ctl.setMode(.editText)
        // Saved where it was put.
        canvas.select(.line(id))
        d.window.makeFirstResponder(canvas)
        d.key("\u{F702}", 123, .shift)
        let area = PDFEditTableTests.box(1, 4)
        d.command("s")
        if let out = ctl.savedURL, let saved = try? Data(contentsOf: out) {
            let was = PDFEditTables.shown(data, in: area), now = PDFEditTables.shown(saved, in: area)
            c.check(now.text == "18632.79" && abs(now.maxX - was.maxX + 10) < 0.06 && now.overlap < 0.05, "⌘S saves it where it was moved to (“\(now.text)”, \(PDFNumber.format(now.maxX - was.maxX)) pt)")
        } else { c.check(false, "⌘S: saved (\(ctl.lastError ?? "no error"))") }

        // The handle: never over another cell's value, with its line while scrolling and zooming.
        let again = dir.appendingPathComponent("again.pdf")
        try data.write(to: again)
        let w = try Driver(again)
        let wc = w.canvas
        func where_() -> CGRect? { wc.moveHandle.flatMap { $0.isHidden ? nil : $0.frame.insetBy(dx: 4, dy: 4) } }
        for zoom: CGFloat in [0.75, 1, 1.5, 2] {
            wc.setZoom(zoom)
            var over: [String] = [], taken: [String] = []
            for l in wc.lines() {
                let k = PDFLineID(page: 0, line: l.index)
                wc.scrollToVisible(wc.viewBounds(.line(k), grow: 100))
                wc.select(.line(k))
                guard let disc = where_() else { over.append("no handle: \(l.text)"); continue }
                for o in wc.lines() where o.index != l.index {
                    let b = wc.viewBounds(.line(PDFLineID(page: 0, line: o.index)))
                    if b.intersects(disc.insetBy(dx: 1, dy: 1)) { over.append("\(l.text) over \(o.text)") }
                    if wc.moveHandle?.hitTest(CGPoint(x: b.midX, y: b.midY)) != nil { taken.append("\(l.text) takes \(o.text)") }
                }
            }
            c.check(over.isEmpty && taken.isEmpty, "handle at \(Int(zoom * 100))%: beside every line, over no other, taking no other's clicks \(over) \(taken)")
        }
        if let k = PDFEditTableTests.line(w.session, 1, 4) {
            wc.setZoom(4)
            wc.select(.line(k), reveal: true)
            for dx in [-200.0, 0, 120] {
                wc.scroll(CGPoint(x: wc.viewBounds(.line(k)).minX + dx - 20, y: wc.viewBounds(.line(k)).minY - 120))
                if wc.viewBounds(.line(k)).intersects(wc.visibleRect) {
                    c.check(where_().map { wc.visibleRect.contains($0) && !$0.intersects(wc.viewBounds(.line(k)).insetBy(dx: 1, dy: 1)) } == true, "handle at 400%, scrolled by \(dx): in sight, beside the words")
                }
            }
            wc.scroll(CGPoint(x: 0, y: wc.bounds.height - wc.visibleRect.height))
            c.check(where_() == nil, "handle: gone while its line is out of sight")
            wc.scrollToVisible(wc.viewBounds(.line(k), grow: 60))
            c.check(where_() != nil, "and back with it")
            wc.setZoom(1)
            wc.scrollToVisible(wc.viewBounds(.line(k), grow: 60))
            // A small vertical move made before survives a sideways drag, with and without ⇧.
            w.window.makeFirstResponder(wc)
            wc.select(.line(k))
            w.key("\u{F701}", 125); w.key("\u{F701}", 125); w.key("\u{F701}", 125)
            func pull(_ dx: CGFloat, _ dy: CGFloat, straight: Bool = false) {
                wc.beginLineDrag(k, at: .zero, fromHandle: true)
                wc.dragLine(to: CGPoint(x: dx / 2, y: dy / 2), straight: straight)
                wc.dragLine(to: CGPoint(x: dx, y: dy), straight: straight)
                wc.endLineDrag(at: CGPoint(x: dx, y: dy))
            }
            pull(-20, 2)
            c.check(isAt(w.session.offset(of: k), -20, -3), "a sideways drag stays level where the line was (\(w.session.offset(of: k)))")
            pull(-10, 2, straight: true)
            c.check(isAt(w.session.offset(of: k), -30, -3), "⇧ too (\(w.session.offset(of: k)))")
            pull(8, -3.5)
            c.check(isAt(w.session.offset(of: k), -22, -3) || isAt(w.session.offset(of: k), -22, 0), "and is level again (\(w.session.offset(of: k)))")
            // Keys and undo in the middle of a drag.
            let at = w.session.offset(of: k)
            wc.beginLineDrag(k, at: .zero, fromHandle: true); wc.dragLine(to: CGPoint(x: 15, y: 25))
            w.key("\u{F702}", 123); w.key("\u{7f}", 51); w.key("\r", 36)
            c.check(wc.lineDrag?.moved == true && w.session.offset(of: k) == at && w.session.info(k)?.isDeleted == false && wc.editor == nil, "keys wait while a line is dragged")
            w.command("z")
            c.check(wc.lineDrag == nil, "⌘Z ends a drag")
            wc.endLineDrag(at: .zero)
            wc.select(.line(k))
            wc.beginLineDrag(k, at: .zero, fromHandle: true); wc.dragLine(to: CGPoint(x: 15, y: 25))
            wc.setZoom(1.5)
            c.check(wc.lineDrag == nil, "zooming ends a drag")
            wc.setZoom(1)
            // A burst that ends where it began leaves nothing to undo.
            w.controller.perform("") { w.session.revert(k) }
            w.controller.perform("") { try w.session.setText("9 999.99", for: k) }
            wc.select(.line(k))
            w.window.makeFirstResponder(wc)
            w.key("\u{F703}", 124); w.key("\u{F702}", 123)
            w.command("z")
            c.check(w.session.info(k)?.text == "8 632.79", "→ ← and ⌘Z undoes the typing, not nothing")
            w.command("z", shift: true)
            // A position typed but not applied isn't lost.
            let wi = w.controller.inspector
            func typePosition(_ f: NSTextField, _ v: String) {
                w.window.makeFirstResponder(f)
                (w.window.firstResponder as? NSTextView)?.selectAll(nil)
                (w.window.firstResponder as? NSTextView)?.insertText(v, replacementRange: NSRange(location: NSNotFound, length: 0))
            }
            wc.select(.line(k))
            typePosition(wi.positionX, "-5")
            wi.stepperY.doubleValue += 1
            wi.stepperY.sendAction(wi.stepperY.action, to: wi.stepperY.target)
            c.check(isAt(w.session.offset(of: k), -5, -1), "X typed, then Y's stepper: both (\(w.session.offset(of: k)))")
            typePosition(wi.positionX, "4")
            wi.stepperX.doubleValue += 1
            wi.stepperX.sendAction(wi.stepperX.action, to: wi.stepperX.target)
            c.check(isAt(w.session.offset(of: k), 5, -1), "X typed, then its stepper steps from it (\(w.session.offset(of: k)))")
            typePosition(wi.positionX, "-8")
            w.controller.setMode(.addText)
            c.check(isAt(w.session.offset(of: k), -8, -1), "X typed, then Add Text: applied")
            w.controller.setMode(.editText)
            wc.select(.line(k))
            typePosition(wi.positionY, "0")
            w.command("s")
            if let out = w.controller.savedURL, let saved = try? Data(contentsOf: out) {
                let now = PDFEditTables.shown(saved, in: area), was = PDFEditTables.shown(data, in: area)
                c.check(now.text == "9999.99" && abs(now.baseline - was.baseline) < 0.01 && abs(now.maxX - was.maxX + 8) < 0.06, "Y typed, then ⌘S: saved with it")
            } else { c.check(false, "⌘S with a typed position: saved (\(w.controller.lastError ?? "no error"))") }
        }
        // A restyled line has no Fit Width to offer.
        let only = dir.appendingPathComponent("only.pdf")
        try PDFEditTables.cell("BT /F1 10 Tf 103 505 Td (Fits its cell well) Tj ET").write(to: only)
        let o = try Driver(only)
        if let k = o.id("Fits its"), var st = o.session.style(of: k) {
            st.size = 20
            o.controller.perform("") { try o.session.setStyle(st, for: k) }
            o.canvas.select(.line(k))
            c.check(o.canvas.callout?.message.contains("too wide") == true && o.canvas.callout?.fitButton.isHidden == true, "restyled and too wide: “\(o.canvas.callout?.message ?? "")”, nothing to press")
            o.controller.perform("") { o.session.revert(k) }
            o.controller.perform("") { try o.session.setText("Fits its cell well no more", for: k) }
            o.canvas.select(.line(k))
            c.check(o.canvas.callout?.fitButton.isHidden == false, "edited and too wide: Fit Width")
        }
        o.controller.forceClose()

        // On a page turned 90°: the pointer's right is the page's right as shown.
        let turned = dir.appendingPathComponent("turned.pdf")
        try rotatedPDF().write(to: turned)
        let t = try Driver(turned)
        if let up = t.id("Upright"), let tilt = t.id("Tilted") {
            for (k, name) in [(up, "upright"), (tilt, "tilted")] {
                t.canvas.select(.line(k))
                t.window.makeFirstResponder(t.canvas)
                let a = PDFEditCanvas.bounds(t.canvas.viewQuad(t.canvas.currentQuad(.line(k))))
                t.key("\u{F703}", 124, .shift); t.key("\u{F701}", 125)
                let b = PDFEditCanvas.bounds(t.canvas.viewQuad(t.canvas.currentQuad(.line(k))))
                c.check(abs(b.minX - a.minX - 10) < 0.1 && abs(b.minY - a.minY - 1) < 0.1, "turned page, \(name) text: ⇧→ ↓ goes right and down on screen")
                let h = t.canvas.moveHandle
                c.check(h?.isHidden == false && t.canvas.bounds.contains(h?.frame ?? .infinite), "turned page, \(name) text: the handle shows")
            }
        } else { c.check(false, "turned: lines found") }
        t.controller.forceClose()
    }
}
#endif
