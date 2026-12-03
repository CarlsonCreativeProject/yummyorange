import AppKit
import SwiftUI

/// The one question, for people who set up the iPhone app: "Your iPhone has YummyOrange · Turn on sync to copy on one
/// and paste on the other · Not Now / Turn On", a card that hangs from the notch on a line of its own, in the
/// Clothesline's colours and pins. Shown when iCloud says the iPhone app is set up and sync was never turned on
/// (PhoneSync.offerIfWanted). Turn On flips Settings › iPhone's switch; either answer is final, and it never comes again.
///
/// It isn't an alert: nothing waits on it, it takes no focus from the app in front, and unanswered it goes back into the
/// notch after 30 s (unless the pointer is on it), to come again at the next launch. While the Clothesline is out it
/// waits for the line to go back. Reduce Motion: it fades in and out instead of dropping.
enum PhoneOffer {
    static let title = "Your iPhone has YummyOrange"
    static let message = "Turn on sync to copy on one and paste on the other."
    static let waits = 30.0

    private static var line: NSPanel?, card: NSPanel?
    private static let state = OfferState()
    private static var leave: DispatchWorkItem?

    /// Hangs it, once the Clothesline is in (main thread).
    static func show() {
        guard line == nil, !Settings.iPhoneOfferAnswered, !Settings.syncWithIPhone,
              let screen = ClotheslineGeometry.preferredScreen() else { return }
        if let engine = Clothesline.shared.controller?.engine, engine.state != .hidden, !Clothesline.shared.isAlwaysOut {
            let before = engine.onStateChange
            engine.onStateChange = { s in
                before?(s)
                guard s == .hidden else { return }
                engine.onStateChange = before
                DispatchQueue.main.async { show() }
            }
            return
        }
        present(on: screen, below: Clothesline.shared.isAlwaysOut ? 170 : 0)
    }

    private static func present(on screen: NSScreen, below: CGFloat) {
        let g = ClotheslineGeometry(screen: screen)
        let frame = screen.frame
        let lineY = g.lineY + below
        // The line: the display's width, under everything that can be clicked.
        let l = panel(CGRect(x: frame.minX, y: frame.maxY - lineY - OfferLine.height, width: frame.width, height: OfferLine.height + 2))
        l.ignoresMouseEvents = true
        l.contentView = NSHostingView(rootView: OfferLine(state: state, notchX: g.notchCenterX))
        // The card, pinned to the line where it sags.
        let size = OfferCard.size
        let pinY = lineY + OfferLine.sag * OfferLine.drop(at: OfferCard.pinSpread, width: frame.width)
        let c = panel(CGRect(x: frame.minX + g.notchCenterX - size.width / 2, y: frame.maxY - pinY + OfferCard.pivot - size.height,
                             width: size.width, height: size.height))
        c.contentView = NSHostingView(rootView: OfferCard(state: state, answer: answer))
        line = l; card = c
        state.out = false
        l.orderFrontRegardless(); c.orderFrontRegardless()
        DispatchQueue.main.async {
            withAnimation(state.motion(in: true)) { state.out = true }
            NSAccessibility.post(element: c, notification: .announcementRequested,
                                 userInfo: [.announcement: "\(title). \(message)", .priority: NSAccessibilityPriorityLevel.high.rawValue])
        }
        scheduleLeave()
        state.onHover = { inside in if inside { leave?.cancel() } else { scheduleLeave() } }
    }

    private static func panel(_ rect: CGRect) -> NSPanel {
        let p = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        return p
    }

