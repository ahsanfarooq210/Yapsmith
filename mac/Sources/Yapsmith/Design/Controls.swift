import SwiftUI

/// Capsule button. The system styles follow the Mac's accent color and fade when the window isn't in front; these don't.
struct CapsuleButton: ButtonStyle {
    enum Look { case filled, outlined }
    var look = Look.filled
    var height: CGFloat = 32

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, look: look, height: height) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let look: Look
        let height: CGFloat
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.app(13, look == .filled ? .bold : .semibold)).lineLimit(1)
                .foregroundStyle(look == .outlined ? UI.ink : isEnabled ? UI.onAccent : UI.secondary)
                .padding(.horizontal, 16).frame(minHeight: height)
                .background {
                    switch look {
                    case .filled: Capsule().fill(isEnabled ? UI.accent : UI.tint)
                    case .outlined: Capsule().strokeBorder(UI.field)
                    }
                }
                .contentShape(Capsule())
                .opacity(configuration.isPressed || look == .outlined && !isEnabled ? 0.6 : 1)
        }
    }
}

extension ButtonStyle where Self == CapsuleButton {
    static var filled: CapsuleButton { CapsuleButton() }
    static var outlined: CapsuleButton { CapsuleButton(look: .outlined) }
}

/// A small symbol button at the end of a row: copy, delete.
struct IconButton: View {
    let symbol: String
    let label: String
    var role: ButtonRole? = nil
    let action: () -> Void
    @State private var hovering = false

    init(_ symbol: String, _ label: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        (self.symbol, self.label, self.role, self.action) = (symbol, label, role, action)
    }

    var body: some View {
        Button(role: role, action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(UI.secondary)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(hovering ? UI.tint : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
        .onHover { hovering = $0 }
    }
}

/// The on/off switch. Shows no label: the row it sits in does.
struct MeadowSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: ToggleStyleConfiguration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            Button { configuration.isOn.toggle() } label: {
                Capsule().fill(configuration.isOn ? UI.accent : UI.field)
                    .frame(width: 42, height: 25)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(UI.onAccent).frame(width: 19, height: 19).padding(3)
                    }
                    .contentShape(Capsule())
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isOn)
            }
            .buttonStyle(.plain)
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
            }
        }
    }
}

extension ToggleStyle where Self == MeadowSwitch {
    static var meadow: MeadowSwitch { MeadowSwitch() }
}

/// A pop-up menu in a capsule showing the current choice.
struct ChoiceMenu<Value: Hashable, Options: View>: View {
    let title: String // for VoiceOver
    let current: String
    @Binding var selection: Value
    var onHero = false // on Home's sky: page-colored, with a microphone
    @ViewBuilder var options: Options

    var body: some View {
        Menu {
            Picker(title, selection: $selection) { options }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 7) {
                if onHero { Image(systemName: "mic").font(.system(size: 12, weight: .medium)) }
                Text(current).lineLimit(1).truncationMode(.middle)
                Image(systemName: onHero ? "chevron.down" : "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
            }
        }
        .menuStyle(.button).buttonStyle(Face(onHero: onHero)).menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(title).accessibilityValue(current)
    }

    private struct Face: ButtonStyle {
        let onHero: Bool

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.app(13, .semibold)).foregroundStyle(onHero ? UI.ink : UI.accentStrong)
                .padding(.leading, 14).padding(.trailing, 12).frame(height: 32)
                .background(Capsule().fill(onHero ? UI.surface : UI.control))
                .contentShape(Capsule())
                .opacity(configuration.isPressed ? 0.7 : 1)
        }
    }
}

/// Two or three choices side by side in one capsule.
struct Segments<Value: Hashable>: View {
    let title: String // for VoiceOver
    let options: [(value: Value, label: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.label).font(.app(13, selected ? .bold : .semibold))
                        .foregroundStyle(selected ? UI.onAccent : UI.accentStrong)
                        .padding(.horizontal, 13).frame(height: 26)
                        .background(Capsule().fill(selected ? UI.accent : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(UI.control))
        .fixedSize()
        .accessibilityElement(children: .contain).accessibilityLabel(title)
    }
}
