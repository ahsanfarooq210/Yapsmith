import SwiftUI

/// The app's button. The system styles follow the Mac's accent color and fade when the window isn't in front; these don't.
struct AppButton: ButtonStyle {
    enum Look { case filled, outlined, quiet }
    var look = Look.filled
    var height: CGFloat = 32
    var color: Color? // the text of a quiet button, the fill of a filled one

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, style: self) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let style: AppButton
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 8), look = style.look
            configuration.label
                .labelStyle(TightLabel())
                .font(.app(style.height > 34 ? 13.5 : 13, look == .filled ? .semibold : .medium)).lineLimit(1)
                .foregroundStyle(look == .filled ? UI.onAccent : look == .quiet ? style.color ?? UI.secondary : UI.ink)
                .padding(.horizontal, look == .quiet ? 8 : style.height > 34 ? 18 : look == .filled ? 14 : 12)
                .frame(height: style.height)
                .background {
                    switch look {
                    case .filled: shape.fill(style.color ?? UI.accent)
                    case .outlined: shape.fill(UI.surface).strokeBorder(UI.field)
                    case .quiet: shape.fill(hovering && isEnabled ? UI.control : .clear)
                    }
                }
                .contentShape(shape)
                .opacity(!isEnabled ? 0.5 : configuration.isPressed ? 0.7 : 1)
                .onHover { hovering = $0 }
        }
    }

    private struct TightLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 6) { configuration.icon.font(.system(size: 12, weight: .medium)); configuration.title }
        }
    }
}

extension ButtonStyle where Self == AppButton {
    static var filled: AppButton { AppButton() }
    static var outlined: AppButton { AppButton(look: .outlined) }
    static var quiet: AppButton { AppButton(look: .quiet) }
}

/// A symbol button: copy, delete, close.
struct IconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 28
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    init(_ symbol: String, _ label: String, size: CGFloat = 28, action: @escaping () -> Void) {
        (self.symbol, self.label, self.size, self.action) = (symbol, label, size, action)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size * 0.45, weight: .medium))
                .foregroundStyle(isEnabled ? UI.secondary : UI.field)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: 7).fill(hovering && isEnabled ? UI.control : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label).help(label)
        .onHover { hovering = $0 }
    }
}

/// The on/off switch. Shows no label: the row it sits in does.
struct AppSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: ToggleStyleConfiguration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            Button { configuration.isOn.toggle() } label: {
                Capsule().fill(configuration.isOn ? UI.accent : UI.off)
                    .frame(width: 36, height: 21)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(configuration.isOn ? UI.onAccent : UI.surface).frame(width: 17, height: 17).padding(2)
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

extension ToggleStyle where Self == AppSwitch {
    static var app: AppSwitch { AppSwitch() }
}

/// A pop-up menu showing the current choice.
struct ChoiceMenu<Value: Hashable, Options: View>: View {
    let title: String // for VoiceOver
    let current: String
    @Binding var selection: Value
    var symbol: String? = nil
    var bare = false // no border: in the title bar and the Journal's toolbar
    @ViewBuilder var options: Options

    var body: some View {
        Menu {
            Picker(title, selection: $selection) { options }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(UI.secondary) }
                Text(current).lineLimit(1).truncationMode(.middle).frame(maxWidth: 260)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(UI.secondary)
            }
        }
        .menuStyle(.button).buttonStyle(AppButton(look: bare ? .quiet : .outlined, color: UI.ink)).menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(title).accessibilityValue(current)
    }
}

/// A few choices side by side. `fill` shares the row's full width between them.
struct Segments<Value: Hashable>: View {
    let title: String // for VoiceOver
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    var fill = false

    var body: some View {
        HStack(spacing: 1) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.label).font(.app(13, .medium)).lineLimit(1)
                        .foregroundStyle(selected ? UI.ink : UI.secondary)
                        .padding(.horizontal, fill ? 4 : 11).frame(maxWidth: fill ? .infinity : nil).frame(height: fill ? 30 : 27)
                        .background {
                            if selected { RoundedRectangle(cornerRadius: 6).fill(UI.lift).shadow(color: .black.opacity(0.14), radius: 1, y: 0.5) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8).fill(UI.control))
        .fixedSize(horizontal: !fill, vertical: true)
        .accessibilityElement(children: .contain).accessibilityLabel(title)
    }
}
