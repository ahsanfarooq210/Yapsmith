import AppKit

/// The logo: a sound wave with a text cursor in the middle. Drawn in a 100 × 100 box with y down.
/// Assets/make-assets.swift draws the app icon with this same code, so this file uses only AppKit and SVGPath.swift.
enum Mark {
    static let tile = CGPath.svg("M22.5 0H77.5C93 0 100 7 100 22.5V77.5C100 93 93 100 77.5 100H22.5C7 100 0 93 0 77.5V22.5C0 7 7 0 22.5 0Z")
    private static let wave = CGPath.svg("M18 45V55M33 36V64M67 36V64M82 45V55")
    private static let cursor = CGPath.svg("M42 23C46.5 23 50 25 50 29V71C50 75 46.5 77 42 77M58 23C53.5 23 50 25 50 29M50 71C50 75 53.5 77 58 77")

    /// The full logo filling a `size` square at the origin of `context`, whose y axis points down.
    /// `small` draws thicker lines, so they stay visible.
    static func draw(in context: CGContext, size: CGFloat, small: Bool) {
        context.saveGState()
        context.scaleBy(x: size / 100, y: size / 100)
        context.addPath(tile)
        context.clip()
        let colors = [NSColor(hex: 0x3C5C98).cgColor, NSColor(hex: 0x16254A).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 100), options: [])
        }
        // A faint light edge, so the tile keeps its shape on dark backgrounds. Half of the line is clipped away.
        context.addPath(tile)
        context.setStrokeColor(NSColor.white.withAlphaComponent(0.16).cgColor)
        context.setLineWidth(max(2, 180 / size))
        context.strokePath()
        lines(small ? 8.5 : 7, wave: 0xFFFFFF, cursor: 0xA9C4F5, in: context)
        context.restoreGState()
    }

    /// The wave and cursor alone in one color. macOS recolors it for the menu bar.
    static let menuBarImage: NSImage = {
        let image = NSImage(size: NSSize(width: 19, height: 19), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: rect.width / 80, y: rect.height / 80)
            context.translateBy(x: -10, y: -10)
            lines(8, wave: 0x000000, cursor: 0x000000, in: context)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Yapsmith"
        return image
    }()

    private static func lines(_ width: CGFloat, wave waveColor: UInt32, cursor cursorColor: UInt32, in context: CGContext) {
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for (path, color, width) in [(wave, waveColor, width), (cursor, cursorColor, width - 0.5)] {
            context.addPath(path)
            context.setStrokeColor(NSColor(hex: color).cgColor)
            context.setLineWidth(width)
            context.strokePath()
        }
    }
}
