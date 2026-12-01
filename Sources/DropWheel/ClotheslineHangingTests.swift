#if DEBUG
// Self-tests: built into debug builds only (Tests/test.sh); the shipped app leaves them out.
import AppKit

/// `--selftest clothesline-hanging`: the Clothesline that always hangs (Show Clothesline › Keep Always Hanging), and the
/// submenu that chooses it.
enum ClotheslineHangingTests {
    typealias T = ClotheslineTests
    typealias Checker = ShelfAndWelcomeTests.Checker

    static func run() -> String {
        let c = Checker()
        setting(c)
        menu(c)
        staysOut(c)
        empty(c)
        emptyHover(c)
        turningOff(c)
        files(c)
        reduceMotion(c)
        do { try controller(c) } catch { c.check(false, "controller setup", error.localizedDescription) }
        do { try drops(c) } catch { c.check(false, "drops setup", error.localizedDescription) }
        fullScreen(c)
        do { try goneFiles(c) } catch { c.check(false, "gone files setup", error.localizedDescription) }
        do { try settings(c) } catch { c.check(false, "settings setup", error.localizedDescription) }
        do { try launch(c) } catch { c.check(false, "launch setup", error.localizedDescription) }
        fullScreenWindows(c)
        panel(c)
        quiet(c)
        return c.report
    }

    /// A pointer far from the line, on it, and in the notch (scene points).
    private static let away = CGPoint(x: 900, y: 700), notch = CGPoint(x: 868, y: 12)

    private static func engine(_ n: Int, reduceMotion: Bool = false) -> ClotheslineEngine {
        let e = ClotheslineEngine(geometry: T.sample, reduceMotion: reduceMotion)
        e.fileExists = { _ in true }
        e.comesOutEmpty = true
        if n > 0 {
            e.hang((0..<n).map { URL(fileURLWithPath: "/tmp/hanging-\($0).png") })
            T.runUntil(e, 12) { $0.state == .hidden && $0.time > 1 }
        }
        return e
    }

    private static func isOut(_ e: ClotheslineEngine) -> Bool { e.state == .shown && e.line.value > 0.98 && e.isSettled }

    // MARK: The choice

    private static func setting(_ c: Checker) {
        let saved = Settings.defaults, savedNotch = ResultsDestination.hasNotch
        defer { Settings.defaults = saved; ResultsDestination.hasNotch = savedNotch }
        Settings.defaults = SettingsMemoryStore()
        c.check(Settings.clotheslineHanging == .hover, "by default the line hangs on hover")
        Settings.defaults = SettingsMemoryStore(["clotheslineHanging": "sometimes"])
        c.check(Settings.clotheslineHanging == .hover, "… and with a value that isn't one of the two")
        Settings.defaults = SettingsMemoryStore()
        var posts = 0
        let token = NotificationCenter.default.addObserver(forName: Settings.didChange, object: nil, queue: nil) { _ in posts += 1 }
        Settings.clotheslineHanging = .always
        Settings.clotheslineHanging = .always
        NotificationCenter.default.removeObserver(token)
        c.check(Settings.clotheslineHanging == .always && Settings.defaults.string(forKey: "clotheslineHanging") == "always" && posts == 1,
                "the choice is kept, and told once", "\(posts) posts")
        ResultsDestination.hasNotch = { true }
        let notch = ClotheslineHanging.allCases.map(\.title), always = ResultsDestination.clothesline.detail
        Settings.clotheslineHanging = .hover
        let hover = ResultsDestination.clothesline.detail
        ResultsDestination.hasNotch = { false }
        c.check(notch == ["Keep Always Hanging", "Hang on Notch Hover"]
                && ClotheslineHanging.allCases.map(\.title) == ["Keep Always Hanging", "Hang on Menu Bar Hover"],
                "the two are named; on a Mac without a notch, hovering is over the menu bar")
        c.check(always.contains("stay there") && !always.contains("moment") && hover.contains("moment"),
                "Settings says under Show files in what happens now", always)
    }

    private static func menu(_ c: Checker) {
        let saved = Settings.defaults, savedNotch = ResultsDestination.hasNotch
        Settings.defaults = SettingsMemoryStore()
        ResultsDestination.hasNotch = { true }
        defer {
            Settings.defaults = saved
            ResultsDestination.hasNotch = savedNotch
        }
        let whole = AppDelegate.makeMenu(target: nil)
        guard let item = whole.items.first(where: { $0.title == "Show Clothesline" }), let sub = item.submenu else {
            c.check(false, "Show Clothesline has a submenu"); return
        }
        func look() -> [String] {
            sub.delegate?.menuNeedsUpdate?(sub)
            return sub.items.map { i in
                if i.isSeparatorItem { return "—" }
                let on = (i.target as? NSMenuItemValidation)?.validateMenuItem(i) ?? false
                return (i.state == .on ? "✓" : "") + i.title + (on ? "" : " (dimmed)")
            }
        }
        ResultsDestination.hasNotch = { false }
        _ = look()
        c.check(sub.items[1].title == "Hang on Menu Bar Hover" && sub.items[1].explanation == ClotheslineHanging.hover.detail
                && sub.items[1].explanation?.contains("menu bar") == true, "its words follow the displays", sub.items[1].title)
        ResultsDestination.hasNotch = { true }
        c.check(look() == ["Keep Always Hanging", "✓Hang on Notch Hover"],
                "Show Clothesline: Keep Always Hanging, Hang on Notch Hover (checked, the default), and nothing else", "\(look())")
        sub.performActionForItem(at: 0)
        c.check(Settings.clotheslineHanging == .always && look() == ["✓Keep Always Hanging", "Hang on Notch Hover"], "one or the other, never both", "\(look())")
        sub.performActionForItem(at: 0)
        c.check(Settings.clotheslineHanging == .always, "… choosing it again changes nothing")
        sub.performActionForItem(at: 1)
        c.check(Settings.clotheslineHanging == .hover && look() == ["Keep Always Hanging", "✓Hang on Notch Hover"], "… and back", "\(look())")
        Settings.clotheslineHanging = .always
        for d in [ResultsDestination.shelf, .finder, .none] {
            Settings.resultsDestination = d
            c.check(look() == ["Keep Always Hanging (dimmed)", "Hang on Notch Hover (dimmed)"]
                    && sub.items[0...1].allSatisfy { $0.explanation == ScreenshotsMenu.elsewhere }, "\(d.title): all dimmed, none checked", "\(look())")
            ClotheslineMenu.shared.choose(sub.items[1])
            c.check(Settings.clotheslineHanging == .always, "… and a dimmed one chooses nothing")
        }
        c.check(item.isEnabled && MenuSnapshotView.isDrawnEnabled(item, in: whole),
                "Show Clothesline itself can always be opened (HIG Menus: a submenu stays available when its items aren't)")
        c.check(whole.items.flatMap { [$0] + ($0.submenu?.items ?? []) }.allSatisfy { $0.toolTip == nil } && sub.items.allSatisfy { !($0.explanation ?? "").isEmpty && $0.target != nil }, "every item has a target, an explanation for VoiceOver and no tooltip over the menu")
    }

    // MARK: The line

