import AppKit
import AVFoundation
import Carbon
import Combine
import Speech
import SwiftUI
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate, UNUserNotificationCenterDelegate {
    private var statusItem: NSStatusItem!
    private var usageItem: NSMenuItem!
    private var updateItem: NSMenuItem!
    private var homeWindow: NSWindow?
    private var actionItems: [NSMenuItem] = []
    private var writeInItem: NSMenuItem!
    private var appearance: AnyCancellable?
    private let palette = Palette.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies (say /Applications and a dev build) would both hear fn and paste everything twice; the newest wins.
        NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0 != NSRunningApplication.current }
            .forEach { $0.terminate() }
        NSApp.mainMenu = Self.mainMenu()
        appearance = Settings.shared.$appearance.sink { $0.apply() } // now, and whenever Settings changes it
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "wand.and.stars", accessibilityDescription: "Yapsmith")

        let menu = NSMenu()
        menu.delegate = self
        usageItem = NSMenuItem(title: "Yapsmith \(Updates.version)", action: nil, keyEquivalent: "")
        usageItem.isEnabled = false
        menu.addItem(usageItem)
        updateItem = NSMenuItem(title: "Check for Updates…", action: #selector(updateNow), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)
        menu.addItem(.separator())
        let open = NSMenuItem(title: "Open Yapsmith", action: #selector(openHome), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        for action in Hotkeys.actions {
            let entry = NSMenuItem(title: action.title, action: #selector(runAction(_:)), keyEquivalent: "")
            entry.representedObject = action.id
            entry.target = self
            menu.addItem(entry)
            actionItems.append(entry)
        }
        writeInItem = NSMenuItem(title: "Write in", action: nil, keyEquivalent: "")
        writeInItem.submenu = NSMenu()
        for (index, script) in Settings.writeInChoices.enumerated() {
            let choice = NSMenuItem(title: Settings.writeInTitle(script), action: #selector(chooseWriteIn(_:)), keyEquivalent: "")
            choice.tag = index
            choice.target = self
            writeInItem.submenu?.addItem(choice)
            if script == nil { writeInItem.submenu?.addItem(.separator()) }
        }
        menu.addItem(writeInItem)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(NSMenuItem(title: "Quit Yapsmith", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        Hotkeys.run = { id in Task { await AppDelegate.perform(id) } }
        Hotkeys.apply()
        VoiceKeys.install()
        HUD.hide() // the resting dash, where the pill will appear
        Task { try? await Dictation.shared.prepare() } // warm the speech model so the first fn press is instant

        UNUserNotificationCenter.current().delegate = self
        Task { await watchForUpdates() }
        Task { await sendWeeklyRecaps() }

        if CommandLine.arguments.contains("--dictation-test") {
            Task { await Self.dictationTest() }
            return
        }
        if CommandLine.arguments.contains("--tap-test") {
            Task { await Self.tapTest() }
            return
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
        usageItem.title = "Yapsmith \(Updates.version) · " + (settings.offlineMode ? "offline" : settings.hasKey ? settings.provider.name : "dictation only (no AI key)")
        writeInItem.title = settings.writeIn == nil ? "Write in" : "Write in: \(Settings.writeInTitle(settings.writeIn))"
        for choice in writeInItem.submenu?.items ?? [] where !choice.isSeparatorItem {
            choice.state = Settings.writeInChoices[choice.tag] == settings.writeIn ? .on : .off
        }
    }

    @objc private func chooseWriteIn(_ sender: NSMenuItem) {
        Settings.shared.writeIn = Settings.writeInChoices[sender.tag]
        HUD.show("Writing in \(Settings.writeInTitle(Settings.shared.writeIn).lowercased())", .done)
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
        case "prompt": await Palette.shared.quick(Action.promptEngineer)
        case "translate": await Palette.shared.quick(Action.translate)
        case "writeIn":
            Settings.shared.writeIn = Settings.nextWriteIn(after: Settings.shared.writeIn)
            HUD.show("Writing in \(Settings.writeInTitle(Settings.shared.writeIn).lowercased())", .done)
        case "pasteLast":
            // For when the text landed in the wrong place, or the field lost it.
            guard let last = History.shared.entries.first(where: \.isVoice) else { return HUD.show("Nothing dictated yet", .error) }
            await TextBridge.paste(last.result)
        default: await Palette.shared.quick(Action.rewrite[2])
        }
    }

    /// GitHub can't push to the app, so it asks at launch and every 3 hours (a menu bar app runs for days) until there's one.
    /// Installing asks again, so a release that lands after this one still gets picked up.
    private func watchForUpdates() async {
        while true {
            if let update = try? await Updates.newer() {
                updateItem.title = "Install update: v\(update.version)"
                return await Updates.notify(update)
            }
            try? await Task.sleep(for: .seconds(3 * 3600))
        }
    }

    /// Once a week, from Monday morning: last week's numbers as a notification. Checked hourly, since the app runs for days.
    private func sendWeeklyRecaps() async {
        while true {
            let calendar = Calendar.current
            let week = calendar.dateInterval(of: .weekOfYear, for: .now)?.start.timeIntervalSince1970 ?? 0
            let morning = calendar.component(.hour, from: .now) >= 9 || !calendar.isDate(.now, inSameDayAs: Date(timeIntervalSince1970: week))
            if Settings.shared.weeklyRecap, morning, UserDefaults.standard.double(forKey: "recapWeek") != week {
                UserDefaults.standard.set(week, forKey: "recapWeek")
                if let line = History.shared.lastWeekRecap { await Updates.post("recap", "Your week with Yapsmith", line) }
            }
            try? await Task.sleep(for: .seconds(3600))
        }
    }

    /// Dev tool: `Yapsmith.app/Contents/MacOS/Yapsmith --dictation-test [audio]` runs real dictations from the mic without fn,
    /// then quits. Alone, each is cancelled after 2 s (nothing typed, saved or sent). With an audio file, it's played
    /// through the speakers while the mic listens, and the dictation finishes normally: typed into the focused app,
    /// saved, and watched for fixes.
    private static func dictationTest() async {
        let args = CommandLine.arguments, audio = args.firstIndex(of: "--dictation-test").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        for round in 1...3 {
            Dictation.shared.start(.dictate)
            try? await Task.sleep(for: .seconds(1))
            if let audio {
                let player = Process()
                player.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
                player.arguments = [audio]
                try? player.run()
                while player.isRunning { try? await Task.sleep(for: .milliseconds(100)) }
                Dictation.shared.stop()
                for _ in 0..<200 where Dictation.shared.isActive { try? await Task.sleep(for: .milliseconds(100)) }
                print("round \(round): stopped, still active: \(Dictation.shared.isActive)")
                // --overlap: start the next one at once, while Groq still has this one (as with a slow VPN).
                try? await Task.sleep(for: .seconds(args.contains("--overlap") ? 0.1 : 6)) // the paste, and some of the fix watching
            } else {
                Dictation.shared.cancel(quietly: true)
                try? await Task.sleep(for: .seconds(2))
            }
            print("round \(round) ok")
        }
        if args.contains("--overlap") { try? await Task.sleep(for: .seconds(70)) } // let hung requests time out here
        print("done")
        exit(0)
    }

    /// Dev tool: `Yapsmith.app/Contents/MacOS/Yapsmith --tap-test` forces AVAudioEngine's tap exception (a second tap on the
    /// same bus) and checks it comes back as an error while the app, and the pill's main-actor timer, keep running.
    private static func tapTest() async {
        let engine = AVAudioEngine(), (_, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
        do {
            let format = try await Dictation.shared.prepare()
            try Dictation.tap(engine, to: format, boost: false, into: input)
            try Dictation.tap(engine, to: format, boost: false, into: input)
            print("FAIL: the second tap didn't raise")
        } catch {
            print("second tap: \(error.localizedDescription) [\((error as? Dictation.TapError)?.reason ?? "not a tap error")]")
        }
        try? await Task.sleep(for: .seconds(3)) // the pill's timer checks the main actor every 0.4 s: where it crashed
        print("still running")
        exit(0)
    }

    @objc private func updateNow() { Task { await Updates.installLatest() } }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if response.notification.request.identifier == "update" { return await Updates.installLatest() }
        await MainActor.run { showHome(.home) }
    }

    // Shown, and kept in Notification Center, even while the Yapsmith window is in front.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    @objc private func openHome() { showHome(.home) }
    @objc private func openSettings() { showHome(.settings) }

    func showHome(_ tab: HomeTab) {
        Navigation.shared.tab = tab
        if homeWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 660),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "Yapsmith"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentView = NSHostingView(rootView: HomeView(nav: .shared, history: .shared, settings: .shared))
            window.setFrameAutosaveName("YapsmithHome")
            if !window.setFrameUsingName("YapsmithHome") { window.center() }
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
        appMenu.addItem(withTitle: "Quit Yapsmith", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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

/// Rewrites need the user's own AI key; dictation doesn't. Explains that instead of failing.
@MainActor
enum KeyGate {
    static func allow(_ feature: String) -> Bool {
        guard !Settings.shared.canRewrite else { return true }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "\(feature) needs a free AI key"
        alert.informativeText = "Dictation works without one. For this, add a free key from Google Gemini, Groq or OpenRouter. It takes about a minute, and the key stays on this Mac."
        alert.addButton(withTitle: "Add a free key")
        alert.addButton(withTitle: "Not now")
        if alert.runModal() == .alertFirstButtonReturn {
            Navigation.shared.settingsPage = .ai
            (NSApp.delegate as? AppDelegate)?.showHome(.settings)
        }
        return false
    }
}

enum SelfTest {
    static func run() {
        let sample = [HistoryEntry(date: .now, action: "Dictation", app: "Slack", original: Array(repeating: "word", count: 400).joined(separator: " "),
                                   result: "", kind: "voice", seconds: 120)]
        precondition(History.recap(sample) == "8 min saved · 400 words · mostly in Slack", History.recap(sample) ?? "nil")
        precondition(Rewards.target(previous: 0) == 2_000 && Rewards.target(previous: 4_600) == 5_500, "10% more, in 500s")
        let midnight = Calendar.current.startOfDay(for: .now), ago = { Calendar.current.date(byAdding: .day, value: -$0, to: midnight)! }
        precondition(Rewards.longest([ago(0), ago(1), ago(5), ago(6), ago(7)]) == 3 && Rewards.longest([]) == 0)
        precondition(History.recap([]) == nil && History.short(12.4) == "12s")
        let rightOption = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.option.rawValue | 0x40)
        let leftOption = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.option.rawValue | 0x20)
        precondition(DictationKey.rightOption.isDown(rightOption) && !DictationKey.rightOption.isDown(leftOption), "left ⌥ isn't the dictation key")
        precondition(DictationKey.fn.isDown(.function) && !DictationKey.rightCommand.isDown(.command))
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
        precondition(Library.fill("Hi {name}, see {clipboard}", clipboard: "cal.com/me", name: "Sam") == "Hi Sam, see cal.com/me")
        precondition(!Library.fill("{date} {time} {day}", name: "").contains("{"), "every date variable filled")
        let prompt = Rewriter.systemPrompt(Action.rewrite[1], length: .shorter, count: 3, notes: "")
        precondition(prompt.contains("3 clearly different versions") && prompt.contains("shorter than the input"))
        let optionR = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.option], timestamp: 0, windowNumber: 0,
                                       context: nil, characters: "®", charactersIgnoringModifiers: "r", isARepeat: false, keyCode: 15)!
        precondition(Hotkeys.shortcut(from: optionR) == Shortcut(keyCode: 15, modifiers: optionKey, label: "⌥R"), "hotkey recorder")
        let bare = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                    context: nil, characters: "r", charactersIgnoringModifiers: "r", isARepeat: false, keyCode: 15)!
        precondition(Hotkeys.shortcut(from: bare) == nil, "a key without modifiers would hijack typing")
        precondition(Library.appName("\u{200E}WhatsApp") == "WhatsApp", "invisible marks in app names")
        let screen = NSRect(x: 0, y: 25, width: 1440, height: 850), dash = NSSize(width: 52, height: 20)
        precondition(HUD.Edge.bottom.frame(dash, in: screen) == NSRect(x: 694, y: 33, width: 52, height: 20), "Wispr's bar: 14 pt up")
        precondition(HUD.Edge.right.frame(NSSize(width: 20, height: 52), in: screen) == NSRect(x: 1420, y: 424, width: 20, height: 52), "6 pt in")
        precondition(HUD.Edge.nearest(to: NSPoint(x: 900, y: 120), in: screen) == .bottom)
        precondition(HUD.Edge.nearest(to: NSPoint(x: 60, y: 500), in: screen) == .left)
        precondition(HUD.Edge.nearest(to: NSPoint(x: 1400, y: 300), in: screen) == .right, "pill drops on the nearest edge")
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
        let common: Set = ["meeting", "with", "tomorrow", "about", "call", "support", "let's", "skip", "the", "and", "hi", "team",
                           "their", "there", "is", "a", "plan"]
        let fixes = { (from: String, to: String, known: [String]) in
            DictionaryLearning.corrections(from: from, to: to, known: known, isWord: { common.contains($0.lowercased()) })
        }
        let said = "Hi team. Meeting with Ahmed tomorrow"
        precondition(fixes(said, "Hi team. Meeting with Ahmad tomorrow", []) == ["Ahmad"])
        precondition(fixes("call iphone support", "call iPhone support", []) == ["iPhone"], "case fix")
        precondition(fixes(said, "Hi team. Meeting with Ahm tomorrow", []).isEmpty, "still typing")
        precondition(fixes(said, "Let's skip the meeting", []).isEmpty, "a rewrite, not a fix")
        precondition(fixes(said, "Hi team. Meeting with Ahmad tomorrow and Sara", []) == ["Ahmad"], "typing more doesn't count")
        precondition(fixes(said, "Hi team. Meeting with Bilal tomorrow", []).isEmpty, "a different name")
        precondition(fixes("Meeting Ahmed about cuber nettys and you tube", "Meeting Ahmad about Kubernetes and YouTube", ["ahmad"])
                     == ["Kubernetes", "YouTube"], "several fixes at once, known words skipped")
        precondition(fixes(said, "Hi team. Meeting with Ahmad tomorrow.", []) == ["Ahmad"], "punctuation isn't a fix")
        precondition(fixes("their is a plan", "there is a plan", []).isEmpty, "a grammar fix, not a term")
        precondition(fixes("about the release form.", "about the release form.Ke Barah", []).isEmpty, "the next dictation glued on")
        precondition(Dictation.fallbacks(for: "hi-IN") == ["hi-IN", "ur-IN", "mul-IN", "en-IN", "en-US"], "Hindi falls back to Urdu first")
        precondition(Dictation.fallbacks(for: "en-US") == ["en-US", "en-IN"])
        precondition(Cleanup.deadline(words: 50) == 2.75 && Cleanup.deadline(words: 200) == 5, "longer dictations may wait longer")
        precondition(Dictation.contextWords(name: "Noor Muhammad", fieldText: "ping Osama about Osama's v2.1 and the deploy") == ["Noor", "Muhammad", "Osama"],
                     "names from the field, once each; everyday words skipped")
        precondition(DictionaryLearning.distance("kitten", "sitting") == 3 && DictionaryLearning.distance("", "abc") == 3)
        precondition(WordDiff.diff("hello there", "Hello there.").allSatisfy { $0.change == .same }, "case and punctuation aren't changes")
        precondition(WordDiff.diff("kal 5 baje", "Kal 6 baje.").map(\.change) == [.same, .removed, .added, .same])
        precondition(WordDiff.diff("", "hi").map(\.change) == [.added] && WordDiff.diff("hi", "").map(\.change) == [.removed])
        let write = Rewriter.systemPrompt(.custom("reply to Ali"), length: .same, count: 3, notes: "", hasText: false)
        precondition(write.contains("reply to Ali") && !write.contains("only rewrite"), "nothing selected: write it")
        precondition(!Rewriter.systemPrompt(.custom("answer this"), length: .same, count: 1, notes: "").contains("Never answer"), "custom does what it says")
        precondition(Rewriter.systemPrompt(Action.rewrite[0], length: .same, count: 1, notes: "").contains("only rewrite"), "presets stay rewrites")
        let light = Cleanup.instructions(app: "Notes", style: nil, words: [], fieldText: nil, level: .light)
        precondition(!light.contains("takes back") && light.contains("Never summarize"), "light keeps every word")
        precondition(Cleanup.instructions(app: "Notes", style: nil, words: [], fieldText: nil).contains("takes back"), "balanced fixes take-backs")
        precondition(Cleanup.instructions(app: "Cursor", style: nil, words: [], fieldText: nil).contains("\"forward slash\" /"), "coding apps")
        precondition(!Cleanup.instructions(app: "Mail", style: nil, words: [], fieldText: nil).contains("\"forward slash\" /"))
        precondition(Cleanup.instructions(app: "TextEdit", style: nil, words: [], fieldText: nil, level: .polished).contains("release/1.0.7"), "paths kept in every app")
        precondition(Library.isCodingApp("Terminal") && Library.isCodingApp("Code") && !Library.isCodingApp("WhatsApp"))
        precondition(Cleanup.quickClean("git checkout release forward slash 1 point 0 point 7", coding: true) == "git checkout release/1.0.7")
        precondition(Cleanup.quickClean("open readme dot md and my underscore var", coding: true) == "open readme.md and my_var")
        precondition(Cleanup.quickClean("check out release forward slash one.0.seven", coding: true) == "check out release/1.0.7")
        precondition(Cleanup.quickClean("one.5 apples", coding: false) == "One.5 apples", "only in coding apps")
        precondition(Cleanup.quickClean("go to the forward slash", coding: false) == "Go to the forward slash", "only in coding apps")
        precondition(Cleanup.slashes("about the release forward slash 1.0.7 tomorrow") == "about the release/1.0.7 tomorrow")
        precondition(Cleanup.slashes("about the release forward/1.0.7 tomorrow") == "about the release/1.0.7 tomorrow", "Apple's half-done slash")
        precondition(Cleanup.slashes("move forward slowly, then go to the forward slash") == "move forward slowly, then go to the forward slash", "not a slash")
        let rambling = "so the plan for tomorrow is that we meet the client at ten and then we review the deck together before lunch"
        precondition(Cleanup.tidy("Meeting at ten.", raw: rambling) == nil, "a summary is refused")
        precondition(Cleanup.tidy("Meet at ten.", raw: rambling + " scratch that meet at ten") != nil, "take-backs may shorten")
        precondition(Settings.nextWriteIn(after: nil) == .romanUrdu && Settings.nextWriteIn(after: .english) == nil, "⌥7 cycles")
        precondition(Settings.nextWriteIn(after: .auto) == .romanUrdu, "from As spoken, ⌥7 starts the cycle")
        let brief = Rewriter.systemPrompt(Action.promptEngineer, length: .same, count: 1, notes: "")
        precondition(brief.contains("Done when") && brief.contains("in English"), "Prompt Engineer writes an English brief")
        precondition(!Rewriter.systemPrompt(Action.reply, length: .same, count: 1, notes: "").contains("only rewrite"), "a reply isn't a rewrite")
        precondition(History.timeSaved(words: 400, speaking: 120) == 480, "400 words: 10 min to type, 2 spoken")
        precondition(History.timeSaved(words: 10, speaking: 60) == 0, "never negative")
        let day = { (back: Int) in Calendar.current.date(byAdding: .day, value: -back, to: Calendar.current.startOfDay(for: .now))! }
        precondition(History.streak([day(0), day(1), day(2), day(4)], today: .now) == 3)
        precondition(History.streak([day(1), day(2)], today: .now) == 2, "not yet today still counts")
        precondition(History.streak([day(3)], today: .now) == 0)
        precondition(Dictation.webSearch("my secret plan", offline: true) == nil, "Offline mode: nothing leaves the Mac")
        precondition(Dictation.webSearch("a & b", offline: false)?.absoluteString == "https://www.perplexity.ai/search?q=a%20%26%20b")
        MainActor.assumeIsolated { historyFile() }
        print("self-test passed")
    }
}

