import SwiftUI

/// Three stops from "keep my words" to "make it read well". Apps can pick their own in App styles.
struct LevelSlider: View {
    @Binding var level: CleanupLevel
    @FocusState private var focused: Bool
    private let width: CGFloat = 240, knob: CGFloat = 20

    var body: some View {
        let levels = CleanupLevel.allCases
        let position = CGFloat(index) / CGFloat(levels.count - 1)
        VStack(spacing: 2) {
            ZStack(alignment: .leading) {
                Capsule().fill(UI.field).frame(height: 6)
                Capsule().fill(UI.accent).frame(width: knob / 2 + position * (width - knob), height: 6)
                Circle().fill(.white).frame(width: knob, height: knob)
                    .overlay(Circle().strokeBorder(focused ? UI.accent : .clear, lineWidth: 2))
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    .offset(x: position * (width - knob))
            }
            .frame(height: 22).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                move(to: Int(((drag.location.x - knob / 2) / (width - knob) * CGFloat(levels.count - 1)).rounded()))
            })
            // Arrow keys work once it has keyboard focus, like the system slider.
            .focusable(interactions: .activate).focused($focused).focusEffectDisabled()
            .onKeyPress(.leftArrow) { move(to: index - 1); return .handled }
            .onKeyPress(.rightArrow) { move(to: index + 1); return .handled }
            HStack {
                ForEach(levels, id: \.self) { option in
                    Text(option.rawValue).font(.app(12, option == level ? .bold : .regular))
                        .foregroundStyle(option == level ? UI.ink : UI.secondary)
                    if option != levels.last { Spacer() }
                }
            }
        }
        .frame(width: width)
        .accessibilityElement().accessibilityLabel("How much to change").accessibilityValue(level.rawValue)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: move(to: index + 1)
            case .decrement: move(to: index - 1)
            @unknown default: break
            }
        }
    }

    private var index: Int { CleanupLevel.allCases.firstIndex(of: level) ?? 1 }

    private func move(to index: Int) {
        let levels = CleanupLevel.allCases
        let new = levels[min(max(index, 0), levels.count - 1)]
        if new != level { level = new }
    }
}
