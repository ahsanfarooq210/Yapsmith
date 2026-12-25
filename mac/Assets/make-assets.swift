// Draws the app icon and the DMG background. The logo is the app's own Mark.swift, so run from mac/:
// cat Sources/Yapsmith/Design/{SVGPath,Mark}.swift Assets/make-assets.swift > /tmp/make-assets.swift && swift /tmp/make-assets.swift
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
    context.addPath(Mark.tile)
    context.setFillColor(NSColor(hex: 0x16254A).cgColor)
    context.fillPath()
    context.restoreGState()
    Mark.draw(in: context, size: tile, small: s <= 64)
}

/// 640×400 window: app on the left, Applications on the right, arrow between (icon centers at x 170 and 470, y 190 from top).
func background(width w: CGFloat, height h: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let k = w / 640
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor(hex: 0xF6F7F9).setFill()
    NSRect(x: 0, y: 0, width: w, height: h).fill()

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
    NSColor(hex: 0x243B66).setStroke()
    arrow.stroke()

    for weight in ["Medium", "SemiBold"] {
        CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: "Sources/Yapsmith/Resources/Fonts/DMSans-\(weight).ttf") as CFURL, .process, nil)
    }
    func text(_ string: String, size: CGFloat, font: String, top: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont(name: font, size: size * k) ?? .systemFont(ofSize: size * k),
            .foregroundColor: NSColor(hex: 0x161C27), .paragraphStyle: style,
        ]
        NSAttributedString(string: string, attributes: attributes)
            .draw(in: NSRect(x: 0, y: h - (top + size + 8) * k, width: w, height: (size + 8) * k))
    }
    text("Drag Yapsmith to Applications", size: 20, font: "DMSans-SemiBold", top: 30)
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
