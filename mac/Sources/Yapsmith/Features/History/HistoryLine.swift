import SwiftUI

/// One entry on one line: app, what Yapsmith typed, when. Before and after live in History's detail pane.
struct HistoryLine: View {
    let entry: HistoryEntry
    let when: String
    var iconSize: CGFloat = 20
    var selected = false

    var body: some View {
        HStack(spacing: 12) {
            AppIcon(name: entry.app, size: iconSize)
            Text(entry.result).font(.app(14, selected ? .bold : .medium, for: entry.result)).lineLimit(1).foregroundStyle(UI.ink)
            Spacer(minLength: 8)
            Text(when).font(.app(iconSize > 20 ? 13 : 12, selected ? .bold : .regular)).monospacedDigit()
                .foregroundStyle(selected ? UI.ink : UI.secondary).fixedSize()
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("\(entry.action) in \(entry.app)")
    }
}
