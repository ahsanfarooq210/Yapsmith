import AppKit
import Carbon
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var usageItem: NSMenuItem!
    private var homeWindow: NSWindow?
    private var actionItems: [NSMenuItem] = []
    private var update: Release?
    private let palette = Palette.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies (say /Applications and a dev build) would both hear fn and paste everything twice; the newest wins.
        NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0 != NSRunningApplication.current }
            .forEach { $0.terminate() }
        NSApp.mainMenu = Self.mainMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "wand.and.stars", accessibilityDescription: "Reword")

        let menu = NSMenu()
        menu.delegate = self
        usageItem = NSMenuItem(title: "Reword \(Updates.version)", action: nil, keyEquivalent: "")
        usageItem.isEnabled = false
        menu.addItem(usageItem)
        menu.addItem(.separator())
        let open = NSMenuItem(title: "Open Reword", action: #selector(openHome), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        for action in Hotkeys.actions {
            let entry = NSMenuItem(title: action.title, action: #selector(runAction(_:)), keyEquivalent: "")
            entry.representedObject = action.id
            entry.target = self
            menu.addItem(entry)
            actionItems.append(entry)
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(NSMenuItem(title: "Quit Reword", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        Hotkeys.run = { id in Task { await AppDelegate.perform(id) } }
        Hotkeys.apply()
        VoiceKeys.install()
        Task { try? await Dictation.shared.prepare() } // warm the speech model so the first fn press is instant

        Task {
            guard let update = await Updates.newer() else { return }
            self.update = update
            let entry = NSMenuItem(title: "Install update: v\(update.version)", action: #selector(installUpdate), keyEquivalent: "")
            entry.target = self
            menu.insertItem(entry, at: 1)
        }

        // First launch, or something still missing: the guide walks through each step.
        showHome(TextBridge.isTrusted(prompt: false) && Settings.shared.hasKey ? .home : .start)
    }

    /// Opening the app again from Finder, Spotlight or the Dock brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showHome(.home)
        return true
    }

    // Back to a menu bar–only app once the window is closed.
    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func menuWillOpen(_ menu: NSMenu) {
        for entry in actionItems {
            guard let id = entry.representedObject as? String, let action = Hotkeys.actions.first(where: { $0.id == id }) else { continue }
            entry.title = "\(action.title)    \(Hotkeys.shortcut(id).label)"
        }
        let settings = Settings.shared
        usageItem.title = "Reword \(Updates.version) · " + (settings.hasKey ? settings.provider.name : "dictation only (no AI key)")
    }

    @objc private func runAction(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        Task { await Self.perform(id) }
    }

    static func perform(_ id: String) async {
        Log.add("Shortcut: \(id)")
        switch id {
        case "palette": await Palette.shared.open()
        case "rephrase": await Palette.shared.quick(Action.rewrite[0])
        case "shorten": await Palette.shared.quick(Action.rewrite[1])
        case "pasteLast":
            // For when the text landed in the wrong place, or the field lost it.
            guard let last = History.shared.entries.first(where: { $0.kind == "voice" }) else { return HUD.show("Nothing dictated yet", .error) }
            await TextBridge.paste(last.result)
        default: await Palette.shared.quick(Action.rewrite[2])
        }
    }

    @objc private func installUpdate() {
        guard let update else { return }
        Task { await Updates.install(update) }
    }

    @objc private func openHome() { showHome(.home) }
    @objc private func openSettings() { showHome(.settings) }

    func showHome(_ tab: HomeTab) {
        Navigation.shared.tab = tab
        if homeWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 660),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "Reword"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentView = NSHostingView(rootView: HomeView(nav: .shared, history: .shared, settings: .shared))
            window.setFrameAutosaveName("RewordHome")
            if !window.setFrameUsingName("RewordHome") { window.center() }
            homeWindow = window
        }
        NSApp.setActivationPolicy(.regular) // Dock icon and ⌘Tab while the window is open
        NSApp.activate(ignoringOtherApps: true)
        homeWindow?.makeKeyAndOrderFront(nil)
    }

    /// Without these menus, ⌘V/⌘C/⌘Q/⌘W don't work in our windows (e.g. pasting the API key).
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Quit Reword", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        for submenu in [appMenu, edit] {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }
        return main
    }
}

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @State private var testResult: String?
    @State private var models: [String] = []
    @State private var trusted = TextBridge.isTrusted(prompt: false)
    @State private var microphones = Microphones.all()
    @State private var loginOn = LoginItem.isOn
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Permission") {
                HStack {
                    Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(trusted ? .green : .orange)
                    Text(trusted ? "Accessibility is on. Hotkeys can read and replace text."
                                 : "Turn on Reword in Privacy & Security › Accessibility.")
                    Spacer()
                    if !trusted {
                        Button("Open settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                    }
                }
            }

            Section {
                if !settings.hasKey {
                    Text("Dictation works without a key. To rewrite text and clean up spoken lists and corrections, add a free key: pick a service, click “Get a free key”, sign in, copy the key and paste it here.")
                        .foregroundStyle(.secondary)
                }
                Picker("Service", selection: $settings.provider) {
                    ForEach(Provider.allCases) { Text($0.name).tag($0) }
                }
                Text(settings.provider.hint).font(.caption).foregroundStyle(.secondary)
                if settings.provider == .custom {
                    TextField("Base URL", text: $settings.customURL, prompt: Text("https://api.example.com/v1/"))
                }
                HStack {
                    SecureField("API key", text: $settings.apiKey, prompt: Text("Paste your key")).onSubmit(test)
                    if let page = settings.provider.keyPage { Link("Get a free key", destination: page) }
                }
                if models.isEmpty {
                    TextField("Model", text: $settings.model, prompt: Text(settings.provider.fallbackModel))
                } else {
                    // Keeps a model the user typed earlier selectable even if it isn't in the live list.
                    Picker("Model", selection: Binding(get: { settings.activeModel }, set: { settings.model = $0 })) {
                        ForEach(models.contains(settings.activeModel) ? models : [settings.activeModel] + models, id: \.self) { Text($0).tag($0) }
                    }
                }
                HStack {
                    Text("Your key stays in this Mac's Keychain and goes only to \(settings.provider.name).")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Test key", action: test).disabled(!settings.hasKey)
                }
                if let testResult { Text(testResult).font(.caption) }
            } header: {
                Text("AI")
            }
            .onChange(of: settings.provider) { models = []; testResult = nil }
            .task(id: "\(settings.provider.rawValue) \(settings.hasKey)") {
                guard settings.hasKey else { return }
                models = (try? await Rewriter.models(settings.provider, key: settings.apiKey)) ?? []
            }

            Section("Voice") {
                Picker("I speak", selection: $settings.voiceLocale) {
                    ForEach(Dictation.languages, id: \.0) { Text($0.1).tag($0.0) }
                }
                Picker("Microphone", selection: $settings.micID) {
                    Text("System default").tag(0)
                    ForEach(microphones, id: \.id) { Text($0.name).tag($0.id) }
                }
                Toggle("Boost quiet voice (whisper mode)", isOn: $settings.boostQuietVoice)
                Toggle("Clean up with AI: fillers, corrections, lists, punctuation", isOn: $settings.cleanUpVoice)
                Text("Speech is turned into text on this Mac, and simple cleanup (fillers, spoken punctuation) is instant and offline. Corrections, spoken lists, and apps set to another tone or script use your AI key when you've added one. In System Settings › Keyboard, set “Press 🌐 key to” to “Do Nothing” so fn is free for Reword.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Behavior") {
                Toggle("Show 3 versions in the palette", isOn: $settings.showVersions)
                Text("Off: the first result replaces your text right away.").font(.caption).foregroundStyle(.secondary)
                Toggle("Open Reword at login", isOn: Binding(get: { loginOn }, set: { on in
                    do { try LoginItem.set(on); loginError = nil } catch { loginError = error.localizedDescription }
                    loginOn = LoginItem.isOn
                }))
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
            }

            Section("Your style") {
                TextField("Tone notes", text: $settings.toneNotes,
                          prompt: Text("Warm but to the point. Short sentences. Keep my emojis."), axis: .vertical)
                    .lineLimit(3...6)
            }

            Section("Hotkeys") {
                ForEach(Hotkeys.actions, id: \.id) { action in
                    LabeledContent(action.title) { HotkeyRecorder(id: action.id) }
                }
                LabeledContent("Dictate / hands-free / voice command", value: "hold fn / fn fn / fn + ⌃")
                LabeledContent("Undo a rewrite", value: "⌘Z in the app")
            }

            Section("Developer") {
                Toggle("Developer mode: keep a log", isOn: $settings.devMode)
                Text("The log shows what Reword heard, what it sent to the AI, what came back and how long each step took. Share it when something goes wrong. It includes what you dictate and rewrite, never your key.")
                    .font(.caption).foregroundStyle(.secondary)
                if settings.devMode {
                    HStack {
                        Button("Copy log") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(Log.shareable(), forType: .string)
                        }
                        Button("Open log") { NSWorkspace.shared.open(Log.url) } // Console shows it live
                        Button("Clear") { Log.clear() }
                    }
                }
            }
            .onChange(of: settings.devMode) { if settings.devMode { Log.add("Developer mode on · Reword \(Updates.version)") } }
        }
        .formStyle(.grouped)

        .task {
            // macOS sends no event when the permission flips, so check while Settings is open.
            while !Task.isCancelled {
                trusted = TextBridge.isTrusted(prompt: false)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// Loads the models this key can use (picking a good one only if none is chosen), then sends a tiny request.
    private func test() {
        testResult = "Testing…"
        Task {
            do {
                if let found = try? await Rewriter.models(settings.provider, key: settings.apiKey), !found.isEmpty {
                    models = found
                    if settings.model.isEmpty, !found.contains(settings.activeModel) { settings.model = found[0] }
                }
                let reply = try await Rewriter.complete(system: "Reply with the single word OK.", text: "ping")
                testResult = "✓ Works with \(settings.activeModel) · replied “\(reply.prefix(20))”"
            } catch {
                testResult = error.localizedDescription
            }
        }
    }
}

/// Rewrites need the user's own AI key; dictation doesn't. Explains that instead of failing.
@MainActor
enum KeyGate {
    static func allow(_ feature: String) -> Bool {
        guard !Settings.shared.hasKey else { return true }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "\(feature) needs a free AI key"
        alert.informativeText = "Dictation works without one. For this, add a free key from Google Gemini, Groq or OpenRouter. It takes about a minute, and the key stays on this Mac."
        alert.addButton(withTitle: "Add a free key")
        alert.addButton(withTitle: "Not now")
        if alert.runModal() == .alertFirstButtonReturn { (NSApp.delegate as? AppDelegate)?.showHome(.settings) }
        return false
    }
}

/// Click, then press the new shortcut. Esc cancels, Delete resets to the default.
struct HotkeyRecorder: View {
    let id: String
    @State private var label = ""
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button(recording ? "Press keys…" : label) { recording ? stop() : start() }
            .font(.system(.body, design: .monospaced))
            .onAppear { label = Hotkeys.shortcut(id).label }
            .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch event.keyCode {
            case 53: break // Esc: keep the old one
            case 51: Hotkeys.set(id, nil) // Delete: back to default
            default:
                guard let shortcut = Hotkeys.shortcut(from: event) else { return nil } // needs a modifier
                Hotkeys.set(id, shortcut)
            }
            label = Hotkeys.shortcut(id).label
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}

enum SelfTest {
    static func run() {
        precondition(Rewriter.parseVersions(#"{"versions":["A","B","C"]}"#) == ["A", "B", "C"])
        precondition(Rewriter.parseVersions("Sure! ```json\n{\"versions\": [\" One \", \"\"]}\n```") == ["One"], "trims, drops empties, ignores prose")
        precondition(Rewriter.parseVersions("Just plain text") == ["Just plain text"], "falls back to the raw reply")
        precondition(Rewriter.parseVersions("{\"versions\": [\"- a\n- b\", \"- c\"]}") == ["- a\n- b", "- c"], "raw line breaks inside strings")
        precondition(Rewriter.parseVersions(#"{"versions":["A"]} Note: {not json}"#) == ["A"], "prose with braces after the JSON")
        precondition(Rewriter.parseVersions("```\n```").isEmpty)
        let snippets = [Snippet(trigger: "my calendar", text: "cal.com/me"), Snippet(trigger: "sign off", text: "Best,\nSam")]
        precondition(Library.expand("Book here: My Calendar.", with: snippets) == "Book here: cal.com/me", "case-insensitive, eats trailing period")
        precondition(Library.expand("Thanks. sign off", with: snippets) == "Thanks. Best,\nSam")
        precondition(Library.expand("my calendars are full", with: snippets) == "my calendars are full", "whole words only")
        let prompt = Rewriter.systemPrompt(Action.rewrite[1], length: .shorter, count: 3, notes: "")
        precondition(prompt.contains("3 clearly different versions") && prompt.contains("shorter than the input"))
        let optionR = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.option], timestamp: 0, windowNumber: 0,
                                       context: nil, characters: "®", charactersIgnoringModifiers: "r", isARepeat: false, keyCode: 15)!
        precondition(Hotkeys.shortcut(from: optionR) == Shortcut(keyCode: 15, modifiers: optionKey, label: "⌥R"), "hotkey recorder")
        let bare = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                    context: nil, characters: "r", charactersIgnoringModifiers: "r", isARepeat: false, keyCode: 15)!
        precondition(Hotkeys.shortcut(from: bare) == nil, "a key without modifiers would hijack typing")
        precondition(Library.appName("\u{200E}WhatsApp") == "WhatsApp", "invisible marks in app names")
        precondition(Cleanup.quickClean("um so the deploy is late new line thanks") == "So the deploy is late\nThanks")
        precondition(Cleanup.quickClean("hello comma how are you question mark") == "Hello, how are you?")
        precondition(Cleanup.quickClean("the trial period ends") == "The trial period ends", "\"period\" is a normal word")
        precondition(Cleanup.needsAI("the meeting is at 2 actually 3", style: nil, locale: "en-US"))
        precondition(!Cleanup.needsAI("hey can you send me the report", style: nil, locale: "en-US"), "plain speech skips the AI")
        let whatsapp = AppStyle(app: "WhatsApp", tone: .casual, script: .romanUrdu)
        precondition(!Cleanup.needsAI("kal milte hain", style: whatsapp, locale: "ur-IN"), "already Roman Urdu")
        precondition(Cleanup.needsAI("کل ملتے ہیں", style: whatsapp, locale: "ur-IN"), "Urdu script needs Roman Urdu")
        precondition(Rewriter.better("gemini-3-flash", than: "gemini-3-flash-lite", .gemini), "stable before lite")
        precondition(Rewriter.better("gemini-3-flash", than: "gemini-2.5-flash", .gemini), "newest first")
        precondition(Rewriter.better("openai/gpt-oss-120b", than: "qwen/qwen3.8-27b", .groq), "preferred family first")
        precondition(Cleanup.needsAI("I am looking, sorry, it's still loading", style: nil, locale: "en-US"), "cue followed by a comma")
        precondition(Cleanup.needsAI("kal milte hain. Nahi nahi, parson", style: nil, locale: "ur-IN"))
        let said = "Meeting with Ahmed tomorrow"
        precondition(DictionaryLearning.correction(pasted: said, before: "Hi team.", after: "Hi team. Meeting with Ahmad tomorrow") == "Ahmad")
        precondition(DictionaryLearning.correction(pasted: "call iphone support", before: "", after: "call iPhone support") == "iPhone", "case fix")
        precondition(DictionaryLearning.correction(pasted: said, before: "", after: "Meeting with Ahm tomorrow") == nil, "still typing")
        precondition(DictionaryLearning.correction(pasted: said, before: "", after: "Let's skip the meeting") == nil, "a rewrite, not a fix")
        precondition(DictionaryLearning.correction(pasted: said, before: "", after: "Meeting with Ahmad tomorrow and Sara") == nil, "more typed")
        precondition(DictionaryLearning.correction(pasted: said, before: "", after: "Meeting with Bilal tomorrow") == nil, "a different name")
        precondition(DictionaryLearning.distance("kitten", "sitting") == 3 && DictionaryLearning.distance("", "abc") == 3)
        precondition(WordDiff.diff("hello there", "Hello there.").allSatisfy { $0.change == .same }, "case and punctuation aren't changes")
        precondition(WordDiff.diff("kal 5 baje", "Kal 6 baje.").map(\.change) == [.same, .removed, .added, .same])
        precondition(WordDiff.diff("", "hi").map(\.change) == [.added] && WordDiff.diff("hi", "").map(\.change) == [.removed])
        print("self-test passed")
    }
}

/// Dev tool: `Reword --snapshot <folder>` renders each screen to PNG without needing Screen Recording permission.
@MainActor
enum Snapshot {
    static func run(to folder: String) {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let palette = Palette.shared
        palette.source = "bhai kal ki meeting cancel kr do mujhe bilkul time nahi hai, next week rakh lo"
        let home = { AnyView(HomeView(nav: .shared, history: .shared, settings: .shared).background(Color(nsColor: .windowBackgroundColor))) }
        let paletteView = { AnyView(PaletteView(palette: palette, settings: .shared)) }
        let shots: [(String, () -> Void, () -> AnyView, NSSize)] = [
            ("1-home", { Navigation.shared.tab = .home }, home, NSSize(width: 980, height: 660)),
            ("2-history", { Navigation.shared.tab = .history }, home, NSSize(width: 980, height: 660)),
            ("3-settings", { Navigation.shared.tab = .settings }, home, NSSize(width: 980, height: 900)),
            ("6-dictionary", { Navigation.shared.tab = .dictionary }, home, NSSize(width: 980, height: 660)),
            ("7-snippets", { Navigation.shared.tab = .snippets }, home, NSSize(width: 980, height: 660)),
            ("8-styles", { Navigation.shared.tab = .styles }, home, NSSize(width: 980, height: 660)),
            ("4-palette", {}, paletteView, NSSize(width: 600, height: 560)),
            ("5-versions", {
                palette.lastAction = Action.rewrite[2]
                palette.versions = [
                    "Could we cancel tomorrow's meeting? I'm short on time this week. Would sometime next week work instead?",
                    "I won't be able to make tomorrow's meeting. Can we move it to next week?",
                    "Unfortunately, I need to cancel tomorrow's meeting due to time constraints. Please suggest a time next week.",
                ]
            }, paletteView, NSSize(width: 600, height: 560)),
        ]
        for (name, prepare, view, size) in shots {
            prepare()
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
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

if let index = CommandLine.arguments.firstIndex(of: "--snapshot"), index + 1 < CommandLine.arguments.count {
    MainActor.assumeIsolated { Snapshot.run(to: CommandLine.arguments[index + 1]) }
    exit(0)
}

/// Dev tool: `Reword --transcribe <audio file> <locale> [app]` prints what dictation hears and what it would type.
if let index = CommandLine.arguments.firstIndex(of: "--transcribe"), index + 2 < CommandLine.arguments.count {
    let args = CommandLine.arguments
    Task { @MainActor in
        Settings.shared.voiceLocale = args[index + 2]
        var start = Date()
        let raw = (try? await Dictation.transcribe(file: URL(fileURLWithPath: args[index + 1]), locale: args[index + 2])) ?? "(failed)"
        print(String(format: "heard (%.1fs): ", Date().timeIntervalSince(start)) + raw)
        start = Date()
        let typed = await Cleanup.run(raw, app: index + 3 < args.count ? args[index + 3] : "Notes", fieldText: nil)
        print(String(format: "typed (%.1fs): ", Date().timeIntervalSince(start)) + typed)
        exit(0)
    }
    RunLoop.main.run()
}

/// Dev tool: `Reword --test-update <dmg> <installed app>` runs the updater's swap on a copy, without relaunching.
if let index = CommandLine.arguments.firstIndex(of: "--test-update"), index + 2 < CommandLine.arguments.count {
    do {
        try Updates.replace(URL(fileURLWithPath: CommandLine.arguments[index + 2]), withAppIn: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
        print("update installed")
    } catch {
        print("update refused: \(error.localizedDescription)")
    }
    exit(0)
}

/// Dev tool: `Reword --pill-test` shows each pill state and prints its size, so a broken pill is caught without dictating.
if CommandLine.arguments.contains("--pill-test") {
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for (text, style) in [("", HUD.Style.listening), ("Writing…", .progress), ("Done · ⌘Z to undo", .done)] {
            HUD.show(text, style)
            let frame = HUD.shownFrame ?? .zero
            print("\(text): \(Int(frame.width))×\(Int(frame.height)) at \(Int(frame.minX)),\(Int(frame.minY))")
            precondition(frame.width > 40 && frame.height > 20, "pill is invisible")
            RunLoop.main.run(until: Date() + 1.5) // long enough to look at it
        }
        HUD.hide()
    }
    exit(0)
}

if CommandLine.arguments.contains("--voice-test") {
    Task { @MainActor in
        await VoiceTest.run()
        exit(0)
    }
    RunLoop.main.run()
}

if CommandLine.arguments.contains("--live-test") {
    Task { @MainActor in
        await LiveTest.run()
        exit(0)
    }
    RunLoop.main.run()
}

if CommandLine.arguments.contains("--self-test") {
    SelfTest.run()
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
