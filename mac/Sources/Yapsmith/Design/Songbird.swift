import AppKit

/// The logo: a bird mid-yap, its body a speech bubble and its wing a sound wave. Drawn in a 100 × 100 box with y down.
/// Assets/make-assets.swift draws the app icon with this same code, so this file uses only AppKit and SVGPath.swift.
enum Songbird {
    static let tile = CGPath.svg("M22.5 0H77.5C93 0 100 7 100 22.5V77.5C100 93 93 100 77.5 100H22.5C7 100 0 93 0 77.5V22.5C0 7 7 0 22.5 0Z")
    private static let hills: [(path: CGPath, color: UInt32)] = [
        (.svg("M0 74C16 70 28 64 46 66S78 76 100 66V100H0Z"), 0x2FA968),
        (.svg("M0 72C18 72 30 82 52 81S82 72 100 75V100H0Z"), 0x1C8757),
        (.svg("M0 88C20 82 38 87 58 89S86 85 100 87V100H0Z"), 0x0B5A3A),
    ]
    private static let upperBeak = CGPath.svg("M74 30L92.5 36.5C94 37 94 39 92.6 39.6L76 46Z")
    private static let lowerBeak = CGPath.svg("M77 47L87.5 51C89 51.6 89 53.4 87.5 54L74 58Z")
    private static let body = CGPath.svg("M50 17C65.74 17 78.5 29.76 78.5 45.5S65.74 74 50 74H15.5C13 74 12.3 71.2 14.3 69.8"
        + "C19 66 21.5 58 21.5 45.5C21.5 29.76 34.26 17 50 17Z")

    /// The full logo filling a `size` square at the origin of `context`, whose y axis points down.
    /// `small` leaves out the hills and draws a bolder bird: 32 points and below.
    static func draw(in context: CGContext, size: CGFloat, small: Bool) {
        context.saveGState()
        context.scaleBy(x: size / 100, y: size / 100)
        context.addPath(tile)
        context.clip()
        gradient(0x1E9F69, 0x0A5236, from: .zero, to: CGPoint(x: 0, y: 100), in: context)
        if !small {
            context.saveGState()
            context.translateBy(x: 0, y: 10)
            for hill in hills { fill(hill.path, hill.color, in: context) }
            context.restoreGState()
        }
        context.translateBy(x: 3.6, y: 4)
        context.scaleBy(x: 0.9, y: 0.9)
        context.translateBy(x: -1, y: small ? 4 : 1.5)
        fill(upperBeak, 0xFF9470, in: context)
        fill(lowerBeak, 0xF2714F, in: context)
        context.saveGState()
        context.addPath(body)
        context.clip()
        // SVG measures the gradient in the body's own box, so its lines of equal color tilt with that box.
        let box = body.boundingBoxOfPath
        context.translateBy(x: box.minX, y: box.minY)
        context.scaleBy(x: box.width, y: box.height)
        gradient(0xFFFFFF, 0xCDF0BF, from: .zero, to: CGPoint(x: 0.5, y: 1), in: context)
        context.restoreGState()
        context.setStrokeColor(NSColor(hex: 0x1F9A62).cgColor)
        wing(tall: small, width: small ? 6 : 5.2, in: context)
        fill(circle(61.5, 36, small ? 5 : 3.7), 0x0E4A33, in: context)
        context.restoreGState()
    }

    /// The bird alone in one color, with the eye and wing cut out. macOS recolors it for the menu bar.
    static let menuBarImage: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: rect.width / 87, y: rect.height / 87)
            context.translateBy(x: -9, y: -3)
            context.beginTransparencyLayer(auxiliaryInfo: nil) // so the cut-outs clear only the bird
            for part in [body, upperBeak, lowerBeak] { fill(part, 0x000000, in: context) }
            context.setBlendMode(.clear)
            wing(tall: true, width: 5.8, in: context)
            fill(circle(60.5, 35.5, 5), 0x000000, in: context)
            context.endTransparencyLayer()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Yapsmith"
        return image
    }()

    /// `tall`: 10% longer lines, for small sizes.
    private static func wing(tall: Bool, width: CGFloat, in context: CGContext) {
        context.setLineWidth(width)
        context.setLineCap(.round)
        for (x, half) in [(31.5, 4.5), (40, 10), (48.5, 6)] as [(CGFloat, CGFloat)] {
            let reach = tall ? half * 1.1 : half
            context.move(to: CGPoint(x: x, y: 54 - reach))
            context.addLine(to: CGPoint(x: x, y: 54 + reach))
            context.strokePath()
        }
    }

    private static func fill(_ path: CGPath, _ color: UInt32, in context: CGContext) {
        context.addPath(path)
        context.setFillColor(NSColor(hex: color).cgColor)
        context.fillPath()
    }

    private static func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2), transform: nil)
    }

    private static func gradient(_ start: UInt32, _ end: UInt32, from: CGPoint, to: CGPoint, in context: CGContext) {
        let colors = [NSColor(hex: start).cgColor, NSColor(hex: end).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1]) else { return }
        context.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
}
