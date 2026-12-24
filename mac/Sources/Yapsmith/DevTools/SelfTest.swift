import AppKit
import Carbon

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