    private static func staysOut(_ c: Checker) {
        let e = engine(3)
        e.pointerMoved(to: away)
        let reveals = e.revealCount
        e.setAlwaysOut(true)
        c.check(e.state == .revealing && e.revealCount == reveals + 1, "chosen, the line comes out at once", e.state.rawValue)
        let took = T.runUntil(e, 3) { isOut($0) }
        c.check(took != nil, "… and comes to rest", took.map { T.f($0) } ?? "never")
        T.simulate(e, 30)
        c.check(isOut(e) && !e.needsFrames && e.nextDeadline == nil && !e.mayRetract, "30 s later it still hangs, still, with nothing left to wake up for")
        guard let card = T.onCard(e, 1) else { c.check(false, "a card"); return }
        for p in [card, notch, CGPoint(x: 500, y: 60), away] {
            e.pointerMoved(to: p); T.simulate(e, 2)
        }
        c.check(isOut(e) && e.revealCount == reveals + 1, "the pointer on a card, in the notch, along the string and away again: it stays out")
        e.pointerMoved(to: nil); T.simulate(e, 2)
        c.check(isOut(e), "… also when the pointer goes to another display")
        e.retract(); T.simulate(e, 1)
        c.check(isOut(e), "… and when asked to go")
        e.setAlwaysOut(true); T.simulate(e, 0.5)
        c.check(isOut(e) && e.revealCount == reveals + 1, "chosen again: nothing moves")

        // Chosen while it is going away: turned round from where it is.
        let r = engine(3)
        r.reveal()
        T.runUntil(r, 10) { $0.state == .retracting }
        T.simulate(r, 0.12)
        let before = (r.line.value, r.fall.value)
        r.setAlwaysOut(true)
        let after = (r.line.value, r.fall.value)
        T.runUntil(r, 3) { isOut($0) }
        c.check(before == after && isOut(r), "chosen while the line goes away: it turns round from where it is, nothing jumps")
    }

    private static func empty(_ c: Checker) {
        let e = engine(0)
        e.setAlwaysOut(true)
        T.runUntil(e, 3) { isOut($0) }
        T.simulate(e, 5)
        c.check(isOut(e) && e.items.isEmpty && abs(e.sag.value - ClotheslineEngine.sagEmpty) < 1, "an empty line hangs too: the bare string", "\(e.state) sag \(T.f(e.sag.value))")
        e.hang([URL(fileURLWithPath: "/tmp/hanging-a.png")])
        T.simulate(e, 3)
        c.check(isOut(e) && e.items.count == 1, "a file hung on it stays there to be seen")
        e.remove(e.items[0].id)
        T.simulate(e, 3)
        c.check(isOut(e) && e.items.isEmpty && e.cards.isEmpty, "taking the last file off leaves the string")
        e.hang((0..<4).map { URL(fileURLWithPath: "/tmp/hanging-\($0).png") })
        T.simulate(e, 2)
        e.clear()
        T.simulate(e, 3)
        c.check(isOut(e) && e.items.isEmpty, "so does Clear Line")
        e.setAlwaysOut(false)
        T.simulate(e, 1.5)
        c.check(e.state == .hidden, "on hover again, an empty line goes")
        e.pointerMoved(to: notch); T.simulate(e, 1.5)
        c.check(e.state == .shown && e.items.isEmpty, "… and the notch brings the bare string out")
    }

    /// On hover, an empty line comes out at the notch too.
    private static func emptyHover(_ c: Checker) {
        let e = engine(0)
        e.pointerMoved(to: notch)
        c.check(e.nextDeadline.map { abs($0 - e.time - ClotheslineGeometry.notchDwell) < 0.01 } ?? false, "the pointer in the notch: a timer waits for its half second")
        T.simulate(e, 0.4)
        let early = e.state == .hidden
        T.simulate(e, 1.5)
        c.check(early && e.state == .shown && e.items.isEmpty, "… and the bare string comes out", "\(e.state)")
        T.simulate(e, 20)
        c.check(e.state == .shown && e.nextDeadline == nil, "it stays while the pointer rests there")
        e.pointerMoved(to: T.lineSpot(e, 500)); T.simulate(e, 5)
        c.check(e.state == .shown, "… and while it is along the string")
        e.pointerMoved(to: away)
        let due = e.nextDeadline.map { abs($0 - e.time - ClotheslineEngine.retractAfterLeave) < 0.01 } ?? false
        let left = T.runUntil(e, 3) { $0.state == .retracting }
        c.check(due && left.map { abs($0 - ClotheslineEngine.retractAfterLeave) < 0.05 } ?? false, "it goes 0.6 s after the pointer leaves, as with files", left.map { T.f($0) } ?? "never")
        T.simulate(e, 2)
        c.check(e.state == .hidden && !e.emptyOnHover && !e.needsFrames, "… and comes to rest")
        // Passing over the notch does nothing.
        e.pointerMoved(to: notch); T.simulate(e, 0.3); e.pointerMoved(to: away); T.simulate(e, 2)
        c.check(e.state == .hidden, "passing over the notch does nothing")
        // Files dragged there, dropped on it.
        e.pointerMoved(to: notch); T.simulate(e, 1.5)
        e.hang([URL(fileURLWithPath: "/tmp/hanging-a.png")]); T.simulate(e, 1)
        e.pointerMoved(to: away); T.simulate(e, 6)
        c.check(e.state == .hidden && e.items.count == 1, "a file hung meanwhile: the usual rules")
        // The last file taken off with the pointer in the notch: gone, and not straight back.
        e.pointerMoved(to: notch); T.simulate(e, 1.5)
        e.remove(e.items[0].id); T.simulate(e, 4)
        let gone = e.state == .hidden
        e.pointerMoved(to: CGPoint(x: 870, y: 14)); T.simulate(e, 2)
        let still = e.state == .hidden
        e.pointerMoved(to: away); T.simulate(e, 0.2); e.pointerMoved(to: notch); T.simulate(e, 1.5)
        c.check(gone && still && e.state == .shown, "taking the last file off sends it away; the pointer leaves the notch and comes back for it", "\(gone) \(still) \(e.state)")
        e.pointerMoved(to: away); T.simulate(e, 3)
        // A file drag that ends in the notch.
        e.setFileDrag([URL(fileURLWithPath: "/tmp/hanging-drag.png")])
        e.pointerMoved(to: notch); T.simulate(e, 1.5)
        let drag = e.state == .shown
        e.setFileDrag(nil); T.simulate(e, 4)
        c.check(drag && e.state == .hidden, "a file drag given up in the notch sends it away, and it doesn't come back by itself", "\(drag) \(e.state)")
        // A file hung while the bare string is out, then taken off again with the pointer still in the notch.
        let h = engine(0)
        h.pointerMoved(to: notch); T.simulate(h, 1.5)
        h.hang([URL(fileURLWithPath: "/tmp/hanging-a.png")]); T.simulate(h, 1)
        h.remove(h.items[0].id)
        c.check(T.runUntil(h, 1.5) { $0.state == .retracting } != nil, "a file that came and went again sends the line away, as any last file does", "\(h.state)")
        // Files that are all gone: the bare string.
        let g = engine(2)
        g.fileExists = { _ in false }
        g.pointerMoved(to: notch); T.simulate(g, 1.5)
        c.check(g.state == .shown && g.items.isEmpty, "with every file deleted, the bare string comes out")
        // Reduce Motion.
        let r = engine(0, reduceMotion: true)
        r.pointerMoved(to: notch); T.simulate(r, 1)
        let faded = r.state == .shown && r.fade >= 1
        r.pointerMoved(to: away); T.simulate(r, 2)
        c.check(faded && r.state == .hidden && r.fade <= 0, "Reduce Motion: it fades in and out")
        // The controller: the pointer is followed from the start, and only while new files go to the line.
        let d = T.DropRig()
        c.check(d.ctl.monitors.isEmpty, "before: nothing is followed")
        d.ctl.watchDrops()
        c.check(!d.ctl.monitors.isEmpty && !d.surface.isShown, "new files go to the line: the pointer is followed, nothing hung yet")
        d.ctl.pointerMoved(screen: d.screen(notch)); d.frames(1.5)
        let shown = d.surface.isShown && d.engine.state == .shown
        d.ctl.pointerMoved(screen: d.screen(away)); d.frames(2)
        c.check(shown && !d.surface.isShown && !d.ctl.clock.isRunning && d.ctl.scheduledDeadline == nil, "the bare string drops and goes, and nothing runs after")
        d.ctl.shutDown()
        c.check(d.ctl.monitors.isEmpty, "shown elsewhere, nothing is followed")
        d.ctl.pointerMoved(screen: d.screen(notch)); d.frames(1.5)
        c.check(d.engine.state == .hidden, "… and the notch does nothing")
    }

