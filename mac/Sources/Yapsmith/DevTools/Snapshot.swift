import AppKit
import SwiftUI

/// Dev tool: `Yapsmith --snapshot <folder> [--dark]` renders each screen to PNG, on sample data, without needing
/// Screen Recording permission.
@MainActor
enum Snapshot {
    private static let home = NSSize(width: 1080, height: 720), settingsSize = NSSize(width: 640, height: 532), small = NSSize(width: 560, height: 420), tall = NSSize(width: 560, height: 540)

    static func run(to folder: String) {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let palette = Palette.shared, nav = Navigation.shared, settings = Settings.shared, library = Library.shared
        let main = { AnyView(MainView(nav: nav, history: .shared, settings: settings)) }
        let settingsView = { AnyView(SettingsView(settings: settings, setup: .shared, nav: nav)) }
        let paletteView = { AnyView(PaletteView(palette: palette, settings: settings)) }
        let pill = { (content: HUD.Pill.Content) in { AnyView(HUD.Pill(content: content, meter: .shared).padding(20)) } }
        settings.apiKey = "sample"
        for level: Float in [0.1, 0.5, 0.9, 0.7, 0.3, 0.8, 1, 0.6, 0.2, 0.7, 0.5, 0.9] { Meter.shared.add(level) } // someone talking
        var shots: [(String, () -> Void, () -> AnyView, NSSize)] = [
            ("journal", {}, main, home),
            ("journal-small", {}, main, NSSize(width: 900, height: 620)),
            ("journal-setup", { Demo.missing = [.accessibility] }, main, home),
            ("style-everywhere", { Demo.missing = []; nav.tab = .style }, main, home),
            ("style-app", { nav.styledApp = library.styles[1].id }, main, home),
            ("style-override", { settings.writeIn = .urdu }, main, home),
            ("style-nokey", { settings.writeIn = nil; settings.apiKey = "" }, main, home),
            ("words", { settings.apiKey = "sample"; nav.tab = .words }, main, home),
            ("words-empty", { library.words = []; library.snippets = [] }, main, home),
            ("journal-empty", { nav.tab = .journal; library.notes = []; History.shared.clear() }, main, home),
        ]
        shots += (SetupStep.steps + [.done]).map { step in ("setup-\(step.rawValue)", { nav.setupStep = step; Demo.missing = [step] }, main, home) }
        shots += SettingsPage.allCases.map { page in ("settings-\(page)", { nav.settingsPage = page; Demo.missing = []; settings.devMode = page == .about }, settingsView, settingsSize) }
        shots += [
            ("settings-fix", { nav.settingsPage = .general; Demo.missing = [.accessibility]; settings.devMode = false }, settingsView, settingsSize),
            ("palette-pick", {
                palette.source = "bhai kal ki meeting cancel kr do mujhe bilkul time nahi hai, next week rakh lo"
                palette.sourceApp = "Slack"
            }, paletteView, small),
            ("palette-filter", { palette.instruction = "for" }, paletteView, small),
            ("palette-results", {
                palette.instruction = ""
                palette.lastAction = Action.rewrite[2]
                palette.versions = [
                    "Could we cancel tomorrow’s meeting? I’m short on time this week. Would sometime next week work instead?",
                    "I won’t be able to make tomorrow’s meeting. Can we move it to next week?",
                    "Unfortunately, I need to cancel tomorrow’s meeting due to time constraints. Please suggest a time next week.",
                ]
            }, paletteView, tall),
            ("palette-regenerate", { palette.busy = true }, paletteView, tall),
            ("palette-refined", {
                palette.busy = false
                palette.rewrite = { _, _, _, _ in ["Kal ki meeting cancel kar dein, agle hafte rakh lein.", "کل کی میٹنگ منسوخ کر دیں، مجھے وقت نہیں ہے۔ اگلے ہفتے رکھ لیں۔"] }
                palette.show(.init(length: .shorter, refinements: ["mention the deck", "sound warmer"]))
            }, paletteView, tall),
            ("palette-error", { palette.back(); palette.error = "Can’t reach Groq. Check your internet connection." }, paletteView, small),
            ("palette-busy", { palette.error = nil; palette.busy = true }, paletteView, small),
            ("palette-write", { palette.busy = false; palette.source = "" }, paletteView, small),
            ("palette-nokey", { palette.needsKey = true }, paletteView, small),
        ]
        shots += [
            ("listening", .listening(.dictate, since: .now, app: "WhatsApp", how: "Casual, Roman Urdu")),
            ("hands-free", .listening(.handsFree, since: .now, app: "Slack", how: "Casual")), ("command", .listening(.command, since: .now, app: "Slack", how: "")),
            ("writing", .message("Writing…", .progress)), ("done", .message("+18s saved", .done, badge: "⌘Z")),
            ("info", .message("Writing in Roman Urdu", .info("globe"))), ("learned", .message("Added “Supabase” to your words", .done, badge: "Undo")),
            ("error", .message("Didn’t catch that. Try again.", .error)),
        ].map { name, content in ("pill-\(name)", {}, pill(content), NSSize(width: 480, height: 80)) }
        let idle = PillButtons(), open = PillButtons()
        (open.isOpen, open.micName) = (true, "MacBook Pro Microphone")
        open.openSize = NSHostingView(rootView: HUD.Options(buttons: open)).fittingSize
        for (name, buttons) in [("rest", idle), ("options", open)] {
            shots.append(("pill-\(name)", {}, { AnyView(HUD.IdlePill(edge: .bottom, buttons: buttons).padding(20)) }, NSSize(width: 660, height: 80)))
        }
        shots.append(("app-picker", {}, { AnyView(AppPicker(installed: .shared, library: library, used: ["Notes", "Claude"], pick: { _ in })) }, NSSize(width: 300, height: 392)))
        shots.append(("copy-card", {}, { AnyView(CopyCard(text: "Group the settings page by what people are trying to do, not by feature.").padding(20)) }, NSSize(width: 430, height: 170)))

        // `--dark` renders the dark appearance.
        let appearance = NSAppearance(named: CommandLine.arguments.contains("--dark") ? .darkAqua : .aqua)
        for (name, prepare, view, size) in shots {
            prepare()
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = appearance
            let host = NSHostingView(rootView: view())
            host.sizingOptions = []
            window.contentView = host
            window.setContentSize(size)
            RunLoop.main.run(until: .now + 0.5) // let SwiftUI and the AppKit-backed lists lay out
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
            host.cacheDisplay(in: host.bounds, to: rep)
            let url = URL(fileURLWithPath: folder).appendingPathComponent("\(name).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print(url.path)
        }
    }
}
