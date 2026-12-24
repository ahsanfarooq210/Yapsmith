import SwiftUI

extension HUD {
    /// A small dark capsule like Wispr Flow's: a live waveform while listening, a word or two otherwise.
    struct Pill: View {
        enum Content {
            case rest // the idle dash
            case listening(Dictation.Mode, since: Date)
            case message(String, Style)
        }

        let content: Content
        let edge: Edge
        @ObservedObject var meter: Meter

        var body: some View {
            if case .rest = content {
                // Resting dash: always there, drag it to move the pill. Wispr's 40×8 bar, upright on a side edge.
                let size = edge.along(CGSize(width: 40, height: 8))
                Capsule().fill(.black.opacity(0.5)).overlay(Capsule().strokeBorder(.white.opacity(0.5)))
                    .frame(width: size.width, height: size.height)
            } else {
                capsule
            }
        }

        private var capsule: some View {
            HStack(spacing: 8) {
                switch content {
                case .rest: EmptyView()
                case .listening(let mode, let start):
                    if mode == .command {
                        Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(UI.accentText)
                    }
                    waveform
                    switch mode {
                    case .dictate:
                        // Fixed width: the panel is sized once, so the text must not grow as the seconds tick.
                        TimelineView(.periodic(from: start, by: 1)) { context in
                            Text(Duration.seconds(context.date.timeIntervalSince(start)).formatted(.time(pattern: .minuteSecond)))
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced)).foregroundStyle(UI.secondary)
                                .frame(width: 34, alignment: .leading)
                        }
                    case .handsFree: label("tap \(Settings.shared.dictationKey.label) to finish", UI.secondary)
                    case .command: label("Say what to change", UI.ink)
                    }
                case .message(let text, let style):
                    switch style {
                    case .progress: ProgressView().controlSize(.mini).tint(.white)
                    case .done: Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.green)
                    case .error: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(UI.dangerText)
                    }
                    if !text.isEmpty { label(text, UI.ink) }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(.black.opacity(0.88)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
            .fixedSize()
            .environment(\.colorScheme, .dark) // dark in both appearances, like the palette
        }

        private func label(_ text: String, _ color: Color) -> some View {
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(color)
        }

        /// Bars follow the microphone level; a gentle wobble keeps them alive between buffers.
        private var waveform: some View {
            TimelineView(.animation) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let loudness = min(1, sqrt(Double(meter.level)) * 3)
                HStack(spacing: 2.5) {
                    ForEach(0..<9, id: \.self) { bar in
                        let shape = [0.45, 0.65, 0.85, 1, 0.9, 1, 0.85, 0.65, 0.45][bar]
                        let wobble = 0.65 + 0.35 * sin(time * 9 + Double(bar) * 1.3)
                        Capsule().fill(.white)
                            .frame(width: 2.5, height: 3 + 15 * loudness * shape * wobble)
                    }
                }
                .frame(height: 18)
                .animation(.easeOut(duration: 0.08), value: meter.level)
            }
        }
    }
}