    private static func turningOff(_ c: Checker) {
        func out(_ n: Int = 3, pointer: CGPoint) -> ClotheslineEngine {
            let e = engine(n)
            e.setAlwaysOut(true)
            T.runUntil(e, 3) { isOut($0) }
            e.pointerMoved(to: pointer)
            T.simulate(e, 1)
            return e
        }
        let e = out(pointer: away)
        e.setAlwaysOut(false)
        c.check(e.nextDeadline.map { $0 <= e.time } ?? false, "on hover again, the line has no time left to wait for")
        let gone = T.runUntil(e, 3) { $0.state == .hidden }
        c.check(gone.map { $0 < 1 } ?? false, "… and goes at once", gone.map { T.f($0) } ?? "never")
        e.pointerMoved(to: notch)
        let back = T.runUntil(e, 2) { $0.state == .shown }
        e.pointerMoved(to: away)
        let left = T.runUntil(e, 3) { $0.state == .retracting }
        c.check(back != nil && left.map { abs($0 - ClotheslineEngine.retractAfterLeave) < 0.05 } ?? false,
                "… then comes out on the notch and goes 0.6 s after the pointer leaves, as before", "\(back.map { T.f($0) } ?? "never"), \(left.map { T.f($0) } ?? "never")")

        let passed = out(pointer: away)
        guard let on = T.onCard(passed, 0) else { c.check(false, "a card"); return }
        passed.pointerMoved(to: on); T.simulate(passed, 0.5)
        passed.pointerMoved(to: away); T.simulate(passed, 0.1)
        passed.setAlwaysOut(false)
        let now = passed.nextDeadline.map { $0 <= passed.time } ?? false
        c.check(now && T.runUntil(passed, 1) { $0.state == .hidden } != nil, "… also when the pointer left it a moment ago")

        // Nothing wakes an empty line whose pointer was last seen on it (a file drag cancelled there).
        let bare = engine(0)
        bare.setAlwaysOut(true)
        T.runUntil(bare, 3) { isOut($0) }
        bare.setFileDrag([URL(fileURLWithPath: "/tmp/hanging-drag.png")])
        bare.pointerMoved(to: CGPoint(x: 600, y: 60)); T.simulate(bare, 1)
        bare.setFileDrag(nil); T.simulate(bare, 2)
        let onIt = bare.pointerInBand
        bare.setAlwaysOut(false)
        c.check(onIt && bare.state == .retracting && bare.needsFrames, "an empty line goes at once, wherever the pointer was last seen", "\(onIt) \(bare.state)")

        let onCard = engine(3)
        onCard.setAlwaysOut(true)
        T.runUntil(onCard, 3) { isOut($0) }
        guard let p = T.onCard(onCard, 0) else { c.check(false, "a card"); return }
        onCard.pointerMoved(to: p); T.simulate(onCard, 0.5)
        onCard.setAlwaysOut(false)
        T.simulate(onCard, 2)
        let held = onCard.state == .shown
        onCard.pointerMoved(to: away)
        c.check(held && T.runUntil(onCard, 2) { $0.state == .hidden } != nil, "the pointer on a card holds it until it leaves")

        let s = out(pointer: away)
        s.select(s.items[0].id)
        s.setAlwaysOut(false); T.simulate(s, 2)
        let kept = s.state == .shown
        s.select(nil)
        c.check(kept && T.runUntil(s, 2) { $0.state == .hidden } != nil, "a selected card holds it until the selection ends")

        let r = out(pointer: away)
        r.reset()
        c.check(!r.alwaysOut && r.state == .hidden && r.items.isEmpty, "turned off, it is away and no longer always out")
    }