extension SelfTest {
    /// A history file that can't be read is kept, never overwritten; Clear history removes it too.
    @MainActor
    private static func historyFile() {
        let files = FileManager.default, folder = files.temporaryDirectory.appendingPathComponent("yapsmith-self-test-\(UUID())")
        defer {
            try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            try? files.removeItem(at: folder)
        }
        let url = folder.appendingPathComponent("history.json"), damaged = Data("[{\"damaged\"".utf8)
        let names = { ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() }
        let add = { (history: History) in history.add(action: "Shorten", app: "Slack", original: "one two", result: "one") }

        try! files.createDirectory(at: folder, withIntermediateDirectories: true)
        add(History(url: url))
        precondition(History(url: url).entries.count == 1 && names() == ["history.json"], "a readable history just loads")

        try! damaged.write(to: url)
        let history = History(url: url)
        add(history)
        let kept = names().first { $0.hasPrefix("history-unreadable-") }
        precondition(kept.flatMap { try? Data(contentsOf: folder.appendingPathComponent($0)) } == damaged, "the damaged file is kept as it was")
        precondition(History(url: url).entries.count == 1, "new entries are saved next to it")
        history.clear()
        precondition(names() == ["history.json"] && History(url: url).entries.isEmpty, "Clear history clears the kept file too")

        // The folder can't be written, so the file can't be moved: it must stay untouched even once saving would work.
        try! damaged.write(to: url)
        try! files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        let stuck = History(url: url)
        try! files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        add(stuck)
        precondition((try? Data(contentsOf: url)) == damaged, "a file that can't be moved isn't overwritten")
    }
}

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

