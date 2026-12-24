import AppKit
import SwiftUI

/// Dev tool: `Yapsmith --snapshot <folder>` renders each screen to PNG without needing Screen Recording permission.
@MainActor
enum Snapshot {
    static func run(to folder: String) {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let palette = Palette.shared
        palette.source = "bhai kal ki meeting cancel kr do mujhe bilkul time nahi hai, next week rakh lo"
        palette.sourceApp = "Slack"
        // `--dark` renders the dark appearance.
        let appearance = NSAppearance(named: CommandLine.arguments.contains("--dark") ? .darkAqua : .aqua)
        let home = { AnyView(HomeView(nav: .shared, history: .shared, settings: .shared)) }
        let paletteView = { AnyView(PaletteView(palette: palette, settings: .shared)) }
        let shots: [(String, () -> Void, () -> AnyView, NSSize)] = [
            ("0-start", { Navigation.shared.tab = .start }, home, NSSize(width: 980, height: 1100)),
            ("1-home", { Navigation.shared.tab = .home }, home, NSSize(width: 980, height: 760)),
            ("2-history", { Navigation.shared.tab = .history }, home, NSSize(width: 980, height: 660)),
        ] + SettingsPage.allCases.enumerated().map { index, page in
            ("3-settings-\(index)-\(page)", { Navigation.shared.tab = .settings; Navigation.shared.settingsPage = page }, home,
             NSSize(width: 980, height: 760))
        } + [
            ("6-dictionary", { Navigation.shared.tab = .dictionary }, home, NSSize(width: 980, height: 660)),
            ("9-notes", { Navigation.shared.tab = .notes }, home, NSSize(width: 980, height: 660)),
            ("10-rewards", { Navigation.shared.tab = .rewards }, home, NSSize(width: 980, height: 980)),
            ("11-celebration", {}, {
                AnyView(CelebrationView(item: .init(heading: "Your first milestone!", title: "1,000 words", detail: "Say 1,000 words",
                                                    symbol: "text.bubble.fill", tint: UI.medalWords), more: 1) {})
            }, NSSize(width: 360, height: 380)),
            ("7-snippets", { Navigation.shared.tab = .snippets }, home, NSSize(width: 980, height: 660)),
            ("8-styles", { Navigation.shared.tab = .styles }, home, NSSize(width: 980, height: 660)),
            ("4-palette", {}, paletteView, NSSize(width: 600, height: 620)),
            ("5-versions", {
                palette.lastAction = Action.rewrite[2]
                palette.versions = [
                    "Could we cancel tomorrow's meeting? I'm short on time this week. Would sometime next week work instead?",
                    "I won't be able to make tomorrow's meeting. Can we move it to next week?",
                    "Unfortunately, I need to cancel tomorrow's meeting due to time constraints. Please suggest a time next week.",
                ]
            }, paletteView, NSSize(width: 600, height: 620)),
        ]
        for (name, prepare, view, size) in shots {
            prepare()
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = appearance
            window.contentView = NSHostingView(rootView: view())
            RunLoop.main.run(until: .now + 0.6) // let SwiftUI and the AppKit-backed lists lay out
            guard let content = window.contentView, let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { continue }
            content.cacheDisplay(in: content.bounds, to: rep)
            let url = URL(fileURLWithPath: folder).appendingPathComponent("\(name).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print(url.path)
        }
    }
}
