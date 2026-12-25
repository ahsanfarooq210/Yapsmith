// Draws the app icon and the DMG background. The logo is the app's own Songbird.swift, so run from mac/:
// cat Sources/Yapsmith/Design/{SVGPath,Songbird}.swift Assets/make-assets.swift > /tmp/make-assets.swift && swift /tmp/make-assets.swift
// Writes Assets/AppIcon.icns, Assets/AppIcon-256.png and Assets/dmg-background.tiff (1x + 2x); build.sh uses the first and last.
import AppKit

let assets = URL(fileURLWithPath: "Assets")

extension NSColor {
    /// 0xRRGGBB in sRGB; the app's own copy is in Theme.swift.
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

func render(_ size: CGFloat, _ draw: (CGFloat) -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(size)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

/// macOS icon grid: the tile fills 824 of 1024, leaving room for the system shadow.
func icon(_ s: CGFloat) {
    let scale = s / 1024
    let context = NSGraphicsContext.current!.cgContext
    // The logo is drawn with y down, from the tile's top left corner.
    context.translateBy(x: 100 * scale, y: s - 100 * scale)
    context.scaleBy(x: 1, y: -1)
    let tile = 824 * scale
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12 * scale), blur: 28 * scale, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    context.scaleBy(x: tile / 100, y: tile / 100)
    context.addPath(Songbird.tile)
    context.setFillColor(NSColor(hex: 0x0A5236).cgColor)
    context.fillPath()
    context.restoreGState()
    Songbird.draw(in: context, size: tile, small: s <= 32)
}

/// 640×400 window: app on the left, Applications on the right, arrow between (icon centers at x 170 and 470, y 190 from top).
func background(width w: CGFloat, height h: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let k = w / 640
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext
    NSColor(hex: 0xFDF0E9).setFill()
    NSRect(x: 0, y: 0, width: w, height: h).fill()

    // The app's hills (Meadow.swift) along the bottom 130 points, under the icons' labels.
    context.saveGState()
    context.translateBy(x: 0, y: 130 * k)
    context.scaleBy(x: w / 756, y: -130 * k / 312)
    let hills: [(String, UInt32)] = [
        ("M0 214C120 206 190 150 330 158S560 226 756 150V312H0Z", 0xD9F1CE),
        ("M0 196c110 0 170 62 300 60s260-66 456-34V312H0Z", 0x9FDD96),
        ("M0 262c140-26 220 12 340 14s250-52 416-22V312H0Z", 0x2FA968),
        ("M0 292c180 14 300-22 450-14s200 22 306-2V312H0Z", 0x0F7048),
    ]
    for (path, color) in hills {
        context.addPath(.svg(path))
        context.setFillColor(NSColor(hex: color).cgColor)
        context.fillPath()
    }
    context.restoreGState()

    let y = h - 190 * k
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 268 * k, y: y))
    arrow.line(to: NSPoint(x: 370 * k, y: y))
    arrow.move(to: NSPoint(x: 350 * k, y: y + 16 * k))
    arrow.line(to: NSPoint(x: 370 * k, y: y))
    arrow.line(to: NSPoint(x: 350 * k, y: y - 16 * k))
    arrow.lineWidth = 6 * k
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSColor(hex: 0x0F7048).setStroke()
    arrow.stroke()

    for weight in ["Medium", "Bold"] {
        CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: "Sources/Yapsmith/Resources/Fonts/DMSans-\(weight).ttf") as CFURL, .process, nil)
    }
    func text(_ string: String, size: CGFloat, font: String, top: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont(name: font, size: size * k) ?? .systemFont(ofSize: size * k),
            .foregroundColor: NSColor(hex: 0x123B2A), .paragraphStyle: style,
        ]
        NSAttributedString(string: string, attributes: attributes)
            .draw(in: NSRect(x: 0, y: h - (top + size + 8) * k, width: w, height: (size + 8) * k))
    }
    text("Drag Yapsmith to Applications", size: 20, font: "DMSans-Bold", top: 30)
    text("Then open it and follow the setup", size: 14, font: "DMSans-Medium", top: 60)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func png(_ rep: NSBitmapImageRep, _ url: URL) throws {
    try rep.representation(using: .png, properties: [:])!.write(to: url)
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try png(render(CGFloat(base), icon), iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try png(render(CGFloat(base * 2), icon), iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try png(render(256, icon), assets.appendingPathComponent("AppIcon-256.png")) // for the README

let tmp = FileManager.default.temporaryDirectory
try png(background(width: 640, height: 400), tmp.appendingPathComponent("bg.png"))
try png(background(width: 1280, height: 800), tmp.appendingPathComponent("bg@2x.png"))

func run(_ tool: String, _ args: [String]) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = args
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw NSError(domain: tool, code: Int(process.terminationStatus)) }
}
try run("/usr/bin/iconutil", ["-c", "icns", iconset.path, "-o", assets.appendingPathComponent("AppIcon.icns").path])
try run("/usr/bin/tiffutil", ["-cathidpicheck", tmp.appendingPathComponent("bg.png").path, tmp.appendingPathComponent("bg@2x.png").path,
                              "-out", assets.appendingPathComponent("dmg-background.tiff").path])
print("Wrote Assets/AppIcon.icns, Assets/AppIcon-256.png and Assets/dmg-background.tiff")
