import SwiftUI

/// One entry: when, what Yapsmith typed, where. Open, it shows what you said beside it and what changed.
struct JournalRow: View {
    let item: JournalItem
    let query: String
    let isOpen: Bool
    let toggle: () -> Void
    let delete: () -> Void

    /// Wide enough for "10:42 AM" where the clock runs to 12.
    private static let timeWidth: CGFloat = [.oneToTwelve, .zeroToEleven].contains(Locale.current.hourCycle) ? 60 : 42

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(item.date.formatted(date: .omitted, time: .shortened)).font(.app(12.5)).monospacedDigit().foregroundStyle(UI.secondary)
                .lineLimit(1).frame(width: Self.timeWidth, alignment: .leading).padding(.top, 2)
            if isOpen { opened } else { closed }
        }
        .padding(.vertical, isOpen ? 10 : 12)
        .overlay(alignment: .bottom) { Line() }
        .contextMenu {
            Button("Copy") { copy(item.text) }
            if let original { Button("Copy original") { copy(original) } }
            Button(isOpen ? "Close" : original == nil ? "Open" : "Show what changed", action: toggle)
            if item.note != nil { Button("Delete note", action: delete) }
        }
    }

    /// nil for a typed note, and for text the palette wrote from nothing.
    private var original: String? { item.entry.flatMap { $0.original.isEmpty ? nil : $0.original } }

    private var closed: some View {
        HStack(alignment: .top, spacing: 0) {
            Button(action: toggle) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(found).font(.app(14.5, for: item.text)).lineSpacing(3).lineLimit(3).multilineTextAlignment(.leading).reading(item.text)
                    source(item.label)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows what changed")
            HStack(spacing: 0) {
                if item.note != nil { IconButton("trash", "Delete note", action: delete) }
                IconButton("square.on.square", "Copy") { copy(item.text) }
            }
            .padding(.leading, 14).padding(.top, -4)
        }
    }

    private var opened: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                source(item.detail)
                Spacer()
                IconButton("xmark", "Close", size: 24, action: toggle).padding(.vertical, -4).padding(.trailing, -4)
            }
            if let original {
                let parts = WordDiff.diff(original, item.text), similar = ChangeText.mostlySame(parts, original)
                let voice = item.entry?.isVoice == true
                HStack(alignment: .top, spacing: 24) {
                    column(voice ? "You said" : "Before", original, similar ? ChangeText.marked(original, parts, as: .removed) : AttributedString(original))
                    column(!voice ? "After" : item.note == nil ? "Yapsmith typed" : "Kept", item.text,
                           similar ? ChangeText.marked(item.text, parts, as: .added) : AttributedString(item.text))
                }
            } else {
                Text(item.text).font(.app(14.5, for: item.text)).lineSpacing(4).textSelection(.enabled).reading(item.text)
            }
            HStack(spacing: 6) {
                Button { copy(item.text) } label: { Label("Copy", systemImage: "square.on.square") }.buttonStyle(AppButton(look: .outlined, height: 30))
                if let original { Button("Copy original") { copy(original) }.buttonStyle(AppButton(look: .quiet, height: 30)) }
                if item.note != nil {
                    Button(action: delete) { Label("Delete note", systemImage: "trash") }.buttonStyle(AppButton(look: .quiet, height: 30))
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 10).fill(UI.canvas))
        .padding(.top, -4)
    }

    private func column(_ title: String, _ plain: String, _ text: AttributedString) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.app(12, .medium)).foregroundStyle(UI.secondary)
            Text(text).font(.app(14.5, for: plain)).lineSpacing(4).textSelection(.enabled).reading(plain)
        }
    }

    private func source(_ label: String) -> some View {
        HStack(spacing: 7) {
            if item.note != nil {
                Image(systemName: "pin").font(.system(size: 9, weight: .semibold)).frame(width: 16, height: 16)
                    .background(RoundedRectangle(cornerRadius: 4).fill(UI.control))
            } else {
                AppIcon(name: item.app, size: 16)
            }
            Text(label).font(.app(12.5, for: label)).lineLimit(1)
        }
        .foregroundStyle(UI.secondary)
    }

    /// The text with what was searched for marked.
    private var found: AttributedString {
        var text = AttributedString(item.text)
        if !query.isEmpty, let range = text.range(of: query, options: .caseInsensitive) { text[range].swiftUI.backgroundColor = UI.heat[2] }
        return text
    }

    private func copy(_ text: String) {
        TextBridge.copy(text)
        HUD.copied()
    }
}