if let index = CommandLine.arguments.firstIndex(of: "--snapshot"), index + 1 < CommandLine.arguments.count {
    MainActor.assumeIsolated { Snapshot.run(to: CommandLine.arguments[index + 1]) }
    exit(0)
}

/// Dev tool: `Yapsmith --transcribe <audio file> <locale> [app]` prints what dictation hears and what it would type.
if let index = CommandLine.arguments.firstIndex(of: "--transcribe"), index + 2 < CommandLine.arguments.count {
    let args = CommandLine.arguments
    Task { @MainActor in
        Settings.shared.voiceLocale = args[index + 2]
        var start = Date()
        let raw = (try? await Dictation.transcribe(file: URL(fileURLWithPath: args[index + 1]), locale: args[index + 2])) ?? "(failed)"
        print(String(format: "heard (%.1fs): ", Date().timeIntervalSince(start)) + raw)
        _ = useTestKey() // with YAPSMITH_TEST_KEY the AI cleanup runs too; the Keychain is never read here
        start = Date()
        let typed = await Cleanup.run(raw, app: index + 3 < args.count ? args[index + 3] : "Notes", fieldText: nil)
        print(String(format: "typed (%.1fs): ", Date().timeIntervalSince(start)) + typed)
        exit(0)
    }
    RunLoop.main.run()
}

