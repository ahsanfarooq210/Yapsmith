// Draws the app icon and the DMG background. Run from mac/: `swift Assets/make-assets.swift`
// Writes Assets/AppIcon.icns and Assets/dmg-background.tiff (1x + 2x), which build.sh uses.
import AppKit

let assets = URL(fileURLWithPath: "Assets")
let blue = NSColor(red: 0.29, green: 0.47, blue: 1.0, alpha: 1)
let violet = NSColor(red: 0.55, green: 0.30, blue: 0.96, alpha: 1)

func render(_ size: CGFloat, _ draw: (CGFloat) -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(size)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func symbol(_ name: String, pointSize: CGFloat, weight: NSFont.Weight, color: NSColor) -> NSImage {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight).applying(.init(paletteColors: [color]))
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(config)!
}

/// macOS icon grid: the shape fills 824 of 1024 with a ~185 corner radius, leaving room for the system shadow.
func icon(_ s: CGFloat) {
    let scale = s / 1024
    let tile = NSRect(x: 100 * scale, y: 100 * scale, width: 824 * scale, height: 824 * scale)
    let shape = NSBezierPath(roundedRect: tile, xRadius: 185 * scale, yRadius: 185 * scale)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowOffset = NSSize(width: 0, height: -12 * scale)
    shadow.shadowBlurRadius = 28 * scale
    shadow.set()
    blue.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: blue, ending: violet)!.draw(in: shape, angle: -45)
    // Soft highlight on the top half gives the glassy depth of current macOS icons.
    NSGradient(starting: NSColor.white.withAlphaComponent(0.22), ending: NSColor.white.withAlphaComponent(0))!
        .draw(in: shape, angle: -90)

    let wave = symbol("waveform", pointSize: 430 * scale, weight: .semibold, color: .white)
    let waveSize = wave.size
    wave.draw(in: NSRect(x: tile.midX - waveSize.width / 2, y: tile.midY - waveSize.height / 2 - 20 * scale,
                         width: waveSize.width, height: waveSize.height))
    let spark = symbol("sparkle", pointSize: 170 * scale, weight: .bold, color: .white)
    spark.draw(in: NSRect(x: tile.maxX - spark.size.width - 95 * scale, y: tile.maxY - spark.size.height - 85 * scale,
                          width: spark.size.width, height: spark.size.height))
}

/// 640×400 window: app on the left, Applications on the right, arrow between (icon centers at x 170 and 470, y 190 from top).
func background(width w: CGFloat, height h: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let k = w / 640
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGradient(starting: NSColor(red: 0.13, green: 0.13, blue: 0.16, alpha: 1),
               ending: NSColor(red: 0.08, green: 0.08, blue: 0.10, alpha: 1))!.draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: -90)

    let y = h - 190 * k
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 262 * k, y: y))
    arrow.line(to: NSPoint(x: 368 * k, y: y))
    arrow.move(to: NSPoint(x: 350 * k, y: y + 16 * k))
    arrow.line(to: NSPoint(x: 370 * k, y: y))
    arrow.line(to: NSPoint(x: 350 * k, y: y - 16 * k))
    arrow.lineWidth = 6 * k
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    blue.blended(withFraction: 0.35, of: violet)!.setStroke()
    arrow.stroke()

    func text(_ string: String, size: CGFloat, weight: NSFont.Weight, alpha: CGFloat, y: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size * k, weight: weight),
            .foregroundColor: NSColor.white.withAlphaComponent(alpha), .paragraphStyle: style,
        ]
        NSAttributedString(string: string, attributes: attributes).draw(in: NSRect(x: 0, y: y * k, width: w, height: (size + 8) * k))
    }
    text("Drag Yapsmith to Applications", size: 17, weight: .semibold, alpha: 0.92, y: 78)
    text("Then open it and follow the setup", size: 13, weight: .regular, alpha: 0.55, y: 52)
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
print("Wrote Assets/AppIcon.icns and Assets/dmg-background.tiff")
