import AppKit
import SwiftUI

/// Small pill docked to an edge of the screen: listening, progress, results and errors.
@MainActor
enum HUD {
    enum Style { case progress, done, error }
    /// Like Wispr Flow's flow bar: the pill only sits bottom centre or middle of the left or right edge.
    enum Edge: String, CaseIterable { case bottom, left, right }

    /// The pill's window, plus the check that keeps it on the screen with the mouse.
    private static let panel: NSPanel = {
        let panel = floatingPanel()
        panel.hasShadow = true
        // ponytail: polls every 400 ms like Wispr does; a global mouse-moved monitor would skip the idle wakeups.
        // Default run loop mode, so it pauses while the user drags the pill.
        Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { _ in MainActor.assumeIsolated { follow() } }
        return panel
    }()
    private static var hideTask: Task<Void, Never>?
    private static var resting = false // showing the dash, which a drop redraws for its new edge

    /// The edge the user dragged the pill to.
    private static var edge: Edge {
        get { UserDefaults.standard.string(forKey: "pillEdge").flatMap(Edge.init) ?? .bottom }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "pillEdge") }
    }

    /// `onClick`: a click runs it instead of dragging, and the pill stays long enough to reach (an undo).
    static func show(_ text: String, _ style: Style, onClick: (() -> Void)? = nil) {
        if style == .error { Log.add("Error shown: \(text)") }
        let seconds: Double? = switch style {
        case .progress: nil // stays until something replaces it
        case .done: 1.5
        case .error: 2.5
        }
        present(.message(text, style), hideAfter: onClick == nil ? seconds : 4, onClick: onClick)
    }

    /// While dictating: the waveform, plus the timer, the hands-free hint or the command prompt.
    static func listen(_ mode: Dictation.Mode, since start: Date) {
        present(.listening(mode, since: start), hideAfter: nil)
    }

    /// Dictation with no text box to type into: the text in a card, one click to copy (Wispr's "dynamic island").
    static func offer(_ text: String) {
        place(DragView(NSHostingView(rootView: CopyCard(text: text))) {
            TextBridge.copy(text)
            show("Copied", .done)
        }, hideAfter: 20)
    }

    /// Back to the resting dash. Dragging the dash chooses where the pill appears, like Wispr Flow's.
    static func hide() {
        guard Settings.shared.showRestingBar else {
            hideTask?.cancel()
            panel.orderOut(nil)
            return
        }
        present(.rest, hideAfter: nil)
    }

    private static func present(_ content: Pill.Content, hideAfter seconds: Double?, onClick: (() -> Void)? = nil) {
        let resting = if case .rest = content { true } else { false }
        place(DragView(NSHostingView(rootView: Pill(content: content, edge: edge, meter: .shared)), onClick: onClick), hideAfter: seconds, resting: resting)
    }

    private static func place(_ view: DragView, hideAfter seconds: Double?, resting: Bool = false) {
        hideTask?.cancel()
        self.resting = resting
        let size = view.frame.size // before it becomes the content view, which resizes it to the panel's old size
        panel.contentView = view
        if let screen = mouseScreen { panel.setFrame(edge.frame(size, in: dockArea(screen)), display: true) }
        panel.orderFrontRegardless()
        guard let seconds else { return }
        hideTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { hide() }
        }
    }

    /// The pill's frame while it's on screen; for `--pill-test`.
    static var shownFrame: NSRect? { panel.isVisible ? panel.frame : nil }

    private static var mouseScreen: NSScreen? { NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main }

    /// The part of a screen the pill docks in, measured like Wispr: clear of the menu bar, and of the Dock only while
    /// the Dock shows. In a full-screen app the Dock is gone, so the pill drops to the bottom of the screen.
    private static func dockArea(_ screen: NSScreen) -> NSRect {
        if dockShowing { return screen.visibleFrame }
        var area = screen.frame
        area.size.height = screen.visibleFrame.maxY - area.minY
        return area
    }

    /// Whether the Dock is on screen: its window, at the Dock's level, leaves the window list in a full-screen app.
    /// ponytail: the same window list Wispr's helper polls; fine at the 400 ms follow rate.
    private static var dockShowing: Bool {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        let level = Int(CGWindowLevelForKey(.dockWindow))
        return windows.contains { $0[kCGWindowOwnerName as String] as? String == "Dock" && $0[kCGWindowLayer as String] as? Int == level }
    }

    /// Keeps the pill on the screen with the mouse: a jump to another screen snaps, a small shift (the Dock showing) glides.
    private static func follow() {
        guard panel.isVisible, let screen = mouseScreen else { return }
        let target = edge.frame(panel.frame.size, in: dockArea(screen))
        guard target != panel.frame else { return }
        let glide = abs(target.minX - panel.frame.minX) < 100 && abs(target.minY - panel.frame.minY) < 100
        panel.setFrame(target, display: true, animate: glide)
    }

    /// Drags the pill over Wispr's drop zones, then docks it at the lit one. Under 5 pt of movement is a click.
    private static func drag() {
        let start = NSEvent.mouseLocation, origin = panel.frame.origin
        var overlay: NSHostingView<DropZones>? // on the mouse's screen, from the first real move
        panel.trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: .infinity, mode: .eventTracking) { event, stop in
            guard event?.type == .leftMouseDragged else { stop.pointee = true; return }
            let mouse = NSEvent.mouseLocation
            guard overlay != nil || hypot(mouse.x - start.x, mouse.y - start.y) > 5, let screen = mouseScreen else { return }
            panel.setFrameOrigin(NSPoint(x: origin.x + mouse.x - start.x, y: origin.y + mouse.y - start.y))
            if overlay?.rootView.screen != screen.frame { // first move, or onto another screen
                overlay?.window?.orderOut(nil)
                overlay = showZones(on: screen)
            }
            if let zones = overlay { zones.rootView.nearest = Edge.nearest(to: mouse, in: zones.rootView.area) }
        }
        guard let zones = overlay else { return }
        edge = zones.rootView.nearest
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            zones.window?.animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated { zones.window?.orderOut(nil) }
        }
        // Blocks until it lands, so a still-running animation can't undo the redraw below.
        panel.setFrame(edge.frame(panel.frame.size, in: zones.rootView.area), display: true, animate: true)
        if resting { hide() } // the dash turns upright or flat for its new edge
    }

    /// Dims `screen` under the dragged pill and shows the three drop zones on it. AppKit keeps the window alive
    /// while it's on screen and frees it once it's ordered out.
    private static func showZones(on screen: NSScreen) -> NSHostingView<DropZones> {
        let zones = NSHostingView(rootView: DropZones(area: dockArea(screen), screen: screen.frame, nearest: edge))
        let window = floatingPanel()
        window.ignoresMouseEvents = true
        window.contentView = zones
        window.setFrame(screen.frame, display: true)
        window.order(.below, relativeTo: panel.windowNumber)
        return zones
    }

    /// A borderless, see-through panel over other apps (and the menu bar) on every Space.
    static func floatingPanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }

    /// Covers the pill so every click drags it to an edge, or runs `onClick`; SwiftUI's own views would swallow the
    /// click. It reaches 6 pt past its content, Wispr's hot area, so the pill is easy to grab. `Edge.frame` counts on it.
    private final class DragView: NSView {
        private let onClick: (() -> Void)?
        init(_ content: NSView, onClick: (() -> Void)? = nil) {
            self.onClick = onClick
            let size = content.fittingSize
            super.init(frame: NSRect(x: 0, y: 0, width: size.width + 12, height: size.height + 12))
            content.frame = bounds.insetBy(dx: 6, dy: 6)
            content.autoresizingMask = [.width, .height]
            addSubview(content)
        }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { if let onClick { onClick() } else { HUD.drag() } }
    }

    /// A small dark capsule like Wispr Flow's: a live waveform while listening, a word or two otherwise.
    private struct Pill: View {
        enum Content {
            case rest // the idle dash
            case listening(Dictation.Mode, since: Date)
            case message(String, Style)
        }

        let content: Content
        let edge: Edge
        @ObservedObject var meter: Meter

        var body: some View {
            if case .rest = content {
                // Resting dash: always there, drag it to move the pill. Wispr's 40×8 bar, upright on a side edge.
                let size = edge.along(CGSize(width: 40, height: 8))
                Capsule().fill(.black.opacity(0.5)).overlay(Capsule().strokeBorder(.white.opacity(0.5)))
                    .frame(width: size.width, height: size.height)
            } else {
                capsule
            }
        }

        private var capsule: some View {
            HStack(spacing: 8) {
                switch content {
                case .rest: EmptyView()
                case .listening(let mode, let start):
                    if mode == .command {
                        Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(UI.accentText)
                    }
                    waveform
                    switch mode {
                    case .dictate:
                        // Fixed width: the panel is sized once, so the text must not grow as the seconds tick.
                        TimelineView(.periodic(from: start, by: 1)) { context in
                            Text(Duration.seconds(context.date.timeIntervalSince(start)).formatted(.time(pattern: .minuteSecond)))
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced)).foregroundStyle(UI.secondary)
                                .frame(width: 34, alignment: .leading)
                        }
                    case .handsFree: label("tap \(Settings.shared.dictationKey.label) to finish", UI.secondary)
                    case .command: label("Say what to change", UI.ink)
                    }
                case .message(let text, let style):
                    switch style {
                    case .progress: ProgressView().controlSize(.mini).tint(.white)
                    case .done: Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.green)
                    case .error: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(UI.dangerText)
                    }
                    if !text.isEmpty { label(text, UI.ink) }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(.black.opacity(0.88)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
            .fixedSize()
            .environment(\.colorScheme, .dark) // dark in both appearances, like the palette
        }

        private func label(_ text: String, _ color: Color) -> some View {
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(color)
        }

        /// Bars follow the microphone level; a gentle wobble keeps them alive between buffers.
        private var waveform: some View {
            TimelineView(.animation) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let loudness = min(1, sqrt(Double(meter.level)) * 3)
                HStack(spacing: 2.5) {
                    ForEach(0..<9, id: \.self) { bar in
                        let shape = [0.45, 0.65, 0.85, 1, 0.9, 1, 0.85, 0.65, 0.45][bar]
                        let wobble = 0.65 + 0.35 * sin(time * 9 + Double(bar) * 1.3)
                        Capsule().fill(.white)
                            .frame(width: 2.5, height: 3 + 15 * loudness * shape * wobble)
                    }
                }
                .frame(height: 18)
                .animation(.easeOut(duration: 0.08), value: meter.level)
            }
        }
    }
}

