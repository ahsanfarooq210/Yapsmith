import AppKit
import SwiftUI

/// Meadow, the app's colors: a light and a dark value each, following the window's appearance.
/// The pill and the copy card stay dark green either way (see `HUDColor`).
enum UI {
    static let canvas = Color(0xEFF5EA, 0x0C2219) // sidebar and footers
    static let surface = Color(0xFFFFFF, 0x11291F) // pages and fields
    static let subtle = Color(0xF6FAF3, 0x18352A) // groups and cards
    static let border = Color(0xDCE7D8, 0x234436)
    static let field = Color(0xBFD3BC, 0x3D6552) // borders of fields and buttons
    static let ink = Color(0x123B2A, 0xEDF7EA)
    static let secondary = Color(0x4A6658, 0xA8C4B5)
    static let accent = Color(0x0F7048, 0x8CDD8E) // light in dark mode, so what sits on it is `onAccent`, never white
    static let onAccent = Color(0xFFFFFF, 0x0B2A1D)
    static let accentText = Color(0x0F6B45, 0x9FE59F) // links
    static let tint = Color(0xD8EFCD, 0x23533D) // selected rows, chips and speech bubbles
    static let control = Color(0xCFE8C5, 0x1F4635) // selected sidebar row, menus, empty progress
    static let accentStrong = Color(0x0C4B31, 0xD9F5D3) // text on `tint` and `control`
    static let sky = Color(0xFDF0E9, 0x17382E)
    static let hills = [Color(0xD9F1CE, 0x1E4A3A), Color(0x9FDD96, 0x27624A), Color(0x2FA968, 0x2F7F5B), Color(0x0F7048, 0x0F5A3C)] // back to front
    static let warnText = Color(0x8A4310, 0xF5BE8C)
    static let warnBackground = Color(0xFCEBDD, 0x3B2A1B)
}

/// The pill, the copy card and the drop zones: the same in light and dark.
enum HUDColor {
    static let background = Color(0x0E4A33)
    static let text = Color(0xFFFFFF)
    static let secondary = Color(0xB9DCC6)
    static let accent = Color(0xA4E79B)
    static let done = Color(0x8CE0AE)
    static let problem = Color(0xFFB3A6)
    static let zone = Color(0xD9F1CE)
    static let dim = Color(0x0B2A1D)
}

extension Color {
    /// One color for light mode, another for dark, as 0xRRGGBB.
    init(_ light: UInt32, _ dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }

    /// The same color in light and dark.
    init(_ hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }
}

extension NSColor {
    /// 0xRRGGBB in sRGB.
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension NSText {
    /// The text cursor and selection in the app's green. AppKit draws them in the Mac's accent color otherwise.
    func useAppColors() {
        guard let editor = self as? NSTextView else { return }
        editor.insertionPointColor = NSColor(UI.accent)
        editor.selectedTextAttributes = [.backgroundColor: NSColor(UI.control)]
    }
}
