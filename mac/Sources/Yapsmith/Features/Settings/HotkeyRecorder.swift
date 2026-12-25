import AppKit
import SwiftUI

/// Click, then press the new shortcut. Esc cancels, Delete resets to the default.
struct HotkeyRecorder: View {
    let id: String
    @State private var label = ""
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 10) {
            if recording { Text("esc cancels · delete resets").font(.app(12)).foregroundStyle(UI.secondary) }
            Button { recording ? stop() : start() } label: {
                Text(recording ? "Press keys…" : label)
                    .font(recording ? .app(13, .semibold) : .keys(14)).foregroundStyle(UI.ink)
                    .padding(.horizontal, 10).frame(minWidth: 58, minHeight: 30)
                    // A key: the darker shape behind shows as its thicker bottom edge.
                    .background(RoundedRectangle(cornerRadius: 8).fill(UI.surface).padding([.top, .horizontal], 1).padding(.bottom, 2))
                    .background(RoundedRectangle(cornerRadius: 9).fill(recording ? UI.accent : UI.field))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .onAppear { label = Hotkeys.shortcut(id).label }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch event.keyCode {
            case 53: break // Esc: keep the old one
            case 51: Hotkeys.set(id, nil) // Delete: back to default
            default:
                guard let shortcut = Hotkeys.shortcut(from: event) else { return nil } // needs a modifier
                Hotkeys.set(id, shortcut)
            }
            label = Hotkeys.shortcut(id).label
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}