    private static func files(_ c: Checker) {
        let e = engine(2)
        e.setAlwaysOut(true)
        T.runUntil(e, 3) { isOut($0) }
        let reveals = e.revealCount
        e.hang([URL(fileURLWithPath: "/tmp/hanging-new.png")])
        let id = e.items[0].id
        let landed = T.runUntil(e, 2) { !$0.pendingArrivals.contains(id) }
        T.simulate(e, 6)
        c.check(landed.map { $0 < 0.6 } ?? false && isOut(e) && e.items.count == 3 && e.revealCount == reveals, "a new file drops onto the line where it hangs, and it stays", landed.map { T.f($0) } ?? "never")
        e.hang([URL(fileURLWithPath: "/tmp/hanging-shot.png")], from: CGPoint(x: 1500, y: 900))
        let shot = e.items[0].id
        let flying = e.cards[shot]?.flight != nil
        let caught = T.runUntil(e, 4) { $0.cards[shot]?.flight == nil && !$0.pendingArrivals.contains(shot) }
        T.simulate(e, 5)
        c.check(flying && caught.map { $0 < 1.2 } ?? false && isOut(e) && e.items.count == 4 && e.revealCount == reveals,
                "a screenshot flies up to it, is caught, and it stays", caught.map { T.f($0) } ?? "never")
        // In and out of a drag of one of its cards.
        guard let p = T.onCard(e, 1) else { c.check(false, "a card"); return }
        let carried = e.items[1].id
        e.pointerMoved(to: p)
        let picked = e.pickUp(carried, at: p)
        e.pointerMoved(to: CGPoint(x: p.x, y: 500)); e.cardWentOut()
        T.simulate(e, 3)
        let stays = e.state == .shown
        e.cardDragEnded(); T.simulate(e, 2)
        c.check(picked && stays && isOut(e) && e.items.count == 4, "a card dragged off it to a window: the line doesn't go")
        e.setFileDrag([URL(fileURLWithPath: "/tmp/hanging-drag.png")])
        e.pointerMoved(to: CGPoint(x: 400, y: 600)); T.simulate(e, 2)
        e.setFileDrag(nil); T.simulate(e, 2)
        c.check(isOut(e), "a file drag that passes by doesn't send it away")

        // What is dragged off it can be let go on a window under its area (the line doesn't go from under it).
        let under = CGPoint(x: 1400, y: 190)
        for n in [0, 3] {
            let d = engine(n)
            d.setAlwaysOut(true)
            T.runUntil(d, 3) { isOut($0) }
            d.setFileDrag([URL(fileURLWithPath: "/tmp/hanging-drag.png")])
            d.pointerMoved(to: under); T.simulate(d, 0.5)
            let first = d.acceptsDrop
            d.pointerMoved(to: T.lineSpot(d, 1000)); T.simulate(d, 0.3)
            let taken = d.acceptsDrop
            d.pointerMoved(to: under); T.simulate(d, 1)
            let held = d.acceptsDrop
            d.pointerMoved(to: CGPoint(x: 1400, y: 600)); T.simulate(d, 0.2)
            d.pointerMoved(to: under); T.simulate(d, 0.2)
            let wobble = d.acceptsDrop
            d.pointerMoved(to: CGPoint(x: 1400, y: 600)); T.simulate(d, 0.5)
            d.pointerMoved(to: under); T.simulate(d, 0.5)
            let later = d.acceptsDrop
            d.pointerMoved(to: T.lineSpot(d, 1000)); T.simulate(d, 0.3)
            c.check(!first && taken && held && wobble && !later && d.acceptsDrop,
                    "\(n) files: a drag holds the line's area once it has touched the line, until it has been off it for a moment",
                    "\(first) \(taken) \(held) \(wobble) \(later) \(d.acceptsDrop)")
        }
        let k = engine(3)
        k.setAlwaysOut(true)
        T.runUntil(k, 3) { isOut($0) }
        guard let grab = T.onCard(k, 1) else { c.check(false, "a card"); return }
        k.pointerMoved(to: grab)
        let up = k.pickUp(k.items[1].id, at: grab)
        k.pointerMoved(to: CGPoint(x: 1400, y: 600)); k.cardWentOut(); T.simulate(k, 0.2)
        k.pointerMoved(to: under); T.simulate(k, 0.2)
        let near = k.acceptsDrop
        k.pointerMoved(to: CGPoint(x: 1400, y: 600)); T.simulate(k, 0.5)
        k.pointerMoved(to: under); T.simulate(k, 0.5)
        let free = !k.acceptsDrop
        k.pointerMoved(to: T.lineSpot(k, 1000)); T.simulate(k, 0.3)
        c.check(up && near && free && k.acceptsDrop, "so does a card in its drag session: off the line for a moment, it can be let go on a window there, and comes back at the string", "\(near) \(free) \(k.acceptsDrop)")
        k.cardDragEnded()
        // The menu bar beside the notch is the menu bar's.
        let m = engine(2)
        m.setAlwaysOut(true)
        T.runUntil(m, 3) { isOut($0) }
        m.setFileDrag([URL(fileURLWithPath: "/tmp/hanging-drag.png")])
        m.pointerMoved(to: T.lineSpot(m, 1000)); T.simulate(m, 0.3)
        m.pointerMoved(to: CGPoint(x: 1300, y: 15)); T.simulate(m, 0.2)
        let icons = m.acceptsDrop
        m.pointerMoved(to: notch); T.simulate(m, 0.2)
        c.check(!icons && m.acceptsDrop, "over the menu bar's icons the line takes nothing; at the notch it does")

        // Without a notch that zone is the menu bar's too.
        let flat = ClotheslineGeometry(screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900), safeAreaTop: 0, leftArea: nil, rightArea: nil)
        let z = ClotheslineEngine(geometry: flat)
        z.fileExists = { _ in true }
        z.setAlwaysOut(true)
        T.runUntil(z, 3) { isOut($0) }
        let middle = CGPoint(x: 720, y: 10)
        z.pointerMoved(to: middle); T.simulate(z, 0.2)
        let plain = z.pointerInBand
        z.pointerMoved(to: CGPoint(x: 200, y: 500))
        z.setFileDrag([URL(fileURLWithPath: "/tmp/hanging-drag.png")])
        z.pointerMoved(to: middle); T.simulate(z, 0.2)
        let onBar = z.acceptsDrop
        z.pointerMoved(to: T.lineSpot(z, 720)); T.simulate(z, 0.2)
        c.check(plain && !onBar && z.acceptsDrop, "a display without a notch: files over the middle of the menu bar go to its icons, right under it to the line", "\(plain) \(onBar) \(z.acceptsDrop)")

