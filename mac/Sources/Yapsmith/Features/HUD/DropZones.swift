import SwiftUI

/// Where the pill can dock: the screen dims green and the three spots show as soft capsules, the one it would land in
/// brighter and slightly larger.
struct DropZones: View {
    let area: NSRect // the docking area of `screen`
    let screen: NSRect
    var nearest: HUD.Edge
    @State private var shown = false

    var body: some View {
        ZStack {
            HUDColor.dim.opacity(0.65)
            ForEach(HUD.Edge.allCases, id: \.self) { edge in
                let lit = edge == nearest, size = edge == .bottom ? CGSize(width: 180, height: 84) : CGSize(width: 72, height: 104)
                Capsule().fill(lit ? HUDColor.accent : HUDColor.zone.opacity(0.42))
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(lit ? 1.08 : 1)
                    .position(local(edge.point(12 + (edge == .bottom ? 42 : 36), in: area))) // 12 pt in from the edge, to the zone's centre
            }
        }
        .animation(.easeOut(duration: 0.15), value: nearest)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.easeIn(duration: 0.12)) { shown = true } }
    }

    /// `point` in this view's top-left coordinates.
    private func local(_ point: NSPoint) -> CGPoint { CGPoint(x: point.x - screen.minX, y: screen.maxY - point.y) }
}
