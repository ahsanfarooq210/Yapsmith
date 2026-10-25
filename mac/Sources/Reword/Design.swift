import AppKit
import SwiftUI

/// The Home window's colors: a light and a dark value each, following the window's appearance.
/// The palette and the pill stay dark either way (see `Theme`).
enum UI {
    static let canvas = Color(0xF2F2EF, 0x141416)
    static let surface = Color(0xFFFFFF, 0x1C1C1F)
    static let border = Color(0xE3E3DE, 0x2C2C31)
    static let ink = Color(0x1A1A1C, 0xECECEE)
    static let secondary = Color(0x55555C, 0xA3A3AB)
    static let tertiary = Color(0x6B6B73, 0x8E8E96)
    static let nav = Color(0x3A3A40, 0xC9C9CF)
    static let accent = Color(0x4F54E8, 0x5B5FF0) // fills under white text
    static let accentText = Color(0x4F54E8, 0xA5A8FF)
    static let accentStrong = Color(0x3A3FC9, 0xC3C5FF)
    static let tint = Color(0xEEEFFE, 0x26284A)
    static let tintBorder = Color(0xC9CBFA, 0x3D4080)
    static let field = Color(0xDCDCD6, 0x3A3A40)
    static let track = Color(0xECECE8, 0x2C2C31)
    static let divider = Color(0xEFEFEB, 0x26262A)
    static let subtle = Color(0xF6F6F3, 0x232327)
    static let ok = Color(0x1A7F45, 0x2FA866)
    static let okText = Color(0x155E36, 0x6FD49A)
    static let okBackground = Color(0xE9F5EE, 0x17301F)
    static let warnText = Color(0x8A4B0B, 0xF0B46E)
    static let warnBackground = Color(0xFDF1E3, 0x33261A)
    static let dangerText = Color(0xA1281A, 0xFF8A7A)
    static let dangerBorder = Color(0xE8C9C4, 0x5A2A25)
    // Medal colours on Rewards, one per kind, Apple Fitness–style.
    static let medalWords = Color(0xD99A00, 0xF2B824)
    static let medalTime = Color(0x23966A, 0x34C38A)
    static let medalStreak = Color(0xE5591F, 0xFF7A45)
    static let medalAward = Color(0x4F54E8, 0x7B7FF7)
}

extension Color {
    /// One color for light mode, another for dark, as 0xRRGGBB.
    init(_ light: UInt32, _ dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

enum Appearance: String, CaseIterable {
    case system = "System", light = "Light", dark = "Dark"

    @MainActor func apply() {
        NSApp?.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// The icon macOS shows for an app, found by the name History and App styles store ("Slack", "Mail").
@MainActor
enum AppIcons {
    private static var cache: [String: NSImage?] = [:]

    static func image(_ name: String) -> NSImage? {
        if let hit = cache[name] { return hit }
        let running = NSWorkspace.shared.runningApplications.first { Library.appName($0.localizedName) == name }?.bundleURL
        // ponytail: looks in the usual folders only; apps elsewhere get the letter tile.
        let installed = ["/Applications", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
            .map { URL(fileURLWithPath: $0).appendingPathComponent(name + ".app") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
        let image = (running ?? installed).map { NSWorkspace.shared.icon(forFile: $0.path) }
        cache[name] = image
        return image
    }
}

struct AppIcon: View {
    let name: String
    var size: CGFloat = 32

    var body: some View {
        if let image = AppIcons.image(name) {
            // macOS icons carry ~10% padding: draw larger so the visible icon fills the tile's box.
            Image(nsImage: image).resizable().frame(width: size * 1.2, height: size * 1.2).padding(-size * 0.1)
                .accessibilityHidden(true)
        } else {
            Text(name.prefix(1).uppercased())
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(UI.nav)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.25).fill(UI.subtle))
                .overlay(RoundedRectangle(cornerRadius: size * 0.25).strokeBorder(UI.border))
                .accessibilityHidden(true)
        }
    }
}

struct KeyCap: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.system(size: 11.5, weight: .medium, design: .monospaced)).foregroundStyle(UI.ink)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(UI.subtle))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(UI.field))
            .fixedSize()
    }
}

/// A rounded option button; filled when picked. Used for tones, scripts and AI services.
struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 13, weight: selected ? .medium : .regular))
                .foregroundStyle(selected ? UI.accentStrong : UI.ink)
                .padding(.horizontal, 11).frame(height: 28)
                .pill(selected ? UI.tint : UI.surface, border: selected ? UI.tintBorder : UI.border)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Title and one line under it, at the top of each Home page.
struct PageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: 26, weight: .semibold)).foregroundStyle(UI.ink)
                Text(subtitle).foregroundStyle(UI.secondary)
            }
            Spacer(minLength: 0)
            trailing
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String) { self.init(title: title, subtitle: subtitle) { EmptyView() } }
}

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

/// Settings-style row: label and a line of help on the left, the control on the right.
struct FormRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium).foregroundStyle(UI.ink)
                if let detail { Text(detail).font(.callout).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
    }
}

/// Rows in one bordered box, split by hairlines.
struct RowGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Rectangle().fill(UI.divider).frame(height: 1) }
                    row
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 12).fill(UI.surface))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.border))
    }
}

/// Main content with a fixed-width column beside it; the column drops below when the page is too narrow.
struct Columns<Main: View, Side: View>: View {
    var sideWidth: CGFloat = 260
    var minMain: CGFloat = 380
    @ViewBuilder var main: Main
    @ViewBuilder var side: Side
    @State private var width: CGFloat = 1000

    var body: some View {
        let wide = width >= sideWidth + minMain + 28
        let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 28)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 24))
        layout {
            main.frame(maxWidth: .infinity, alignment: .topLeading)
            side.frame(width: wide ? sideWidth : nil).frame(maxWidth: wide ? nil : .infinity, alignment: .topLeading)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// Wrapping row: chips, words.
struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width == .infinity ? x : width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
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

/// Small rounded label: words on Home, "Optional", permission status.
struct Tag: View {
    let text: String
    var systemImage: String? = nil
    var color = UI.ink
    var fill = UI.subtle

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage) }
            Text(text)
        }
        .font(.callout).foregroundStyle(color)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(Capsule().fill(fill))
    }
}
