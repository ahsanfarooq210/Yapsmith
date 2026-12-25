import AppKit
import SwiftUI

/// Small pill docked to an edge of the screen: listening, progress, results and errors.
@MainActor
enum HUD {
    enum Style {
        case progress, done, error
        case info(String) // with this symbol
    }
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
        get { UserDefaults.app.string(forKey: "pillEdge").flatMap(Edge.init) ?? .bottom }
        set { UserDefaults.app.set(newValue.rawValue, forKey: "pillEdge") }
    }

    /// `badge`: what undoes it, a key or "Undo". `onClick`: a click runs it instead of dragging, and the pill stays long
    /// enough to reach.
    static func show(_ text: String, _ style: Style, badge: String? = nil, onClick: (() -> Void)? = nil) {
        var seconds: Double? = 1.5
        switch style {
        case .progress: seconds = nil // stays until something replaces it
        case .error: seconds = 2.5; Log.add("Error shown: \(text)")
        case .done, .info: break
        }
        present(.message(text, style, badge: badge), hideAfter: onClick == nil ? seconds : 4, onClick: onClick)
    }

    static func copied() { show("Copied", .info("square.on.square")) }

    /// While dictating: the waveform, plus the timer, the hands-free hint or the command prompt, then where the words
    /// go and `how` they'll be written.
    static func listen(_ mode: Dictation.Mode, since start: Date, app: String, how: String) {
        present(.listening(mode, since: start, app: app, how: how), hideAfter: nil)
    }

    /// Dictation with no text box to type into: the text in a card, one click to copy (Wispr's "dynamic island").
    static func offer(_ text: String) {
        place(DragView(NSHostingView(rootView: CopyCard(text: text))) {
            TextBridge.copy(text)
            copied()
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
        let wasResting = resting
        panel.trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: .infinity, mode: .eventTracking) { event, stop in
            guard event?.type == .leftMouseDragged else { stop.pointee = true; return }
            let mouse = NSEvent.mouseLocation
            guard overlay != nil || hypot(mouse.x - start.x, mouse.y - start.y) > 5, let screen = mouseScreen else { return }
            if overlay == nil, wasResting { present(.message("Drop at an edge", .info("pin")), hideAfter: nil) } // the dash is too small to follow
            let grabbed = wasResting ? NSPoint(x: start.x - panel.frame.width / 2, y: start.y - panel.frame.height / 2) : origin
            panel.setFrameOrigin(NSPoint(x: grabbed.x + mouse.x - start.x, y: grabbed.y + mouse.y - start.y))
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
        if wasResting || resting { hide() } // back to the dash, upright or flat for its new edge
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
}
