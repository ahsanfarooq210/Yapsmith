import AppKit
import SwiftUI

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
