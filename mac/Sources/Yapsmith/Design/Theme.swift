import AppKit
import SwiftUI

/// Midnight, the app's colors: a light and a dark value each, following the window's appearance.
enum UI {
    static let canvas = Color(0xF6F7F9, 0x14171D) // title bars, side columns and footers
    static let surface = Color(0xFFFFFF, 0x1A1E25) // pages and fields
    static let border = Color(0xE5E8ED, 0x2A303A)
    static let field = Color(0xD0D5DE, 0x3C4452) // borders of fields and buttons
    static let ink = Color(0x161C27, 0xEBEEF3)
    static let secondary = Color(0x5A6372, 0xA0A8B6)
    static let faint = Color(0xA1A8B4, 0x667082) // days that can't be picked
    static let accent = Color(0x243B66, 0xA9C0EA) // light in dark mode, so what sits on it is `onAccent`, never white
    static let onAccent = Color(0xFFFFFF, 0x121C30)
    static let accentText = Color(0x2B4A80, 0xB4C8EE) // links
    static let accentStrong = Color(0x182A4C, 0xDCE6F8) // text on `tint`
    static let tint = Color(0xF0F3F9, 0x212A3A) // what Yapsmith typed, the picked version
    static let control = Color(0xECEEF2, 0x262C36) // the track behind segments, small quiet buttons
    static let select = Color(0xE2E6EE, 0x2E3541) // the selected tab or row
    static let lift = Color(0xFFFFFF, 0x424B5A) // the selected segment, on `control`
    static let off = Color(0xB2B8C4, 0x555F6F) // a switch that's off
    static let heat = [Color(0xEBEFF6, 0x212733), Color(0xD8E0EE, 0x2A364B), Color(0xBCCAE1, 0x374A6B)] // calendar days, fewer to more words
    static let warnText = Color(0x84481A, 0xE8B98C)
    static let warnBackground = Color(0xFAF1E7, 0x33291F)
}

/// The pill, the copy card and the drop zones. Dark either way; a step lighter in dark mode, to stand out from dark apps.
enum HUDColor {
    static let background = Color(0x171C27, 0x2C3546)
    static let text = Color(0xFFFFFF)
    static let secondary = Color(0xB0B8C6)
    static let accent = Color(0xB4C8EE)
    static let problem = Color(0xFFB3A6)
    static let button = Color.white.opacity(0.14)
    static let ring = Color.white.opacity(0.18)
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
    /// The text cursor and selection in the app's color. AppKit draws them in the Mac's accent color otherwise.
    func useAppColors() {
        guard let editor = self as? NSTextView else { return }
        editor.insertionPointColor = NSColor(UI.accent)
        editor.selectedTextAttributes = [.backgroundColor: NSColor(UI.heat[2])]
    }
}
