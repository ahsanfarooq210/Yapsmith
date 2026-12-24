import AVFoundation
import Foundation
import Speech

/// Checks that need the running app, started by AppDelegate.
extension AppDelegate {
    /// Dev tool: `Yapsmith.app/Contents/MacOS/Yapsmith --dictation-test [audio]` runs real dictations from the mic without fn,
    /// then quits. Alone, each is cancelled after 2 s (nothing typed, saved or sent). With an audio file, it's played
    /// through the speakers while the mic listens, and the dictation finishes normally: typed into the focused app,
    /// saved, and watched for fixes.
    static func dictationTest() async {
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
    static func tapTest() async {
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
}
