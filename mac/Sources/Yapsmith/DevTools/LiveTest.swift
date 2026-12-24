import AppKit

/// Tests read the key from the environment (YAPSMITH_TEST_KEY, optional YAPSMITH_TEST_PROVIDER / YAPSMITH_TEST_MODEL)
/// and never touch the user's Keychain.
@MainActor
func useTestKey() -> Bool {
    Keychain.disabled = true
    let env = ProcessInfo.processInfo.environment
    Settings.shared.provider = Provider(rawValue: env["YAPSMITH_TEST_PROVIDER"] ?? "") ?? .openRouter
    Settings.shared.apiKey = env["YAPSMITH_TEST_KEY"] ?? ""
    Settings.shared.model = env["YAPSMITH_TEST_MODEL"] ?? ""
    return Settings.shared.hasKey
}

/// `Yapsmith --live-test`: runs every rewrite feature that works without clicks against the real AI provider.
@MainActor
enum LiveTest {
    private static var passed = 0, failed = 0

    private static func check(_ name: String, _ ok: Bool, _ note: String) {
        if ok { passed += 1 } else { failed += 1 }
        print("\(ok ? "PASS" : "FAIL")  \(name) — \(note)")
    }

    private static func clip(_ text: String) -> String {
        "“\(text.replacingOccurrences(of: "\n", with: " ").prefix(90))”"
    }

