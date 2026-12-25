import AppKit
import SwiftUI

/// Every shortcut. Click one, then press the new keys. Esc keeps the old one, Delete goes back to the default.
struct HotkeyList: View {
    @State private var recording: String?
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                ForEach(Hotkeys.actions, id: \.id) { action in
                    let active = recording == action.id, label = Hotkeys.shortcut(action.id).label
                    Button { active ? stop() : start(action.id) } label: {
                        HStack {
                            Text(action.title).font(.app(13.5))
                            Spacer()
                            Text(active ? "Press keys…" : label).font(.app(13, .medium)).foregroundStyle(active ? UI.accentText : UI.ink)
                                .padding(.horizontal, 9).frame(minWidth: 40, minHeight: 25)
                                .background(RoundedRectangle(cornerRadius: 6).fill(active ? UI.tint : UI.surface).strokeBorder(active ? UI.accent : UI.field, lineWidth: active ? 1.5 : 1))
                        }
                        .padding(.horizontal, 16).frame(height: 36).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Change \(action.title), now \(label)")
                    Line()
                }
            }
            HStack(spacing: 18) {
                if recording != nil {
                    hint("esc", "keeps the old one")
                    hint("delete", "goes back to the default")
                } else {
                    Text("Click a shortcut to change it.")
                    hint("esc", "cancels a dictation")
                    hint("⌘Z", "undoes")
                }
            }
            .font(.app(12.5)).foregroundStyle(UI.secondary).padding(.horizontal, 16)
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func hint(_ key: String, _ what: String) -> some View {
        HStack(spacing: 7) { KeyCap(key); Text(what) }
    }

    private func start(_ id: String) {
        stop()
        recording = id
        Hotkeys.pause() // or pressing one that's taken would run it instead of recording it
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch event.keyCode {
            case 53: break // Esc: keep the old one
            case 51: Hotkeys.set(id, nil) // Delete: back to default
            default:
                guard let shortcut = Hotkeys.shortcut(from: event) else { return nil } // needs a modifier
                Hotkeys.set(id, shortcut)
            }
            stop()
            return nil
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        recording = nil
        Hotkeys.apply()
    }
}
