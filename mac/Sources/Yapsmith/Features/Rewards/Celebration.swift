import AppKit
import SwiftUI

/// Apple Watch–style moment when an award is earned: the medal spins in over a burst of confetti, then fades away.
@MainActor
enum Celebration {
    struct Item {
        let heading: String
        let title: String
        let detail: String
        let symbol: String
        let tint: Color
    }

    private static let panel: NSPanel = {
        let panel = HUD.floatingPanel()
        panel.hasShadow = false
        return panel
    }()
    private static var hideTask: Task<Void, Never>?

    static func show(_ item: Item, more: Int) {
        let view = CelebrationView(item: item, more: more) {
            panel.orderOut(nil)
            (NSApp.delegate as? AppDelegate)?.showHome(.rewards)
        }
        let host = NSHostingView(rootView: view)
        let size = NSSize(width: 360, height: 380)
        panel.contentView = host
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrame(NSRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2, width: size.width, height: size.height), display: true)
        }
        panel.orderFrontRegardless()
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { panel.orderOut(nil) }
        }
    }
}

/// The medal spins in and confetti falls; clicking opens Rewards.
struct CelebrationView: View {
    let item: Celebration.Item
    let more: Int
    let open: () -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28).fill(.black.opacity(0.94))
                .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.12)))
            Confetti(colors: [item.tint, UI.medalWords, UI.medalTime, UI.medalStreak, UI.medalAward], falling: shown)
                .clipShape(RoundedRectangle(cornerRadius: 28))
            VStack(spacing: 10) {
                Text(item.heading).font(.system(size: 13, weight: .semibold)).foregroundStyle(item.tint).textCase(.uppercase)
                Medal(symbol: item.symbol, tint: item.tint, size: 120)
                    .scaleEffect(shown ? 1 : 0.2)
                    .rotation3DEffect(.degrees(shown ? 0 : 540), axis: (x: 0, y: 1, z: 0))
                    .shadow(color: item.tint.opacity(0.6), radius: shown ? 24 : 0)
                    .padding(.vertical, 6)
                Text(item.title).font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                Text(item.detail).font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
                if more > 0 { Text("+\(more) more in Rewards").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6)) }
            }
            .multilineTextAlignment(.center)
            .padding(24)
            .opacity(shown ? 1 : 0)
        }
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.65)) { shown = true } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Paper bits that drop from above the card once `falling` turns on.
private struct Confetti: View {
    let colors: [Color]
    let falling: Bool
    // Fixed scatter so every celebration looks the same and nothing re-randomizes on redraw.
    private let bits: [(x: CGFloat, delay: Double, spin: Double, width: CGFloat)] = (0..<36).map { index in
        let seed = Double(index)
        return (CGFloat((seed * 0.618).truncatingRemainder(dividingBy: 1)), (seed * 0.37).truncatingRemainder(dividingBy: 0.6),
                (seed * 97).truncatingRemainder(dividingBy: 360), index.isMultiple(of: 3) ? 10 : 6)
    }

    var body: some View {
        GeometryReader { box in
            ForEach(bits.indices, id: \.self) { index in
                let bit = bits[index]
                RoundedRectangle(cornerRadius: 1.5).fill(colors[index % colors.count])
                    .frame(width: bit.width, height: 4)
                    .rotationEffect(.degrees(falling ? bit.spin + 360 : bit.spin))
                    .position(x: bit.x * box.size.width, y: falling ? box.size.height + 20 : -20)
                    .animation(.easeIn(duration: 2.2).delay(bit.delay), value: falling)
            }
        }
        .allowsHitTesting(false)
    }
}
