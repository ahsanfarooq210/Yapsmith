import AppKit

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
