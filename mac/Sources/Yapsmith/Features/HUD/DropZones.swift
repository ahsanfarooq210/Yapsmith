import SwiftUI

/// Wispr's drop zones: the screen dims and the three spots the pill can dock to show as soft capsules, the one it
/// would land in brighter and slightly larger. Sizes and colours are Wispr's.
struct DropZones: View {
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