/// Wispr's geometry for each edge, in AppKit's bottom-left coordinates.
extension HUD.Edge {
    /// The point `inset` in from this edge of `area`, centred along it.
    func point(_ inset: CGFloat, in area: NSRect) -> NSPoint {
        switch self {
        case .bottom: NSPoint(x: area.midX, y: area.minY + inset)
        case .left: NSPoint(x: area.minX + inset, y: area.midY)
        case .right: NSPoint(x: area.maxX - inset, y: area.midY)
        }
    }

    /// `size` laid along this edge: as is on the bottom, turned upright on a side.
    func along(_ size: CGSize) -> CGSize { self == .bottom ? size : CGSize(width: size.height, height: size.width) }

    /// Where a panel of `size` docks within `area` (a screen's `dockArea`), at Wispr's exact spot: the panel, the
    /// pill plus DragView's 6 pt hot area, sits 8 pt above the bottom or flush with a side. So the pill itself shows
    /// 14 pt above the bottom, or 6 pt in from a side.
    func frame(_ size: NSSize, in area: NSRect) -> NSRect {
        let center = self == .bottom ? point(8 + size.height / 2, in: area) : point(size.width / 2, in: area)
        return NSRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }

    /// The edge a drop at `mouse` docks to: the nearest of Wispr's anchors, 23 pt up from the bottom or 18 pt in from a side.
    static func nearest(to mouse: NSPoint, in area: NSRect) -> Self {
        func distance(_ edge: Self) -> CGFloat {
            let anchor = edge.point(edge == .bottom ? 23 : 18, in: area)
            return hypot(anchor.x - mouse.x, anchor.y - mouse.y)
        }
        return allCases.min { distance($0) < distance($1) }!
    }
}

