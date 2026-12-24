import SwiftUI

/// Three stops from "keep my words" to "make it read well". Apps can pick their own in App styles.
struct LevelSlider: View {
    @Binding var level: CleanupLevel

    var body: some View {
        let levels = CleanupLevel.allCases
        VStack(spacing: 2) {
            Slider(value: Binding(get: { Double(levels.firstIndex(of: level) ?? 1) },
                                  set: { level = levels[Int($0.rounded())] }),
                   in: 0...Double(levels.count - 1), step: 1)
                .accessibilityValue(level.rawValue)
            HStack {
                ForEach(levels, id: \.self) { option in
                    Text(option.rawValue).font(.caption.weight(option == level ? .semibold : .regular))
                        .foregroundStyle(option == level ? UI.ink : UI.tertiary)
                    if option != levels.last { Spacer() }
                }
            }
        }
        .frame(width: 240)
    }
}
