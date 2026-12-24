import SwiftUI

extension View {
    /// Capsule background with a hairline border. The border is a fill behind an inset fill:
    /// a stroked capsule leaves stray marks at its round ends.
    func pill(_ fill: Color, border: Color) -> some View {
        background(Capsule().fill(fill).padding(1).background(Capsule().fill(border)))
    }

    /// White (or dark) rounded box with a hairline border.
    func card(padding: CGFloat = 16, fill: Color = UI.surface) -> some View {
        self.padding(padding)
            .background(RoundedRectangle(cornerRadius: 12).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.border))
    }
}

extension View {
    /// The rounded white page beside the sidebar.
    func panel() -> some View {
        self.background(RoundedRectangle(cornerRadius: 12).fill(UI.surface))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.border))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    /// Standard page padding inside the panel.
    func pagePadding() -> some View { padding(.horizontal, 36).padding(.top, 32).padding(.bottom, 36) }

    /// One centered column as wide as Settings: Home, Settings and the Library pages.
    func columnPage() -> some View { pagePadding().frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity) }
}

extension Text {
    /// A key name inside running text: "Hold \(Text.key("fn")) to dictate".
    static func key(_ name: String) -> Text {
        Text(name).font(.system(.body, design: .monospaced)).fontWeight(.semibold).foregroundStyle(UI.ink)
    }
}
