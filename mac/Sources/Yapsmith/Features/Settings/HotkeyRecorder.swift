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
            if recording { Text("esc cancels · delete resets").font(.caption).foregroundStyle(UI.secondary) }
            Button { recording ? stop() : start() } label: {
                Text(recording ? "Press keys…" : label)
                    .font(recording ? .callout.weight(.medium) : .system(.body, design: .monospaced))
                    .frame(minWidth: 72)
            }
            .buttonStyle(.bordered)
            .tint(recording ? UI.accent : nil)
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
