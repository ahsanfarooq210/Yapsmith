import SwiftUI

/// Where the pill can dock: the screen dims and the three spots show as dashed outlines, the one it would land in filled.
struct DropZones: View {
    let area: NSRect // the docking area of `screen`
    let screen: NSRect
    var nearest: HUD.Edge
    @State private var shown = false

    var body: some View {
        ZStack {
            Color(0x10141E).opacity(0.42)
            ForEach(HUD.Edge.allCases, id: \.self) { edge in
                let lit = edge == nearest, size = edge == .bottom ? CGSize(width: 320, height: 60) : CGSize(width: 60, height: 220)
                RoundedRectangle(cornerRadius: 16).fill(.white.opacity(lit ? 0.3 : 0.08))
                    .strokeBorder(.white.opacity(lit ? 1 : 0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .frame(width: size.width, height: size.height)
                    .position(local(edge.point(20 + 30, in: area))) // 20 pt in from the edge, to the zone's center
            }
        }
        .animation(.easeOut(duration: 0.15), value: nearest)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.easeIn(duration: 0.12)) { shown = true } }
    }

    /// `point` in this view's top-left coordinates.
    private func local(_ point: NSPoint) -> CGPoint { CGPoint(x: point.x - screen.minX, y: screen.maxY - point.y) }
}