    private static func scheduleLeave() {
        leave?.cancel()
        let work = DispatchWorkItem { hide() }
        leave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + waits, execute: work)
    }

    /// Not Now or Turn On: never asked again.
    static func answer(_ turnOn: Bool) {
        Settings.iPhoneOfferAnswered = true
        if turnOn { Settings.syncWithIPhone = true }
        hide()
    }

    private static func hide() {
        leave?.cancel(); leave = nil
        guard let l = line, let c = card else { return }
        line = nil; card = nil
        withAnimation(state.motion(in: false)) { state.out = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { l.close(); c.close() }
    }

    /// `--snapshot phone-offer`: the line and the card as they hang, over a desktop.
    static func snapshotView(dark: Bool) -> NSView {
        let s = OfferState(); s.out = true
        let width: CGFloat = 900, top: CGFloat = 40
        let scene = ZStack(alignment: .topLeading) {
            OfferLine(state: s, notchX: width / 2).frame(width: width, height: OfferLine.height).offset(y: top)
            OfferCard(state: s, answer: { _ in })
                .offset(x: width / 2 - OfferCard.size.width / 2,
                        y: top + OfferLine.sag * OfferLine.drop(at: OfferCard.pinSpread, width: width) - OfferCard.pivot)
        }
        .frame(width: width, height: 240, alignment: .topLeading)
        .background(Color(nsColor: dark ? NSColor(white: 0.12, alpha: 1) : NSColor(srgbRed: 0.93, green: 0.89, blue: 0.93, alpha: 1)))
        .environment(\.colorScheme, dark ? .dark : .light)
        let view = NSHostingView(rootView: scene)
        view.frame = CGRect(x: 0, y: 0, width: width, height: 240)
        view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        return view
    }
}

/// Whether the offer is out; the line and the card follow it together.
final class OfferState: ObservableObject {
    @Published var out = false
    var onHover: (Bool) -> Void = { _ in }

    /// Out: the line runs out of the notch with a hint of overshoot and the card drops in with a little swing (the
    /// Clothesline's springs). Back: no overshoot. Reduce Motion: a short fade.
    func motion(in coming: Bool) -> Animation {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return .easeInOut(duration: 0.2) }
        return coming ? .spring(response: 0.5, dampingFraction: 0.68) : .spring(response: 0.32, dampingFraction: 1)
    }
}

/// The line: a strand of light across the display, sagging a little in the middle, from the notch outward.
struct OfferLine: View {
    @ObservedObject var state: OfferState
    let notchX: CGFloat
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    static let height: CGFloat = 40, sag: CGFloat = 22

    /// How far down the sag the line is at a distance from the middle: 1 in the middle, 0 at the display's edges.
    static func drop(at distance: CGFloat, width: CGFloat) -> CGFloat {
        let t = min(1, abs(distance) / max(1, width / 2))
        return 1 - t * t
    }

    var body: some View {
        let palette = ClotheslineArt.Palette.current(dark: scheme == .dark, contrast: contrast == .increased)
        let colors = palette.stringColors.map { Color(nsColor: $0) }
        GeometryReader { geo in
            OfferString(spread: state.out ? 1 : 0, centerX: notchX, sag: Self.sag)
                .stroke(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .shadow(color: Color(nsColor: palette.glowColors[1]).opacity(Double(palette.glowOpacity) * 0.7), radius: 3)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .opacity(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? (state.out ? 1 : 0) : 1)
        .accessibilityHidden(true)
    }
}

/// The line's path: both ends spread from the notch (`spread` 0…1) to the display's edges, sagging between them.
struct OfferString: Shape {
    var spread: CGFloat
    let centerX: CGFloat, sag: CGFloat
    var animatableData: CGFloat { get { spread } set { spread = newValue } }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let left = centerX - (centerX - rect.minX) * spread, right = centerX + (rect.maxX - centerX) * spread
        p.move(to: CGPoint(x: left, y: 1))
        p.addQuadCurve(to: CGPoint(x: right, y: 1), control: CGPoint(x: (left + right) / 2, y: 1 + 2 * sag * spread))
        return p
    }
}

/// The card on two pins: what it asks, and the two answers.
struct OfferCard: View {
    @ObservedObject var state: OfferState
    let answer: (Bool) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    static let size = CGSize(width: 380, height: 150)
    /// The pins' pivots: this far below the panel's top, this far either side of its middle.
    static let pivot: CGFloat = 14, pinSpread: CGFloat = 104

