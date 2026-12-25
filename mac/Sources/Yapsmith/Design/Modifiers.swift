import SwiftUI

extension View {
    /// The box around a text field. A click anywhere in it starts typing.
    func fieldBox(height: CGFloat = 32) -> some View { modifier(FieldBox(height: height)) }

    /// The column a page's content sits in, with the same margins on every tab.
    func pageColumn() -> some View {
        padding(.horizontal, 32).padding(.top, 24).padding(.bottom, 28)
            .frame(maxWidth: 824, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct FieldBox: ViewModifier {
    let height: CGFloat
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain).focused($focused)
            .foregroundStyle(UI.ink).tint(UI.accent)
            .padding(.horizontal, 11).padding(.vertical, 6).frame(minHeight: height)
            .background(RoundedRectangle(cornerRadius: 8).fill(UI.surface).strokeBorder(focused ? UI.accent : UI.field, lineWidth: focused ? 1.5 : 1))
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
    }
}

extension Text {
    /// Placeholder text in a field.
    static func placeholder(_ text: String) -> Text { Text(text).foregroundColor(UI.secondary) }
}

extension View {
    /// Lays out text people wrote or said: Urdu script from the right, everything else from the left.
    func reading(_ text: String) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, AppFont.isArabicScript(text) ? .rightToLeft : .leftToRight)
    }
}