        // Another display: the cards move with the string at once.
        for reduce in [false, true] {
            let g = engine(4, reduceMotion: reduce)
            g.setAlwaysOut(true)
            T.runUntil(g, 3) { $0.state == .shown }
            T.simulate(g, 4)
            g.geometry = ClotheslineGeometry(screenFrame: CGRect(x: 0, y: 0, width: 2560, height: 1440), safeAreaTop: 0, leftArea: nil, rightArea: nil)
            let wakes = g.needsFrames
            T.simulate(g, 2.0 / 240)
            let ends = g.lineEnds()
            let gap = g.items.compactMap { g.cards[$0.id] }.map { abs($0.pivotY - g.stringY(at: $0.pivotX, ends: ends)) }.max() ?? 99
            T.simulate(g, 4)
            c.check(wakes && gap < 1 && !g.needsFrames, "another display\(reduce ? " (Reduce Motion)" : ""): the cards stay on the string", "\(T.f(gap)) pt")
        }
    }

    private static func reduceMotion(_ c: Checker) {
        let e = engine(3, reduceMotion: true)
        e.setAlwaysOut(true)
        T.simulate(e, ClotheslineEngine.reduceMotionFade + 0.05)
        let shown = e.fade >= 1
        T.simulate(e, 10)
        let stayed = e.state == .shown && e.fade >= 1 && !e.needsFrames
        e.setAlwaysOut(false)
        T.simulate(e, ClotheslineEngine.reduceMotionFade + 0.1)
        c.check(shown && stayed && e.state == .hidden && e.fade <= 0, "Reduce Motion: it fades in and stays, and fades out")
        let f = engine(2)
        f.setAlwaysOut(true)
        T.runUntil(f, 3) { isOut($0) }
        f.reduceMotion = true; T.simulate(f, 2)
        f.reduceMotion = false; T.simulate(f, 2)
        c.check(f.state == .shown && f.lineAlpha > 0.99, "… turned on and off while it hangs, it stays")
    }

    // MARK: The controller

    private static func rig(_ n: Int) throws -> (T.DropRig, [URL], URL) {
        let dir = try T.scratch()
        let urls = (0..<n).map { dir.appendingPathComponent("photo-\($0).png") }
        for u in urls { try Data("png".utf8).write(to: u) }
        let r = T.DropRig()
        r.ctl.watchDrops()
        if n > 0 { r.ctl.hang(urls); r.frames(6) }
        return (r, urls, dir)
    }

    private static func controller(_ c: Checker) throws {
        let (r, urls, dir) = try rig(3)
        defer { try? FileManager.default.removeItem(at: dir) }
        c.check(r.engine.state == .hidden && !r.surface.isShown && !r.surface.staysOut, "before: the line has gone")
        r.ctl.pointerMoved(screen: r.screen(away))
        r.ctl.makeFlightSurface = { ClotheslineFlightOffscreenSurface(geometry: $0) }
        r.ctl.keepHanging(true)
        c.check(r.surface.isShown && r.surface.staysOut && r.ctl.clock.isRunning, "the panel is shown, hanging for good")
        r.frames(2.5)
        c.check(!r.ctl.clock.isRunning && r.ctl.scheduledDeadline == nil && r.surface.isShown, "at rest no clock runs and no timer waits")
        c.check(r.surface.excludedFromCapture, "it is left out of screenshots and recordings")
        c.check(r.surface.ignoresMouse, "clicks go through to the windows below")
        // Moves that change nothing draw nothing.
        let drawn = r.surface.view.renderCount
        for i in 0..<200 { r.now += 1.0 / 120; r.ctl.pointerMoved(screen: r.screen(CGPoint(x: 300 + Double(i) * 4, y: 600))) }
        c.check(r.surface.view.renderCount == drawn && !r.ctl.clock.isRunning, "the pointer anywhere else draws nothing", "\(r.surface.view.renderCount - drawn) times in 200 moves")
        guard let card = T.onCard(r.engine, 1) else { c.check(false, "a card"); return }
        r.ctl.pointerMoved(screen: r.screen(card))
        c.check(r.engine.hoveredCard == r.engine.items[1].id && !r.surface.ignoresMouse && r.ctl.clock.isRunning && r.surface.view.renderCount > drawn,
                "on a card: it lifts and takes the mouse")
        r.frames(1)
        r.ctl.pointerMoved(screen: r.screen(away)); r.frames(1)
        c.check(r.surface.ignoresMouse && r.engine.hoveredCard == nil && !r.ctl.clock.isRunning && r.surface.isShown, "… and lets it go")
        // A card in the hand is drawn in the flight window: left out with the rest.
        if let p = T.onCard(r.engine, 1) {
            r.ctl.pointerMoved(screen: r.screen(p)); r.frames(0.2)
            r.press(p); r.surface.view.pressDown(at: p, clickCount: 1)
            let q = CGPoint(x: p.x + 30, y: p.y)
            r.drag(q); r.surface.view.pressMoved(to: q); r.frames(0.1)
            let excluded = r.ctl.flightSurface?.isShown == true && r.ctl.flightSurface?.excludedFromCapture == true
            r.release(q); r.surface.view.pressUp(at: q); r.frames(2)
            c.check(excluded, "so is a card in the hand")
            r.ctl.pointerMoved(screen: r.screen(away)); r.frames(1)
        } else { c.check(false, "a card") }
        // A dark appearance reaches a line that nothing else moves.
        let quiet = r.surface.view.renderCount
        r.surface.view.forcedDark = true
        c.check(r.surface.view.renderCount > quiet, "a new appearance is drawn at once")
        // A move that ends a motion draws its end.
        if let p = T.onCard(r.engine, 2) {
            r.ctl.pointerMoved(screen: r.screen(p)); r.frames(1)
            var missed = 0
            for i in 0..<30 {
                r.now += 0.07
                let steps = r.engine.substepCount, drawn = r.surface.view.renderCount
                r.ctl.pointerMoved(screen: r.screen(CGPoint(x: 700 + i, y: 700)))
                if r.engine.substepCount > steps && r.surface.view.renderCount == drawn { missed += 1 }
            }
            c.check(missed == 0 && !r.engine.needsFrames, "every move that moves the line draws it, the last one too", "\(missed)")
        } else { c.check(false, "a card") }
        // Selecting with a click, Esc.
        guard let p = T.onCard(r.engine, 0) else { c.check(false, "a card"); return }
        r.ctl.pointerMoved(screen: r.screen(p)); r.frames(0.3)
        r.press(p); r.surface.view.pressDown(at: p, clickCount: 1); r.release(p); r.surface.view.pressUp(at: p); r.frames(0.3)
        let selected = r.engine.selectedCard == r.engine.items[0].id && r.surface.hasKeyboard
        r.press(away); r.release(away); r.frames(0.5)
        c.check(selected && r.engine.selectedCard == nil && !r.surface.hasKeyboard && r.surface.isShown, "a card is selected and let go as before, and the line stays")
        // Hover again.
        r.ctl.pointerMoved(screen: r.screen(away)); r.frames(0.2)
        r.ctl.keepHanging(false)
        r.frames(1)
        c.check(r.engine.state == .hidden && !r.surface.isShown && !r.surface.staysOut && !r.surface.excludedFromCapture && !r.ctl.clock.isRunning,
                "on hover again: gone, over everything the next time, and in captures like any window")
        r.ctl.pointerMoved(screen: r.screen(notch)); r.frames(1.2)
        let hover = r.engine.state == .shown && !r.surface.staysOut
        r.ctl.pointerMoved(screen: r.screen(away)); r.frames(2)
        c.check(hover && r.engine.state == .hidden && r.engine.urls == urls, "… with the notch, and the same files")
        // Off and on before the line has gone.
        r.ctl.keepHanging(true); r.frames(0.1); r.ctl.keepHanging(false); r.frames(0.05); r.ctl.keepHanging(true); r.frames(3)
        c.check(isOut(r.engine) && r.surface.isShown, "chosen back and forth, it ends where it was last chosen")
        r.ctl.shutDown()
        c.check(!r.ctl.keepsHanging && !r.engine.alwaysOut && !r.surface.isShown && !r.surface.staysOut && r.ctl.monitors.isEmpty, "turned off, nothing hangs and nothing listens")
        r.frames(1)
        c.check(r.engine.state == .hidden, "… and it stays away")

        // The welcome card on an empty line.
        let (w, _, wdir) = try rig(0)
        defer { try? FileManager.default.removeItem(at: wdir) }
        let welcome = wdir.appendingPathComponent("Welcome.png")
        try Data("png".utf8).write(to: welcome)
        w.ctl.welcomeFile = { welcome }
        w.ctl.keepHanging(true); w.frames(3)
        c.check(isOut(w.engine) && w.engine.urls == [welcome] && !w.ctl.monitors.isEmpty, "an empty line comes out with the welcome card on it")
        w.ctl.shutDown()
        // Without one, the bare string; the pointer is followed all the same.
        let (b, _, bdir) = try rig(0)
        defer { try? FileManager.default.removeItem(at: bdir) }
        b.ctl.keepHanging(true); b.frames(3)
        c.check(isOut(b.engine) && b.engine.items.isEmpty && !b.ctl.monitors.isEmpty, "… without one, a bare string, and the pointer is followed")
        b.ctl.shutDown()
    }

    private static func drops(_ c: Checker) throws {
        let (r, _, dir) = try rig(0)
        defer { try? FileManager.default.removeItem(at: dir) }
        r.ctl.keepHanging(true); r.frames(3)
        let file = dir.appendingPathComponent("dropped.png")
        try Data("png".utf8).write(to: file)
        r.fileDragToNotch([file])
        let p = CGPoint(x: 600, y: 60)
        r.drag(p); r.frames(0.3)
        let raised = r.surface.takesDrop
        let takes = r.engine.acceptsDrop && r.surface.view.acceptsFileDrops
        r.drag(notch); r.frames(0.1)
        let again = r.surface.takesDrop
        r.drag(p); r.frames(0.2)
        let took = r.ctl.clotheslineDrop([file], at: p)
        r.release(p); r.frames(8)
        c.check(takes && took && r.engine.urls == [file] && isOut(r.engine), "a file dragged to an empty line that always hangs is taken, and it stays")
        c.check(!raised && again && !r.surface.takesDrop && r.surface.staysOut, "the panel is over the menu bar only while it takes a drop there")
        r.ctl.shutDown()

        // Let go on the notch itself, always hanging or not: macOS's own window takes the drop there, so none comes.
        let spot = CGPoint(x: 868, y: 18)
        for (always, cancelled, pill) in [(true, false, true), (true, true, true), (false, false, true), (false, true, true), (true, false, false)] {
            do {
                let (n, _, ndir) = try rig(0)
                defer { try? FileManager.default.removeItem(at: ndir) }
                var waiting: [() -> Void] = []
                n.ctl.later = { _, work in waiting.append(work) }
                var asked: [CGPoint] = []
                n.ctl.systemNotchAt = { asked.append($0); return pill }
                n.ctl.keepHanging(always); n.frames(3)
                waiting = []
                n.fileDragToNotch([file])
                let taking = n.engine.acceptsDrop && n.surface.takesDrop
                n.button = true
                // Held still: the last place the drag was seen.
                n.location = n.screen(spot)
                if cancelled { n.escape = true; n.ctl.pollPress(); n.escape = false }
                n.release(spot); n.frames(0.1)
                waiting.forEach { $0() }
                n.frames(1)
                c.check(taking && n.engine.urls == (cancelled || !pill ? [] : [file]) && n.engine.fileDrag == nil && (cancelled || asked == [n.screen(spot)]),
                        "\(always ? "always hanging" : "on hover"): \(cancelled ? "cancelled with Esc there, it isn't" : pill ? "a file let go on macOS's notch is hung" : "… on another app's window there it isn't")", "\(n.engine.urls.map(\.lastPathComponent))")
                n.ctl.pointerMoved(screen: n.screen(away)); n.frames(8)
                c.check((n.engine.state == .shown) == always, "… and the line \(always ? "stays" : "goes")")
                n.ctl.shutDown()
            }
        }
        // A drop that does come there is hung once.
        let (o, _, odir) = try rig(0)
        defer { try? FileManager.default.removeItem(at: odir) }
        var waiting: [() -> Void] = []
        o.ctl.later = { _, work in waiting.append(work) }
        o.ctl.systemNotchAt = { _ in true }
        o.ctl.keepHanging(true); o.frames(3); waiting = []
        o.fileDragToNotch([file])
        o.release(notch)
        _ = o.ctl.clotheslineDrop([file], at: notch)
        let drops = o.engine.dropCount
        waiting.forEach { $0() }
        o.frames(2)
        c.check(drops == 1 && o.engine.dropCount == 1 && o.engine.urls == [file], "a drop that comes there is taken once")
        o.ctl.shutDown()
    }

    private static func fullScreen(_ c: Checker) {
        guard let (r, _, dir) = try? rig(2) else { c.check(false, "full-screen setup"); return }
        defer { try? FileManager.default.removeItem(at: dir) }
        var full = false, watches = 0, changed: (() -> Void)?, later: [() -> Void] = [], heard = 0
        let news = Notification.Name("YummyOrange self-test Space")
        var lists = 0
        r.ctl.fullScreenApp = { lists += 1; return full }
        r.ctl.later = { _, work in later.append(work) }
        r.ctl.watchSpaces = {
            watches += 1; changed = $0
            return [NSWorkspace.shared.notificationCenter.addObserver(forName: news, object: nil, queue: nil) { _ in heard += 1 }]
        }
        func post() -> Int { heard = 0; NSWorkspace.shared.notificationCenter.post(name: news, object: nil); return heard }
        r.ctl.pointerMoved(screen: r.screen(away))
        r.ctl.keepHanging(true); r.frames(2.5)
        c.check(watches == 1 && isOut(r.engine), "it watches for full-screen apps while it always hangs")
        full = true; changed?(); r.frames(1)
        c.check(r.engine.state == .hidden && !r.surface.isShown && !r.surface.staysOut && r.ctl.keepsHanging, "a full-screen app has the display: the line goes")
        r.ctl.pointerMoved(screen: r.screen(notch)); r.frames(1.2)
        let hover = r.engine.state == .shown && !r.surface.staysOut
        r.ctl.pointerMoved(screen: r.screen(away)); r.frames(2)
        c.check(hover && r.engine.state == .hidden, "… there it comes out on hover, and goes")
        r.ctl.hang([dir.appendingPathComponent("photo-0.png")]); r.frames(1)
        let new = r.engine.state == .shown
        r.frames(6)
        c.check(new && r.engine.state == .hidden, "… and for a new file, for a moment")
        changed?(); r.frames(0.5)
        c.check(r.engine.state == .hidden, "… another app in front changes nothing while it is full screen")
        full = false; changed?(); r.frames(4)
        c.check(isOut(r.engine) && r.surface.staysOut, "full screen is over: it hangs again")
        // A Space still changing: the second look sees it.
        later = []; changed?(); full = true
        let second = later
        second.forEach { $0() }; r.frames(1)
        let seen = r.engine.state == .hidden
        later = []; changed?(); full = false
        later.forEach { $0() }; r.frames(4)
        c.check(second.count == 1 && seen && isOut(r.engine), "looked at again once the Space's animation is over")
        // Nothing told of it (a window in front filled the display): the pointer moving shows it.
        full = true; r.frames(2.1)
        r.ctl.pointerMoved(screen: r.screen(CGPoint(x: 901, y: 700))); r.frames(1)
        let pointed = r.engine.state == .hidden
        full = false; r.frames(2.1)
        r.ctl.pointerMoved(screen: r.screen(CGPoint(x: 902, y: 700))); r.frames(4)
        c.check(pointed && isOut(r.engine), "a full-screen app nothing told of is noticed as the pointer moves, and that it has gone")
        c.check(post() == 1, "one listener while it always hangs")
        later = []; changed?(); let late = later
        r.ctl.keepHanging(false); r.frames(1.5)
        late.forEach { $0() }; r.frames(1)
        c.check(post() == 0 && r.engine.state == .hidden, "… none on hover, and a second look still to come brings nothing out")
        lists = 0; r.frames(3)
        r.ctl.pointerMoved(screen: r.screen(CGPoint(x: 903, y: 700)))
        c.check(lists == 0, "on hover the window list is never asked for")
        changed?(); r.frames(1)
        c.check(r.engine.state == .hidden, "on hover, a Space changing brings nothing out")
        full = true
        r.ctl.keepHanging(true); r.frames(2)
        let none = r.engine.state == .hidden
        full = false; changed?(); r.frames(4)
        c.check(none && isOut(r.engine), "chosen over a full-screen app, it hangs once that is over")
        c.check(post() == 1, "chosen back and forth, still one listener")
        r.ctl.shutDown()
        full = false; changed?(); r.frames(1)
        c.check(r.engine.state == .hidden && !r.surface.isShown && post() == 0, "turned off, a Space changing brings nothing back, and nobody listens")
    }

    private static func goneFiles(_ c: Checker) throws {
        let (r, urls, dir) = try rig(3)
        defer { try? FileManager.default.removeItem(at: dir) }
        r.ctl.keepHanging(true)
        r.ctl.pointerMoved(screen: r.screen(away)); r.frames(3)
        try FileManager.default.removeItem(at: urls[1])
        r.frames(1)
        r.ctl.pointerMoved(screen: r.screen(CGPoint(x: 910, y: 700)))
        r.frames(1.5)
        c.check(r.engine.urls == [urls[0], urls[2]] && isOut(r.engine), "a file deleted while it hangs leaves the line as the pointer moves", "\(r.engine.urls.map(\.lastPathComponent))")
        let renamed = dir.appendingPathComponent("renamed.png")
        try FileManager.default.moveItem(at: urls[2], to: renamed)
        r.ctl.pointerMoved(screen: r.screen(CGPoint(x: 920, y: 700)))
        let early = r.engine.urls.last == urls[2]
        r.frames(2.1)
        r.ctl.pointerMoved(screen: r.screen(CGPoint(x: 930, y: 700)))
        c.check(early && r.engine.urls.last?.lastPathComponent == "renamed.png", "a renamed one is followed, looked at every 2 s at most", "\(r.engine.urls.map(\.lastPathComponent))")
        // Nothing is looked at on other volumes, nor with a card in the hand, nor on a line that comes and goes.
        var looks: [String] = []
        r.engine.fileExists = { looks.append($0.path); return true }
        r.frames(2.1)
        let e = r.engine
        e.hang([URL(fileURLWithPath: "/Volumes/YummyOrange self-test/film.txt")])
        r.frames(3)
        looks = []
        r.ctl.pointerMoved(screen: r.screen(CGPoint(x: 940, y: 700)))
        c.check(looks.count == 2 && !looks.contains { $0.hasPrefix("/Volumes") }, "files on other volumes aren't looked at (a sleeping disk)", "\(looks)")
        r.frames(2.1); looks = []
        for i in 0..<50 { r.ctl.pointerMoved(screen: r.screen(CGPoint(x: 950 + i, y: 700))) }
        c.check(looks.count == 2, "50 moves are one look", "\(looks.count)")
        // Coming out again (full screen over) looks at none there either.
        r.frames(0.1); looks = []
        e.setAlwaysOut(false); r.frames(3)
        looks = []; e.setAlwaysOut(true)
        c.check(!looks.isEmpty && !looks.contains { $0.hasPrefix("/Volumes") }, "nor when it comes back after a full-screen app", "\(looks.count)")
        r.frames(5)
        guard let p = T.onCard(e, 0) else { c.check(false, "a card"); return }
        r.ctl.pointerMoved(screen: r.screen(p)); r.frames(2.1); looks = []
        r.press(p); r.surface.view.pressDown(at: p, clickCount: 1)
        r.drag(CGPoint(x: p.x + 20, y: p.y)); r.surface.view.pressMoved(to: CGPoint(x: p.x + 20, y: p.y)); r.frames(0.1)
        r.drag(CGPoint(x: p.x + 40, y: p.y)); r.surface.view.pressMoved(to: CGPoint(x: p.x + 40, y: p.y)); r.frames(0.1)
        let inHand = looks.isEmpty
        r.release(CGPoint(x: p.x + 40, y: p.y)); r.surface.view.pressUp(at: CGPoint(x: p.x + 40, y: p.y)); r.frames(1)
        c.check(inHand, "none is looked at with a card in the hand", "\(looks.count)")
        r.ctl.keepHanging(false)
        r.ctl.pointerMoved(screen: r.screen(away)); r.frames(3)
        r.ctl.pointerMoved(screen: r.screen(notch)); r.frames(1.5)
        let hovering = e.state == .shown && !e.alwaysOut
        looks = []
        for i in 0..<60 { r.ctl.pointerMoved(screen: r.screen(T.lineSpot(e, 1000 + Double(i)))); r.frames(0.05) }
        c.check(hovering && e.state == .shown && looks.isEmpty, "nor on a line out on hover", "\(hovering) \(looks.count)")
        r.ctl.pointerMoved(screen: r.screen(away)); r.frames(3); looks = []
        for i in 0..<50 { r.ctl.pointerMoved(screen: r.screen(CGPoint(x: 950 + i, y: 700))) }
        c.check(looks.isEmpty && r.engine.state == .hidden, "nor while the line comes and goes")
        r.ctl.shutDown()
    }

    // MARK: Settings

    private static func settings(_ c: Checker) throws {
        let saved = Settings.defaults, savedController = Clothesline.shared.controller, savedShows = Clothesline.showsWindows
        let folder = ClotheslineWelcome.folder
        let (r, urls, dir) = try rig(2)
        ClotheslineWelcome.folder = dir
        Settings.defaults = SettingsMemoryStore(["clotheslineWelcomeRemoved": true])
        Clothesline.shared.controller = r.ctl
        Clothesline.showsWindows = { false }
        ClotheslineMenuTarget.observeSettings()
        defer {
            ClotheslineMenuTarget.stopObservingSettings()
            Settings.defaults = saved
            ClotheslineWelcome.folder = folder
            Clothesline.shared.controller = savedController
            Clothesline.showsWindows = savedShows
            try? FileManager.default.removeItem(at: dir)
        }
        r.ctl.pointerMoved(screen: r.screen(away))
        Settings.clotheslineHanging = .always
        r.frames(2.5)
        c.check(isOut(r.engine) && Clothesline.shared.isAlwaysOut, "the setting brings the real line out")
        Settings.hangScreenshots = false
        r.frames(1)
        c.check(isOut(r.engine), "another setting changing leaves it")
        Settings.resultsDestination = .shelf
        r.frames(1)
        c.check(r.engine.state == .hidden && r.engine.items.isEmpty && !r.surface.isShown && !Clothesline.shared.isAlwaysOut, "files shown on the shelf: the line is off")
        Settings.resultsDestination = .clothesline
        r.frames(3)
        c.check(isOut(r.engine) && r.engine.urls == urls && r.surface.staysOut, "… and back: it always hangs again, with its files", "\(r.engine.urls.map(\.lastPathComponent)) \(r.engine.state)")
        Settings.clotheslineHanging = .hover
        r.frames(1.5)
        c.check(r.engine.state == .hidden && r.engine.urls == urls, "on hover again it goes, with its files on it")
        Settings.resultsDestination = .finder
        Settings.clotheslineHanging = .always
        r.frames(1)
        c.check(r.engine.state == .hidden && !r.surface.isShown, "chosen while files show elsewhere, nothing comes out")
        // Without a line, a process without windows makes none (and hover never makes one).
        Clothesline.shared.controller = nil
        Clothesline.shared.keepHanging(true)
        Clothesline.shared.keepHanging(false)
        c.check(Clothesline.shared.controller == nil && !Clothesline.shared.isAlwaysOut, "the command line never makes one")
        Clothesline.shared.controller = r.ctl
        r.ctl.shutDown()
    }

    /// At launch, as the app does it.
    private static func launch(_ c: Checker) throws {
        guard ProcessInfo.processInfo.environment["DW_SELFCHECK_LINE"] == nil else { return }
        let saved = Settings.defaults, savedController = Clothesline.shared.controller, folder = ClotheslineWelcome.folder
        defer {
            ClotheslineMenuTarget.stopObservingSettings()
            Settings.defaults = saved
            Clothesline.shared.controller = savedController
            ClotheslineWelcome.folder = folder
        }
        for (hanging, results, out) in [("always", "clothesline", true), ("hover", "clothesline", false), ("always", "shelf", false)] {
            let (r, _, dir) = try rig(2)
            ClotheslineWelcome.folder = dir
            Settings.defaults = SettingsMemoryStore(["clotheslineHanging": hanging, "resultsDestination": results, "clotheslineWelcomeRemoved": true])
            Clothesline.shared.controller = r.ctl
            ClotheslineModule.appDidLaunch()
            r.frames(4)
            c.check((r.engine.state == .shown) == out && Clothesline.shared.isAlwaysOut == out, "at launch with \(hanging), files in \(results): the line is \(out ? "out" : "away")")
            ClotheslineMenuTarget.stopObservingSettings()
            r.ctl.shutDown()
            try? FileManager.default.removeItem(at: dir)
        }
    }

    // MARK: Full screen, from the window list

    private static func fullScreenWindows(_ c: Checker) {
        let d = CGRect(x: 0, y: 0, width: 1736, height: 1133)
        func w(_ layer: Int, _ b: CGRect, _ pid: Int32 = 1) -> [String: Any] {
            [kCGWindowLayer as String: NSNumber(value: layer), kCGWindowBounds as String: b.dictionaryRepresentation, kCGWindowOwnerPID as String: NSNumber(value: pid)]
        }
        // As macOS 27 lists them on this Mac.
        let bar = w(24, CGRect(x: 0, y: 0, width: 1736, height: 45)), agent = w(26, d), dock = w(20, d)
        let icons = w(-2147483603, d), underbelly = w(-2147483602, CGRect(x: 0, y: 0, width: 1736, height: 96))
        let wallpaper = w(-2147483624, d), backstop = w(-2147483626, d), backdrop = w(-2147483622, d)
        let desk = [agent, bar, dock, underbelly, icons, wallpaper, backstop]
        let window = w(0, CGRect(x: 105, y: 45, width: 1609, height: 961), 7)
        let zoomed = w(0, CGRect(x: 0, y: 45, width: 1736, height: 1088), 7)
        let space = [agent, w(25, CGRect(x: 0, y: 0, width: 1736, height: 45)), bar, w(0, CGRect(x: 0, y: 45, width: 1736, height: 32), 7), zoomed, backdrop, wallpaper, backstop]
        func covers(_ windows: [[String: Any]], _ front: pid_t? = 7) -> Bool { FullScreenApp.covers(d, windows: windows, front: front) }
        c.check(!covers(desk) && !covers(desk + [window]), "a desktop, with windows or without, isn't full screen")
        c.check(!covers(desk + [zoomed]), "neither is a window that fills it while the Dock is hidden")
        c.check(!covers([agent, bar, icons, wallpaper, backstop, zoomed]) && !covers([agent, bar, dock, wallpaper, backstop, zoomed]),
                "… Finder's desktop or the Dock says so, whichever is there")
        c.check(covers(space), "a full-screen Space is")
        c.check(covers(space + [dock]), "… also with the Dock called up in it")
        c.check(covers([agent, bar, w(0, CGRect(x: 0, y: 45, width: 866, height: 1088), 7), w(0, CGRect(x: 870, y: 45, width: 866, height: 1088), 8), backdrop, wallpaper]),
                "so is a split one")
        c.check(covers([agent, w(0, d, 7), wallpaper], 9) && covers([agent, w(0, d, 7), wallpaper], nil), "… and one whose menu bar is hidden, whichever app is in front")
        c.check(covers(desk + [w(0, d, 7)]) && !covers(desk + [w(0, d, 9)]), "a game that fills the display over the desktop is, while it is in front")
        let other = d.offsetBy(dx: 1736, dy: 0)
        let twoDisplays = space + [w(-2147483603, other), w(0, CGRect(x: 1800, y: 100, width: 600, height: 400), 8)]
        c.check(covers(twoDisplays) && !FullScreenApp.covers(other, windows: twoDisplays, front: 7), "a full-screen app on one display leaves the other alone")
        c.check(!covers([]) && !covers([[:]]), "an empty list (no window may be read) isn't")
    }

    // MARK: The real panel (never shown here)

    private static func panel(_ c: Checker) {
        let surface = ClotheslinePanelSurface(engine: ClotheslineEngine(geometry: T.sample))
        let hover = (surface.panel.level, surface.panel.collectionBehavior)
        surface.staysOut = true
        let always = (surface.panel.level, surface.panel.collectionBehavior)
        surface.takesDrop = true
        let taking = (surface.panel.level, surface.panel.collectionBehavior)
        surface.takesDrop = false
        let after = surface.panel.level
        c.check(taking.0 == .statusBar && taking.1 == always.1 && after == .floating, "… over the menu bar while it takes a drop")
        c.check(!surface.panel.canHide, "Hide YummyOrange and Hide Others leave it")
        surface.staysOut = false
        c.check(hover.0 == .statusBar && hover.1 == [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle],
                "out for a moment, the panel is over the menu bar and stays put, as before")
        c.check(always.0 == .floating && always.1 == [.canJoinAllSpaces, .transient, .fullScreenAuxiliary, .ignoresCycle],
                "hanging for good, it is over other apps' windows, under notifications, and Mission Control hides it")
        c.check(surface.panel.level == hover.0 && surface.panel.collectionBehavior == hover.1 && !surface.panel.isVisible, "… and back")
    }

    /// Screenshots put on the line without dropping it (macOS's preview shows them), while it always hangs.
    private static func quiet(_ c: Checker) {
        guard let (r, _, dir) = try? rig(1) else { c.check(false, "quiet setup"); return }
        defer { try? FileManager.default.removeItem(at: dir) }
        r.ctl.keepHanging(true); r.frames(2.5)
        let shot = dir.appendingPathComponent("shot.png")
        try? Data("png".utf8).write(to: shot)
        r.ctl.placeQuietly(shot)
        r.frames(4)
        c.check(r.engine.urls.first == shot && isOut(r.engine) && r.ctl.quiet.isEmpty, "a screenshot added quietly drops onto the line that is there")
        r.ctl.keepHanging(false); r.frames(0.15)
        let going = r.engine.state == .retracting
        let second = dir.appendingPathComponent("shot 2.png")
        try? Data("png".utf8).write(to: second)
        r.ctl.placeQuietly(second)
        r.ctl.keepHanging(true); r.frames(3)
        c.check(going && r.engine.urls.first == second && isOut(r.engine) && r.ctl.quiet.isEmpty, "one that waited for it to go, as it was turned round, hangs too", "\(r.engine.urls.map(\.lastPathComponent))")
        r.ctl.shutDown()
    }
}
#endif
