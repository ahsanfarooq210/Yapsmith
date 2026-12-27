import AVFoundation
import Foundation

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

    /// Dev tool: `Yapsmith --mic-test [audio file]` listens for 6 s with the picked mic, the recognizer and the pill, and
    /// prints the waveform, what was heard and how long each part took. With a file, its sound is heard instead of the
    /// mic's. Needs only the Microphone permission, and types nothing.
    static func micTest(_ audio: String?) async throws {
        let format = try await Dictation.shared.prepare(), locale = Locale(identifier: Dictation.shared.listening)
        try await Task.sleep(for: .seconds(2)) // what the app has between launch and the first dictation
        var clock = Date()
        let lap = { (what: String) in print(String(format: "%@: %.2fs", what, Date().timeIntervalSince(clock))); clock = Date() }
        let recognizer = try SpeechEngine.make(locale: locale)
        let hear: @Sendable (AVAudioPCMBuffer) -> Void = if audio == nil { recognizer.hear } else { { _ in } }
        let mic = try Mic(format: format, boost: true, hear: hear) { print("mic lost") }
        Meter.shared.reset()
        HUD.listen(.handsFree, since: .now, app: "Notes", how: "As spoken")
        await mic.start()
        lap("\(mic.name) open")
        try await recognizer.start(locale: locale, words: [])
        lap("recognizer ready")
        var bars: [Float] = []
        if let audio {
            try await play(audio, into: recognizer, format: format)
        } else {
            for _ in 0..<30 {
                try await Task.sleep(for: .milliseconds(200))
                bars.append(Meter.shared.levels[0])
            }
            print("bars: " + bars.map { String(format: "%.1f", $0) }.joined(separator: " "))
        }
        clock = Date()
        await mic.stop()
        recognizer.endAudio()
        let text = try await recognizer.finish()
        lap("mic gave sound: \(mic.heard), text after stopping")
        print("heard: \(text)")
    }

    /// As fast as a mic, in pieces of the same size.
    private static func play(_ audio: String, into recognizer: Recognizer, format: AVAudioFormat) async throws {
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: audio), commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        var next = ContinuousClock.now
        while file.framePosition < file.length, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 165) {
            try file.read(into: buffer)
            recognizer.hear(buffer)
            next += .seconds(165 / format.sampleRate)
            try await Task.sleep(until: next)
        }
    }

    /// Dev tool: `Yapsmith --speed-test <16 kHz audio file> <locale>` dictates a file at speaking speed and prints how long the
    /// text takes after the last word, then how long cleaning it all up at once takes. Uses YAPSMITH_TEST_KEY like `--voice-test`.
    static func speedTest(_ audio: String, locale code: String) async throws {
        if !useTestKey() { print("No YAPSMITH_TEST_KEY: nothing is sent to an AI") }
        Settings.shared.voiceLocale = code
        let format = try await Dictation.shared.prepare(), locale = Locale(identifier: Dictation.shared.listening)
        let recognizer = try SpeechEngine.make(locale: locale), cleanup = LiveCleanup(app: "Notes", fieldText: nil)
        if Cleanup.usesCloud {
            Rewriter.connect()
            recognizer.settled = cleanup.hear
        }
        try await recognizer.start(locale: locale, words: [])
        try await play(audio, into: recognizer, format: format)
        var clock = Date()
        let lap = { (what: String) in print(String(format: "%@: %.2fs", what, Date().timeIntervalSince(clock))); clock = Date() }
        recognizer.settled = nil
        recognizer.endAudio()
        let raw = try await recognizer.finish().trimmingCharacters(in: .whitespacesAndNewlines)
        lap("speech finished")
        let text = await cleanup.finish(raw)
        lap("cleaned up")
        print("heard: \(raw)\ntyped: \(text)")
        clock = Date()
        let whole = await Cleanup.run(raw, app: "Notes", fieldText: nil)
        lap("all at once instead")
        print("typed: \(whole)")
    }
}
