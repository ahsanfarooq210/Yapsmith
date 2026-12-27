import AppKit

/// `Yapsmith --voice-test`: speaks test phrases with macOS voices into files, then runs them through the same
/// recognizer and cleanup that live dictation uses.
@MainActor
enum VoiceTest {
    private static var passed = 0, failed = 0

    private static func check(_ name: String, _ ok: Bool, _ note: String) {
        if ok { passed += 1 } else { failed += 1 }
        print("\(ok ? "PASS" : "FAIL")  \(name) — \(note.replacingOccurrences(of: "\n", with: " ⏎ "))")
    }

    private static func items(_ text: String) -> Int {
        text.components(separatedBy: "\n").filter { $0.range(of: Cleanup.listItem, options: .regularExpression) != nil }.count
    }

    private static func speak(_ text: String, voice: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("yapsmith-\(UUID()).aiff")
        let say = Process()
        say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        say.arguments = ["-v", voice, "-o", url.path, text]
        try say.run()
        say.waitUntilExit()
        return url
    }

    static func run() async {
        if !useTestKey() { print("No YAPSMITH_TEST_KEY: AI cleanup steps fall back to the free on-device paths.") }
        Settings.shared.cleanUpVoice = true
        print("Microphones: \(Microphones.all().map(\.localizedName))")

        print("\n== English dictation (Samantha voice, en-US, cleaned on this Mac) ==")
        Settings.shared.voiceLocale = "en-US"
        do {
            let audio = try speak("um so the standup is at 2 pm, actually 3 pm. new line. we need to first update the deck, second email Ahmed, and third book the room", voice: "Samantha")
            let raw = try await Dictation.transcribe(file: audio, locale: "en-US")
            check("Speech to text (English)", raw.lowercased().contains("standup") || raw.lowercased().contains("stand up"), raw)
            let start = Date()
            let cleaned = await Cleanup.run(raw, app: "Slack", fieldText: nil)
            let time = String(format: "%.1fs", Date().timeIntervalSince(start))
            let lower = cleaned.lowercased()
            check("Correction kept only the new time", lower.contains("3") && !lower.contains("2 pm") && !lower.contains("2pm"), cleaned)
            check("Filler words removed", !lower.hasPrefix("um") && !lower.contains(" um "), "")
            check("Spoken list became a list", items(cleaned) >= 3, "\(time) · \(cleaned)")
        } catch { check("English dictation", false, error.localizedDescription) }

        do {
            let audio = try speak("you can book a slot here my calendar", voice: "Samantha")
            let raw = try await Dictation.transcribe(file: audio, locale: "en-US")
            let text = await Cleanup.withSnippets(raw, [Snippet(trigger: "my calendar", text: "cal.com/sam")]) {
                await Cleanup.run($0, app: "Mail", fieldText: nil)
            }
            check("Snippet expands after dictation", text.contains("cal.com/sam"), text)
        } catch { check("Snippet after dictation", false, error.localizedDescription) }

        do {
            let audio = try speak("Lets ship the API fix today", voice: "Rishi")
            let raw = try await Dictation.transcribe(file: audio, locale: "en-IN")
            check("Speech to text (English, India accent)", raw.lowercased().contains("ship"), raw)
        } catch { check("English (India)", false, error.localizedDescription) }

        print("\n== Urdu / Hindi dictation (Lekha voice; first run downloads Apple's model) ==")
        let hindustani = "कल की मीटिंग कैंसल कर दो, मुझे बिल्कुल टाइम नहीं है"
        for code in ["ur-IN", "hi-IN"] {
            do {
                let start = Date()
                let audio = try speak(hindustani, voice: "Lekha")
                let raw = try await Dictation.transcribe(file: audio, locale: code)
                let time = String(format: "%.0fs incl. any model download", Date().timeIntervalSince(start))
                check("Speech to text (\(code))", !raw.isEmpty, "\(time) · \(raw)")
                guard !raw.isEmpty else { continue }
                Settings.shared.voiceLocale = code
                let roman = await Cleanup.run(raw, app: "WhatsApp", fieldText: nil) // style: casual, Roman Urdu
                let latin = roman.unicodeScalars.filter { CharacterSet.letters.contains($0) }.allSatisfy { $0.isASCII }
                check("WhatsApp style turns \(code) into Roman Urdu", latin && roman != raw, roman)
            } catch { check("Speech to text (\(code))", false, error.localizedDescription) }
        }
        Settings.shared.voiceLocale = "en-US"

        print("\n== Cleanup of plain-sounding speech (every dictation goes through the AI when there's a key) ==")
        let takeBacks: [(String, String, (String) -> Bool)] = [
            ("Stutter removed", "I am looking, sorry, it's it's still loading", { !$0.lowercased().contains("it's it's") }),
            ("nahi nahi keeps the correction and the sentence", "parson 4 baje call karte hain nahi nahi 5 baje",
             { $0.contains("5") && !$0.contains("4") && $0.lowercased().contains("call") }),
            ("scratch that drops the first try", "send it to Ali scratch that send it to Sara", { $0.contains("Sara") && !$0.contains("Ali") }),
            ("never mind drops the first try", "let's meet on Monday never mind let's meet on Tuesday", { $0.contains("Tuesday") && !$0.contains("Monday") }),
        ]
        for (name, raw, ok) in takeBacks {
            let start = Date()
            let cleaned = await Cleanup.run(raw, app: "Slack", fieldText: nil)
            check(name, ok(cleaned), String(format: "%.1fs · %@", Date().timeIntervalSince(start), cleaned))
        }

        print("\n== Layout nobody asked for out loud ==")
        let layouts: [(String, String, (String) -> Bool)] = [
            ("Points become bullets", "before the trip we still have a lot to do someone has to book the hotel Omar needs to renew his passport and we haven't told the school yet",
             { items($0) == 3 && $0.contains("- ") }),
            ("Steps become numbers", "to set it up first download the app then open the settings and paste your key and finally restart it", { $0.contains("1. ") && items($0) >= 3 }),
            ("Topics become paragraphs", "the release went out yesterday and nobody has reported a problem so far so I think we can close that ticket. about the hiring we spoke to two people this week and both were good and I would like to invite Sara for a second round",
             { $0.contains("\n\n") && items($0) == 0 }),
            ("A short message stays plain", "hey can you bring the charger the blue folder and my jacket when you come", { !$0.contains("\n") }),
            ("One thought stays plain", "I think the new design looks much better than the old one and we should ship it this week", { !$0.contains("\n") }),
        ]
        for (name, raw, ok) in layouts {
            let cleaned = await Cleanup.run(raw, app: "Notes", fieldText: nil)
            check(name, ok(cleaned), cleaned)
        }

        print("\n== Coding apps and cleanup levels ==")
        let branch = await Cleanup.run("checkout release forward slash one point zero point seven", app: "Cursor", fieldText: nil)
        check("Coding app writes release/1.0.7", branch.contains("release/1.0.7"), branch)
        let rambling = "so basically the plan for tomorrow is that we meet the client at ten and then we go over the deck together before lunch"
        for level in CleanupLevel.allCases {
            Settings.shared.cleanupLevel = level
            let cleaned = await Cleanup.run(rambling, app: "Notes", fieldText: nil)
            check("\(level.rawValue) keeps every point", ["client", "ten", "deck", "lunch"].allSatisfy(cleaned.lowercased().contains), cleaned)
        }
        Settings.shared.cleanupLevel = .balanced

        print("\n\(passed) passed, \(failed) failed")
    }
}
