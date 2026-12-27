import AppKit
import SwiftUI

/// The icon macOS shows for an app, found by the name History and Style store ("Slack", "Mail").
@MainActor
enum AppIcons {
    private static var cache: [String: NSImage?] = [:]

    static func image(_ name: String) -> NSImage? {
        if let hit = cache[name] { return hit }
        let running = NSWorkspace.shared.runningApplications.first { Library.appName($0.localizedName) == name }?.bundleURL
        let installed = InstalledApps.shared.apps.first { $0.name.caseInsensitiveCompare(name) == .orderedSame || $0.title == name }?.url
        let image = (running ?? installed).map { NSWorkspace.shared.icon(forFile: $0.path) }
        cache[name] = image
        return image
    }

    /// Apps that had no icon may have one once the list of installed apps is in.
    static func forgetMissing() { cache = cache.filter { $0.value != nil } }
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
                .font(.app(size * 0.5, .bold, for: name))
                .foregroundStyle(UI.accentStrong)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.25).fill(UI.control))
                .accessibilityHidden(true)
        }
    }
}