    var body: some View {
        let palette = ClotheslineArt.Palette.current(dark: scheme == .dark, contrast: contrast == .increased)
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        ZStack(alignment: .top) {
            content(palette)
                .padding(.top, Self.pivot + ClotheslineCardMetrics.matTop)
            // Fixed size: SwiftUI would otherwise stretch the AppKit pins across the card, each drawn at its left edge.
            HStack(spacing: Self.pinSpread * 2 - Pin.size.width) { Pin().frame(width: Pin.size.width, height: Pin.size.height); Pin().frame(width: Pin.size.width, height: Pin.size.height) }
                .padding(.top, Self.pivot + ClotheslineCardMetrics.pinTop)
                .accessibilityHidden(true)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .offset(y: reduce || state.out ? 0 : -Self.size.height)
        .rotationEffect(.degrees(reduce || state.out ? 0 : -3), anchor: .top)
        .opacity(reduce ? (state.out ? 1 : 0) : 1)
        .onHover { state.onHover($0) }
    }

    private func content(_ p: ClotheslineArt.Palette) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "iphone")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color(nsColor: DWPalette.accentDeep))
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(nsColor: DWPalette.accent).opacity(0.13)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(PhoneOffer.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color(nsColor: p.caption))
                Text(PhoneOffer.message).font(.system(size: 13)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    // Filled by hand: the card never takes focus, and AppKit greys a prominent button in a window
                    // that isn't key.
                    Button("Not Now") { answer(false) }
                        .buttonStyle(OfferButton(prominent: false))
                    Button("Turn On") { answer(true) }
                        .buttonStyle(OfferButton(prominent: true))
                }
                .padding(.top, 9)
            }
        }
        .padding(14)
        .frame(width: Self.size.width - 24, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: p.mat))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color(nsColor: p.matEdge), lineWidth: p.edgeWidth))
                .shadow(color: .black.opacity(Double(p.shadowOpacity) * 0.6), radius: 10, y: 4)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(PhoneOffer.title)
    }

    /// The answers: Turn On in YummyOrange's colour with white words, Not Now in a quiet grey; both darken when pressed.
    struct OfferButton: ButtonStyle {
        let prominent: Bool
        static let fill = DWPalette.accentDeep
        @Environment(\.colorScheme) private var scheme

        func makeBody(configuration: Configuration) -> some View {
            let quiet = scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.06)
            configuration.label
                .font(.system(size: 13, weight: prominent ? .semibold : .regular))
                .foregroundStyle(prominent ? Color.white : Color.primary)
                .padding(.horizontal, 14)
                .frame(minWidth: 76, minHeight: 28)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(prominent ? Color(nsColor: Self.fill) : quiet))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.black.opacity(configuration.isPressed ? 0.15 : 0)))
                .contentShape(Rectangle())
        }
    }

    /// A Clothesline pin, drawn by the Clothesline's own art.
    struct Pin: NSViewRepresentable {
        static let size = CGSize(width: 14, height: 30)
        func makeNSView(context: Context) -> PinView { PinView(frame: CGRect(origin: .zero, size: Self.size)) }
        func updateNSView(_ view: PinView, context: Context) {}
        final class PinView: NSView {
            override var isFlipped: Bool { true }
            override var intrinsicContentSize: NSSize { Pin.size }
            override func draw(_ dirtyRect: NSRect) {
                guard let ctx = NSGraphicsContext.current?.cgContext else { return }
                ctx.saveGState()
                ctx.translateBy(x: 7, y: -ClotheslineCardMetrics.pinTop)
                ClotheslineArt.drawPin(in: ctx)
                ctx.restoreGState()
            }
        }
    }
}
