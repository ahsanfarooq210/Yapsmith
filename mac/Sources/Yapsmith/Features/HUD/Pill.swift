import SwiftUI

extension HUD {
    /// A small dark pill, in light and dark alike: a live waveform while listening, a few words otherwise.
    struct Pill: View {
        enum Content {
            case listening(Dictation.Mode, since: Date, app: String, how: String)
            case message(String, Style, badge: String? = nil)
        }

        let content: Content
        @ObservedObject var meter: Meter
        @ObservedObject var buttons = PillButtons()
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            HStack(spacing: 10) { inside }
                .padding(.horizontal, 16).frame(height: 40)
                .background(Capsule().fill(HUDColor.background).strokeBorder(HUDColor.ring))
                .fixedSize()
                .coordinateSpace(name: PillButtons.space)
        }

        @ViewBuilder private var inside: some View {
            switch content {
            case .listening(let mode, let start, let app, let how):
                if mode == .command { symbol("sparkle", HUDColor.accent) }
                if mode == .handsFree { round("cancel", "xmark", "Cancel", HUDColor.button, HUDColor.text) { Dictation.shared.cancel() }.padding(.leading, -8) }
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
                    round("finish", "checkmark", "Finish", HUDColor.accent, HUDColor.background) { Dictation.shared.stop() }.padding(.trailing, -8)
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

        private func round(_ id: String, _ symbolName: String, _ title: String, _ fill: Color, _ color: Color, action: @escaping () -> Void) -> some View {
            Button(action: action) {
                Image(systemName: symbolName).font(.system(size: 10.5, weight: .bold)).foregroundStyle(color)
                    .frame(width: 24, height: 24).background(Circle().fill(fill))
                    .opacity(buttons.hovered == id ? 0.75 : 1)
            }
            .buttonStyle(.plain).accessibilityLabel(title).pressable(id, buttons, action)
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

        /// Your voice, from the middle out: loud sounds rise there and run to both ends. Still while nobody talks.
        private var waveform: some View {
            TimelineView(.animation(minimumInterval: reduceMotion ? 0.2 : nil)) { timeline in
                Canvas { canvas, size in
                    let width = 2.5, step = 4.5
                    for bar in -Meter.reach...Meter.reach {
                        let height = Wave.height(meter.level(abs(bar), at: reduceMotion ? .distantFuture : timeline.date), bar: bar)
                        let tall = width + (size.height - width) * Double(height)
                        let box = CGRect(x: size.width / 2 + Double(bar) * step - width / 2, y: (size.height - tall) / 2, width: width, height: tall)
                        // Quiet dots at rest, bright bars as they rise; softer toward the ends.
                        let fade = 1 - 0.55 * Double(abs(bar)) / Double(Meter.reach)
                        canvas.fill(Path(roundedRect: box, cornerRadius: width / 2), with: .color(HUDColor.accent.opacity(fade * (0.55 + 0.45 * min(1, Double(height) * 2.5)))))
                    }
                }
            }
            .frame(width: Double(Meter.reach * 2) * 4.5 + 2.5, height: 26)
            .accessibilityHidden(true)
        }
    }

    /// The pill while nothing is going on: a dash that grows into its options under the mouse, and shrinks back.
    struct IdlePill: View {
        let edge: Edge
        @ObservedObject var buttons: PillButtons

        /// Always there, drag it to move the pill. Upright on a side edge.
        static func dash(_ edge: Edge) -> CGSize { edge.along(CGSize(width: 40, height: 7)) }

        var body: some View {
            let size = buttons.isOpen ? buttons.openSize : Self.dash(edge)
            Options(buttons: buttons)
                .geometryGroup() // moves as one piece
                .opacity(buttons.isOpen ? 1 : 0)
                .frame(width: size.width, height: size.height)
                .background(Capsule().fill(HUDColor.background).strokeBorder(.white.opacity(buttons.isOpen ? 0.18 : 0.5), lineWidth: buttons.isOpen ? 1 : 0.5))
                .clipShape(Capsule())
                // Its window is resized before it grows and after it shrinks: this keeps it in the same spot meanwhile.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edge == .bottom ? .bottom : edge == .left ? .leading : .trailing)
                .coordinateSpace(name: PillButtons.space)
        }
    }

    struct Options: View {
        @ObservedObject var buttons: PillButtons

        var body: some View {
            HStack(spacing: 2) {
                button("dictate", "mic.fill", "Dictate", detail: Settings.shared.dictationHint) { Dictation.shared.start(.handsFree) }
                button("rewrite", "sparkle", "Rewrite", detail: Hotkeys.shortcut("palette").label) {
                    HUD.dismiss()
                    Task { await AppDelegate.perform("palette") }
                }
                button("mic", "waveform", buttons.micName, opens: true) { HUD.pickMic() }
                button("keys", "keyboard", "Change keys") {
                    HUD.dismiss()
                    Navigation.openSettings(.shortcuts)
                }
            }
            .padding(.horizontal, 6).frame(height: 40).fixedSize()
        }

        /// A symbol, what it does and its key. `opens`: a menu.
        private func button(_ id: String, _ symbolName: String, _ title: String, detail: String? = nil, opens: Bool = false, action: @escaping () -> Void) -> some View {
            Button(action: action) {
                HStack(spacing: 6) {
                    symbol(symbolName, HUDColor.accent)
                    label(title).lineLimit(1).truncationMode(.tail).frame(maxWidth: opens ? 175 : nil).fixedSize(horizontal: !opens, vertical: true)
                    if let detail { label(detail, HUDColor.secondary) }
                    if opens { Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(HUDColor.secondary) }
                }
                .padding(.horizontal, 10).frame(height: 30)
                .background(Capsule().fill(buttons.hovered == id ? HUDColor.button : .clear))
            }
            .buttonStyle(.plain).pressable(id, buttons, action)
            .accessibilityLabel(opens ? "Microphone, \(title)" : title)
        }
    }
}

private func label(_ text: String, _ color: Color = HUDColor.text) -> Text {
    Text(text).font(.app(13, .medium, for: text)).foregroundStyle(color)
}

private func symbol(_ name: String, _ color: Color) -> some View {
    Image(systemName: name).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(color).accessibilityHidden(true)
}

/// The pill's buttons, for the view that covers the pill: where they are, what they do and which one the mouse is on.
@MainActor
final class PillButtons: ObservableObject {
    nonisolated static let space = "pill"
    @Published var hovered: String?
    /// The resting pill only: grown into its options, how big that is, and the microphone it names.
    @Published var isOpen = false
    var openSize = CGSize.zero
    @Published var micName = ""
    var frames: [String: CGRect] = [:]
    var actions: [String: () -> Void] = [:]

    func at(_ point: CGPoint) -> String? { frames.first { $0.value.contains(point) }?.key }
}

private extension View {
    /// Tells `buttons` where this one is.
    func pressable(_ id: String, _ buttons: PillButtons, _ action: @escaping () -> Void) -> some View {
        background(GeometryReader { place -> Color in
            buttons.frames[id] = place.frame(in: .named(PillButtons.space))
            buttons.actions[id] = action
            return .clear
        })
    }
}
