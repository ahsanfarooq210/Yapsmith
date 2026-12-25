import SwiftUI

extension HUD {
    /// A small dark pill, in light and dark alike: a live waveform while listening, a few words otherwise.
    struct Pill: View {
        enum Content {
            case rest // the idle dash
            case listening(Dictation.Mode, since: Date, app: String, how: String)
            case message(String, Style, badge: String? = nil)
        }

        let content: Content
        let edge: Edge
        @ObservedObject var meter: Meter
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            if case .rest = content {
                // Always there, drag it to move the pill. Upright on a side edge.
                let size = edge.along(CGSize(width: 40, height: 7))
                Capsule().fill(HUDColor.background).overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
                    .frame(width: size.width, height: size.height)
            } else {
                HStack(spacing: 10) { inside }
                    .padding(.horizontal, 16).frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 20, style: .circular).fill(HUDColor.background).strokeBorder(HUDColor.ring))
                    .fixedSize()
            }
        }

        @ViewBuilder private var inside: some View {
            switch content {
            case .rest: EmptyView()
            case .listening(let mode, let start, let app, let how):
                if mode == .command { symbol("sparkle", HUDColor.accent) }
                waveform
                switch mode {
                case .dictate:
                    // Fixed width: the panel is sized once, so the text must not grow as the seconds tick.
                    TimelineView(.periodic(from: start, by: 1)) { context in
                        Text(Duration.seconds(context.date.timeIntervalSince(start)).formatted(.time(pattern: .minuteSecond)))
                            .font(.app(12.5, .medium)).monospacedDigit().foregroundStyle(HUDColor.secondary)
                            .frame(width: 32, alignment: .leading)
                    }
                    destination(app, how)
                case .handsFree:
                    label("Tap \(Settings.shared.dictationKey.label) to finish")
                    destination(app, how)
                case .command: label("Say what to change")
                }
            case .message(let text, let style, let badge):
                switch style {
                case .progress: dots
                case .done: symbol("checkmark", HUDColor.accent)
                case .info(let name): symbol(name, HUDColor.accent)
                case .error: symbol("exclamationmark.circle", HUDColor.problem)
                }
                label(text)
                if let badge {
                    Text(badge).font(.app(12, .medium)).foregroundStyle(HUDColor.text)
                        .padding(.horizontal, 7).frame(height: 21)
                        .background(RoundedRectangle(cornerRadius: 6).fill(HUDColor.button))
                }
            }
        }

        private func label(_ text: String, _ color: Color = HUDColor.text) -> some View {
            Text(text).font(.app(13, .medium, for: text)).foregroundStyle(color)
        }

        private func symbol(_ name: String, _ color: Color) -> some View {
            Image(systemName: name).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(color).accessibilityHidden(true)
        }

        private func destination(_ app: String, _ how: String) -> some View {
            HStack(spacing: 7) {
                Rectangle().fill(HUDColor.ring).frame(width: 1, height: 16).padding(.trailing, 3)
                AppIcon(name: app, size: 18)
                label(how, HUDColor.secondary)
            }
        }

        /// Three dots taking turns while Yapsmith works.
        private var dots: some View {
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { dot in
                        Circle().fill(HUDColor.secondary).frame(width: 5, height: 5)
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
                            .frame(width: 2.5, height: 3 + 17 * loudness * shape * wobble)
                    }
                }
                .frame(height: 20)
                .animation(.easeOut(duration: 0.08), value: meter.level)
            }
        }
    }
}
