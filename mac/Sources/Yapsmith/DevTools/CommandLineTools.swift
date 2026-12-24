import AppKit

/// Dev tools: each runs instead of the app and exits. Without one of these flags, the app starts normally.
enum CommandLineTools {
    static func runIfAsked() {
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
    }
}