/// What was dictated when no text box had focus, with a Copy button. The whole card is the click target.
private struct CopyCard: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text).font(.system(size: 13)).foregroundStyle(UI.ink).lineLimit(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Text("Saved to Notes · no text box was selected").font(.system(size: 11)).foregroundStyle(UI.secondary)
                Spacer()
                Label("Copy", systemImage: "doc.on.doc").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 5).background(Capsule().fill(UI.accent))
            }
        }
        .padding(14)
        .frame(width: 380)
        .background(RoundedRectangle(cornerRadius: 16).fill(.black.opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.12)))
        .fixedSize(horizontal: false, vertical: true)
        .environment(\.colorScheme, .dark) // dark in both appearances, like the pill
    }
}

/// Wispr's drop zones: the screen dims and the three spots the pill can dock to show as soft capsules, the one it
/// would land in brighter and slightly larger. Sizes and colours are Wispr's.
private struct DropZones: View {
    let area: NSRect // the docking area of `screen`
    let screen: NSRect
    var nearest: HUD.Edge
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.6)
            ForEach(HUD.Edge.allCases, id: \.self) { edge in
                let lit = edge == nearest, size = edge.along(CGSize(width: 124, height: 86))
                Capsule().fill(.white.opacity(lit ? 0.8 : 0.4))
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(lit ? 1.08 : 1)
                    .position(local(edge.point(10 + 43, in: area))) // 10 pt in from the edge, to the zone's centre
            }
        }
        .animation(.easeOut(duration: 0.15), value: nearest)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.easeIn(duration: 0.12)) { shown = true } }
    }

    /// `point` in this view's top-left coordinates.
    private func local(_ point: NSPoint) -> CGPoint { CGPoint(x: point.x - screen.minX, y: screen.maxY - point.y) }
}

/// The microphone's loudness for the pill's waveform, updated from the audio tap.
@MainActor
final class Meter: ObservableObject {
    static let shared = Meter()
    @Published var level: Float = 0
}
