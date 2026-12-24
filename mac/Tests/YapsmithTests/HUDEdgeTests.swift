import AppKit
import Testing
@testable import Yapsmith

struct HUDEdgeTests {
    @Test("Where the pill docks") func whereThePillDocks() {
        let screen = NSRect(x: 0, y: 25, width: 1440, height: 850), dash = NSSize(width: 52, height: 20)
        #expect(HUD.Edge.bottom.frame(dash, in: screen) == NSRect(x: 694, y: 33, width: 52, height: 20), "Wispr's bar: 14 pt up")
        #expect(HUD.Edge.right.frame(NSSize(width: 20, height: 52), in: screen) == NSRect(x: 1420, y: 424, width: 20, height: 52), "6 pt in")
    }

    @Test("A drop goes to the nearest edge") func aDropGoesToTheNearestEdge() {
        let screen = NSRect(x: 0, y: 25, width: 1440, height: 850)
        #expect(HUD.Edge.nearest(to: NSPoint(x: 900, y: 120), in: screen) == .bottom)
        #expect(HUD.Edge.nearest(to: NSPoint(x: 60, y: 500), in: screen) == .left)
        #expect(HUD.Edge.nearest(to: NSPoint(x: 1400, y: 300), in: screen) == .right, "pill drops on the nearest edge")
    }
}