/// Dev tool: `Yapsmith --test-update <dmg> <installed app>` runs the updater's swap on a copy, without relaunching.
if let index = CommandLine.arguments.firstIndex(of: "--test-update"), index + 2 < CommandLine.arguments.count {
    do {
        try Updates.replace(URL(fileURLWithPath: CommandLine.arguments[index + 2]), withAppIn: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
        print("update installed")
    } catch {
        print("update refused: \(error.localizedDescription)")
    }
    exit(0)
}

/// Dev tool: `Yapsmith --pill-test` shows each pill state and prints its size, so a broken pill is caught without dictating.
if CommandLine.arguments.contains("--pill-test") {
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        let states: [(String, () -> Void)] = [
            ("rest", { HUD.hide() }),
            ("listening", { HUD.listen(.dictate, since: .now) }),
            ("hands-free", { HUD.listen(.handsFree, since: .now) }),
            ("command", { HUD.listen(.command, since: .now) }),
            ("Writing…", { HUD.show("Writing…", .progress) }),
            ("Done · ⌘Z to undo", { HUD.show("Done · ⌘Z to undo", .done) }),
            ("copy card", { HUD.offer("Kal 6 baje milte hain, aur report bhi saath le aana.") }),
        ]
        for (name, show) in states {
            show()
            let frame = HUD.shownFrame ?? .zero
            print("\(name): \(Int(frame.width))×\(Int(frame.height)) at \(Int(frame.minX)),\(Int(frame.minY))")
            // With "Show the resting bar" off, rest is hidden on purpose.
            precondition(frame.width > 40 && frame.height > 15 || name == "rest" && !Settings.shared.showRestingBar, "pill is invisible")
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

Keychain.migrateOldInstall() // before anything reads Settings

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
