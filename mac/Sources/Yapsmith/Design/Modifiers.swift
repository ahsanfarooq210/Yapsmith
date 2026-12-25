import SwiftUI

extension View {
    /// Capsule background with a hairline border. The border is a fill behind an inset fill:
    /// a stroked capsule leaves stray marks at its round ends.
    func pill(_ fill: Color, border: Color) -> some View {
        background(Capsule().fill(fill).padding(1).background(Capsule().fill(border)))
    }

    /// Rounded box with a soft fill and a hairline border.
    func card() -> some View {
        self.background(RoundedRectangle(cornerRadius: 16).fill(UI.subtle))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(UI.border))
    }

    /// Dashed outline around a hint or a page's quiet last box.
    func dashedCard() -> some View {
        overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(UI.field, style: StrokeStyle(lineWidth: 1, dash: [4])))
    }

    /// A speech bubble: what someone said, or what Yapsmith wrote.
    func bubble(_ fill: Color, border: Color = .clear, lineWidth: CGFloat = 1, radius: CGFloat = 16, tail: HorizontalAlignment = .leading) -> some View {
        let shape = UnevenRoundedRectangle.bubble(radius: radius, tail: tail)
        return background(shape.fill(fill)).overlay(shape.strokeBorder(border, lineWidth: lineWidth))
    }

    /// The box around a text field. A click anywhere in it starts typing.
    func fieldBox() -> some View { modifier(FieldBox()) }

    /// Standard page padding beside the sidebar.
    func pagePadding() -> some View { padding(.horizontal, 48).padding(.top, 40).padding(.bottom, 32) }

    /// One centered column as wide as Settings: Home, Settings and the Library pages.
    func columnPage() -> some View { pagePadding().pageColumn() }

    /// Centers content that brings its own padding in that column.
    func pageColumn() -> some View { frame(maxWidth: 756, alignment: .leading).frame(maxWidth: .infinity) }
}

extension UnevenRoundedRectangle {
    /// Rounded, with one sharp corner at the bottom where the speaker is.
    static func bubble(radius: CGFloat, tail: HorizontalAlignment = .leading, corner: CGFloat = 4) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: tail == .leading ? corner : radius,
                               bottomTrailingRadius: tail == .leading ? radius : corner, topTrailingRadius: radius)
    }
}

private struct FieldBox: ViewModifier {
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain).focused($focused)
            .foregroundStyle(UI.ink).tint(UI.accent)
            .padding(.horizontal, 12).padding(.vertical, 7).frame(minHeight: 34)
            .background(RoundedRectangle(cornerRadius: 10).fill(UI.surface))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(focused ? UI.accent : UI.field))
            .contentShape(RoundedRectangle(cornerRadius: 10))
            .onTapGesture { focused = true }
    }
}

extension Text {
    /// A key name inside running text: "Hold \(Text.key("fn")) to dictate".
    static func key(_ name: String) -> Text {
        Text(name).font(.keys(13)).foregroundStyle(UI.ink)
    }

    /// Placeholder text in a field.
    static func placeholder(_ text: String) -> Text { Text(text).foregroundStyle(UI.secondary) }
}