    static func run() async {
        let english = "hey so i wanted to tell u that the deploy is gonna be late cuz the api tests are failing, will update u by evening"
        let roman = "bhai kal ki meeting cancel kr do mujhe bilkul time nahi hai, next week rakh lo"
        let settings = Settings.shared
        guard useTestKey() else { return print("Set YAPSMITH_TEST_KEY to run the live test.") }
        settings.toneNotes = ""

        print("== Rewrites with \(settings.provider.name) · \(settings.activeModel) ==")

        // YAPSMITH_TEST_SKIP_ACTIONS=1 skips these 15 calls, which can use up a free per-minute limit before the later checks.
        let skipActions = ProcessInfo.processInfo.environment["YAPSMITH_TEST_SKIP_ACTIONS"] != nil
        for action in skipActions ? [] : Action.rewrite + Action.tones + Action.languages {
            let input = action.id == "to-english" ? roman : english
            let start = Date()
            do {
                let v = try await Rewriter.run(action, text: input, count: 3)
                let first = v[0]
                var ok = first != input
                switch action.id {
                case "shorten": ok = ok && first.count < input.count
                case "expand": ok = ok && first.count > input.count
                case "bullets": ok = ok && ["•", "- ", "* ", "1."].contains { first.contains($0) }
                case "to-urdu": ok = ok && first.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
                case "to-english": ok = ok && !["nahi", "kal ki", "rakh lo"].contains { first.lowercased().contains($0) }
                default: break
                }
                let time = String(format: "%.1fs", Date().timeIntervalSince(start))
                check(action.title, ok && v.count == 3, "\(v.count) versions, \(time) · \(clip(first))")
            } catch {
                check(action.title, false, error.localizedDescription)
            }
        }

        print("\n== Palette options ==")
        do {
            let shorter = try await Rewriter.run(Action.rewrite[0], text: english, length: .shorter, count: 1)[0]
            let longer = try await Rewriter.run(Action.rewrite[0], text: english, length: .longer, count: 1)[0]
            check("Length: shorter vs longer", shorter.count < longer.count, "\(shorter.count) vs \(longer.count) characters")
        } catch { check("Length: shorter vs longer", false, error.localizedDescription) }

        do {
            let quick = try await Rewriter.run(Action.rewrite[1], text: english, count: 1)
            check("Quick mode (⌥3/⌥4/⌥5) returns one version", quick.count == 1, clip(quick[0]))
        } catch { check("Quick mode", false, error.localizedDescription) }

        do {
            let custom = try await Rewriter.run(.custom("Make it sound confident but polite."), text: english, count: 1)[0]
            check("Custom instruction box", custom != english, clip(custom))
        } catch { check("Custom instruction box", false, error.localizedDescription) }

        do {
            let refined = try await Rewriter.run(.custom("\(Action.rewrite[2].instruction) Also: mention that I'll send the test report first."),
                                                 text: english, count: 1)[0]
            check("Refine box keeps the action and adds the extra ask", refined.lowercased().contains("report"), clip(refined))
        } catch { check("Refine box", false, error.localizedDescription) }

        do {
            let kept = try await Rewriter.run(Action.rewrite[0], text: roman, count: 1)[0].lowercased()
            let romanWords = ["hai", "nahi", "kal", "mujhe", "kr", "kar", "do", "lo", "hafte", "week"]
            check("Rephrase keeps Roman Urdu as Roman Urdu", romanWords.filter { kept.contains($0) }.count >= 2, clip(kept))
        } catch { check("Rephrase keeps Roman Urdu", false, error.localizedDescription) }

        settings.toneNotes = "Always end the message with the word Cheers."
        do {
            let styled = try await Rewriter.run(Action.rewrite[0], text: english, count: 1)[0]
            check("Tone notes are followed", styled.lowercased().contains("cheers"), clip(styled))
        } catch { check("Tone notes are followed", false, error.localizedDescription) }
        settings.toneNotes = ""

        print("\n== Errors the user can hit ==")
        let (realProvider, realKey) = (settings.provider, settings.apiKey)
        do {
            let found = try await Rewriter.models(realProvider, key: realKey)
            check("Model list loads for the key", !found.isEmpty, "\(found.count) models, best: \(found.first ?? "-")")
        } catch { check("Model list loads for the key", false, error.localizedDescription) }

        settings.apiKey = ""
        do {
            _ = try await Rewriter.run(Action.rewrite[0], text: english, count: 1)
            check("No key gives a clear message", false, "no error")
        } catch { check("No key gives a clear message", error.localizedDescription.contains("Add a free AI key"), error.localizedDescription) }

        settings.apiKey = "wrong-key-123"
        do {
            _ = try await Rewriter.run(Action.rewrite[0], text: english, count: 1)
            check("Wrong key gives a clear message", false, "no error")
        } catch { check("Wrong key gives a clear message", error.localizedDescription.contains("didn't accept"), error.localizedDescription) }

        settings.provider = .custom
        settings.customURL = "http://localhost:1/v1"
        settings.apiKey = "anything"
        do {
            _ = try await Rewriter.run(Action.rewrite[0], text: english, count: 1)
            check("Unreachable service gives a clear message", false, "no error")
        } catch { check("Unreachable service gives a clear message", error.localizedDescription.contains("Can't reach"), error.localizedDescription) }
        settings.provider = realProvider
        settings.apiKey = realKey



        print("\n== Local pieces ==")
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("yapsmith-history-test-\(UUID()).json")
        let history = History(url: file)
        history.add(action: "Shorten", app: "Slack", original: "one two three", result: "one two")
        history.add(action: "Formalize", app: "Mail", original: "four five", result: "Four, five.")
        history.add(action: "Shorten", app: "Slack", original: "six", result: "6")
        check("History stats", history.today == 3 && history.thisWeek == 3 && history.words == 6 && history.topAction == "Shorten",
              "today \(history.today), week \(history.thisWeek), words \(history.words), top \(history.topAction ?? "-")")
        check("History is saved to disk", History(url: file).entries.count == 3, "reloaded \(History(url: file).entries.count) entries")
        history.clear()
        check("Clear history", History(url: file).entries.isEmpty, "empty after clear")
        try? FileManager.default.removeItem(at: file)

        let board = NSPasteboard(name: .init("yapsmith-test-\(UUID())"))
        board.clearContents()
        let item = NSPasteboardItem()
        item.setString("user's clipboard", forType: .string)
        item.setString("<b>rich</b>", forType: .html)
        board.writeObjects([item])
        let saved = TextBridge.snapshot(board)
        board.clearContents()
        board.setString("temporary rewrite", forType: .string)
        TextBridge.restore(board, saved)
        check("Clipboard is restored after copy/paste", board.string(forType: .string) == "user's clipboard" && board.string(forType: .html) == "<b>rich</b>",
              "plain and rich text both came back")
        board.releaseGlobally()

        do {
            let spoken = "yaar login page pe ek bug hai, jab password ghalat ho to koi error nahi aata. isay theek karo aur test bhi likho"
            let brief = try await Rewriter.run(Action.promptEngineer, text: spoken, count: 1)[0]
            let english = !brief.lowercased().contains("yaar") && !brief.lowercased().contains("ghalat")
            check("Prompt Engineer: Roman Urdu in, English brief out", english && brief.lowercased().contains("password") && brief.contains("Done when"), brief)
            let reply = try await Rewriter.run(Action.reply, text: "Kal meeting 5 baje hai, aa jaoge?", count: 1)[0]
            check("Reply keeps the message's language", reply.unicodeScalars.allSatisfy(\.isASCII) && !reply.isEmpty, reply)
        } catch { check("Prompt Engineer and Reply", false, error.localizedDescription) }

        print("\n\(passed) passed, \(failed) failed")
    }
}
