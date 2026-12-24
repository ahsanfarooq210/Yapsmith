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
