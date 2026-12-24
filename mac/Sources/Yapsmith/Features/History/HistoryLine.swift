import SwiftUI

/// One entry on one line: app, what Yapsmith typed, when. Before and after live in History's detail pane.
struct HistoryLine: View {
    let entry: HistoryEntry
    let when: String

    var body: some View {
        HStack(spacing: 12) {
            AppIcon(name: entry.app, size: 20)
            Text(entry.result).lineLimit(1).foregroundStyle(UI.ink)
            Spacer(minLength: 8)
            Text(when).font(.callout).foregroundStyle(UI.tertiary).fixedSize()
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("\(entry.action) in \(entry.app)")
    }
}
