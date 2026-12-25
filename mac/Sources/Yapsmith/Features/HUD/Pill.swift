import SwiftUI

extension HUD {
    /// A small dark green speech bubble, the same in light and dark: a live waveform while listening, a word or two otherwise.
    struct Pill: View {
        enum Content {
            case rest // the idle dash
            case listening(Dictation.Mode, since: Date)
            case message(String, Style)
        }

        let content: Content
        let edge: Edge
        @ObservedObject var meter: Meter
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            if case .rest = content {
                // Resting dash: always there, drag it to move the pill. Wispr's 40×8 bar, upright on a side edge.
                let size = edge.along(CGSize(width: 40, height: 8))
                Capsule().fill(HUDColor.background.opacity(0.75)).overlay(Capsule().strokeBorder(HUDColor.secondary.opacity(0.75)))
                    .frame(width: size.width, height: size.height)
            } else {
                speechBubble
            }
        }

        private var speechBubble: some View {
            HStack(spacing: 9) {
                switch content {
                case .rest: EmptyView()
                case .listening(let mode, let start):
                    if mode == .command {
                        Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(HUDColor.accent)
                    }
                    waveform
                    switch mode {
                    case .dictate:
                        // Fixed width: the panel is sized once, so the text must not grow as the seconds tick.
                        TimelineView(.periodic(from: start, by: 1)) { context in
                            Text(Duration.seconds(context.date.timeIntervalSince(start)).formatted(.time(pattern: .minuteSecond)))
                                .font(.keys()).foregroundStyle(HUDColor.secondary)
                                .frame(width: 38, alignment: .leading)
                        }
                    case .handsFree: label("tap \(Settings.shared.dictationKey.label) to finish", HUDColor.secondary)
                    case .command: label("Say what to change", HUDColor.text)
                    }
                case .message(let text, let style):
                    switch style {
                    case .progress: dots
                    case .done: Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(HUDColor.done)
                    case .error: Image(systemName: "exclamationmark.circle").font(.system(size: 13, weight: .semibold)).foregroundStyle(HUDColor.problem)
                    }
                    if !text.isEmpty { label(text, HUDColor.text) }
                }
            }
            .padding(.horizontal, 16).frame(height: 38)
            .background(UnevenRoundedRectangle.bubble(radius: 19, corner: 5).fill(HUDColor.background))
            .fixedSize()
        }

        private func label(_ text: String, _ color: Color) -> some View {
            Text(text).font(.app(13, .semibold, for: text)).foregroundStyle(color)
        }

        /// Three dots taking turns while Yapsmith works.
        private var dots: some View {
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { dot in
                        Circle().fill(HUDColor.secondary).frame(width: 4, height: 4)
                            .opacity(reduceMotion ? 1 : 0.65 + 0.35 * sin(time * 5 - Double(dot) * 0.9))
                    }
                }
            }
            .accessibilityHidden(true)
        }

        /// Bars follow the microphone level; a gentle wobble keeps them alive between buffers.
        private var waveform: some View {
            TimelineView(.animation) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let loudness = min(1, sqrt(Double(meter.level)) * 3)
                HStack(spacing: 2.5) {
                    ForEach(0..<9, id: \.self) { bar in
                        let shape = [0.45, 0.65, 0.85, 1, 0.9, 1, 0.85, 0.65, 0.45][bar]
                        let wobble = reduceMotion ? 1 : 0.65 + 0.35 * sin(time * 9 + Double(bar) * 1.3)
                        Capsule().fill(HUDColor.accent)
                            .frame(width: 2.5, height: 3 + 15 * loudness * shape * wobble)
                    }
                }
                .frame(height: 18)
                .animation(.easeOut(duration: 0.08), value: meter.level)
            }
        }
    }
}
