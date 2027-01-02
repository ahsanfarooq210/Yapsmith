import AppKit
import AVFoundation
import Speech

/// Hold fn to dictate, double-tap fn for hands-free, fn + ⌃ for a voice command. Speech stays on the Mac (see Recognizer).
@MainActor
final class Dictation {
    static let shared = Dictation()
    /// Held fn, double-tapped fn (keeps listening until fn again), or fn + ⌃ with text selected.
    enum Mode { case dictate, handsFree, command }
    nonisolated static let languages = [("ur-IN", "Urdu + English"), ("en-US", "English"), ("en-IN", "English (India)"), ("hi-IN", "Hindi")]

    private(set) var isActive = false
    private var mode = Mode.dictate
    private var starting: Task<Void, Never>?
    private var mic: Mic?
    private var recognizer: Recognizer?
    private var selection: Task<String?, Never>?
    private var startedAt = Date()
    private var app = ""
    private var cleanup: LiveCleanup?

    func start(_ mode: Mode) {
        guard !isActive else { return }
        isActive = true
        self.mode = mode
        starting = Task { await begin() }
    }

    /// Keeps listening with no key held: only a tap, a click or Esc ends it.
    var isHandsFree: Bool { isActive && (mode == .handsFree || Settings.shared.tapToTalk) }

    func stop() {
        let released = Date()
        Task {
            await starting?.value
            guard isActive, let recognizer, let mic, let cleanup else { return }
            HUD.show("Writing…", .progress)
            await stopAudio()
            recognizer.settled = nil // what's left is cleaned in one go
            Log.add("Stopped listening") // to "Heard" is the recognizer finishing; to "Typed" is cleanup and paste
            do {
                guard mic.heard else { throw YapsmithError(message: "No sound from \(mic.name). Pick another in Settings › Listening.") }
                let raw = try await recognizer.finish().trimmingCharacters(in: .whitespacesAndNewlines)
                let seconds = Date().timeIntervalSince(startedAt)
                let selected = await selection?.value
                // Cancelled while writing, or stopped twice (fn going down, then up): only one may type.
                guard self.recognizer === recognizer else { return }
                let (mode, app) = (self.mode, self.app)
                self.cleanup = nil // it has work left, which teardown would cancel
                teardown()
                await finish(raw, mode: mode, app: app, cleanup: cleanup, selection: selected, seconds: seconds, released: released)
            } catch {
                guard self.recognizer === recognizer else { return }
                teardown()
                HUD.show(error.localizedDescription, .error)
            }
        }
    }

    func cancel(quietly: Bool = false) {
        Task {
            await starting?.value
            guard isActive, let recognizer else { return }
            let mic = mic
            teardown() // first, so a `stop` that's still writing types nothing
            if quietly { HUD.hide() } else { HUD.show("Cancelled", .info("xmark")) }
            await mic?.stop()
            recognizer.endAudio()
            await recognizer.cancel()
        }
    }

    private func begin() async {
        guard TextBridge.isTrusted(prompt: true) else {
            teardown()
            return HUD.show("Allow Yapsmith in Privacy & Security › Accessibility", .error)
        }
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            teardown()
            return HUD.show("Allow the microphone for Yapsmith in Privacy & Security › Microphone", .error)
        }
        guard await SpeechEngine.requestAccess() else {
            teardown()
            return HUD.show("Allow Yapsmith in Privacy & Security › Speech Recognition", .error)
        }
        app = Library.appName(NSWorkspace.shared.frontmostApplication?.localizedName)
        do {
            try await startRecognizer()
        } catch {
            await stopAudio()
            teardown()
            HUD.show(error.localizedDescription, .error)
        }
    }

    private var readyFormats: [String: AVAudioFormat] = [:]

    /// The language actually listened in: the chosen one, or the closest one this Mac has.
    private(set) var listening = Settings.shared.voiceLocale
    private var resolved: [String: String] = [:] // chosen language → the one in use
    private var warned: Set<String> = []

    nonisolated static func name(_ code: String) -> String {
        languages.first { $0.0 == code }?.1 ?? (code == "mul-IN" ? "Indian languages" : Locale.current.localizedString(forIdentifier: code) ?? code)
    }

    /// Languages to try, the chosen one first. Apple's list differs by Mac and macOS version: asking for one it lacks
    /// fails with "unable to reserve unsupported locale", and a model can fail to download ("asset unavailable").
    nonisolated static func fallbacks(for code: String) -> [String] {
        let indic = ["ur-IN", "hi-IN", "mul-IN"]
        return ([code] + (indic.contains(code) ? indic : []) + ["en-IN", "en-US"]).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    /// The languages from `languages` this Mac offers, for Settings.
    static func offeredLanguages() async -> Set<String> {
        var offered: Set<String> = []
        for (code, _) in languages where await SpeechEngine.locale(for: code) != nil { offered.insert(code) }
        return offered
    }

    /// Installs the language model if needed and caches its audio format, so an fn press starts recording at once.
    /// Falls back along `fallbacks` when this Mac doesn't offer the chosen language or can't download it.
    @discardableResult
    func prepare() async throws -> AVAudioFormat {
        let chosen = Settings.shared.voiceLocale
        if let code = resolved[chosen], let format = readyFormats[code] {
            listening = code
            return format
        }
        var failure: Error?
        for code in Self.fallbacks(for: chosen) + SpeechEngine.otherEnglish {
            guard let locale = await SpeechEngine.locale(for: code) else {
                Log.add("No \(code) speech model on this Mac")
                continue
            }
            do {
                let format = try await install(locale, code: code)
                resolved[chosen] = code
                listening = code
                if code != chosen, warned.insert(chosen).inserted {
                    Log.add("Listening in \(code) instead of \(chosen)")
                    HUD.show("\(Self.name(chosen)) isn't available on this Mac. Using \(Self.name(code)).", .error)
                }
                return format
            } catch {
                failure = error
                Log.add("The \(code) speech model couldn't be installed: \(error.localizedDescription)")
            }
        }
        if SpeechEngine.isOld { throw SpeechEngine.needsDictation }
        HUD.show("Couldn't get a speech model. Check your internet connection and try again.", .error)
        throw failure ?? YapsmithError(message: "Speech recognition isn't available on this Mac.")
    }

    private func install(_ locale: Locale, code: String) async throws -> AVAudioFormat {
        if let format = readyFormats[code] { return format }
        guard #available(macOS 26, *), !SpeechEngine.isOld else { // macOS downloads the older engine's models itself
            let format = SFSpeechAudioBufferRecognitionRequest().nativeAudioFormat
            readyFormats[code] = format
            return format
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        // nil when the model for this language is already on the Mac.
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            HUD.show("Downloading the \(Self.name(code)) speech model, one time…", .progress)
            Log.add("Downloading speech model: \(code)")
            try await request.downloadAndInstall()
            // A progress pill stays up until replaced; at launch nothing else would replace it.
            HUD.show("\(Self.name(code)) speech model is ready", .done)
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw YapsmithError(message: "Speech recognition isn't available on this Mac.")
        }
        readyFormats[code] = format
        // Loads the model now and keeps it, so the first dictation doesn't wait for it.
        Task { try? await SpeechAnalyzer(modules: [transcriber], options: AnalyzerRecognizer.options).prepareToAnalyze(in: format) }
        return format
    }

    private func startRecognizer() async throws {
        let live = mode != .command && Cleanup.usesCloud
        if live { Rewriter.connect() }
        let format = try await prepare()
        let recognizer = try SpeechEngine.make(locale: Locale(identifier: listening))
        startedAt = Date()
        let outcome = Library.shared.outcome(in: app)
        Meter.shared.reset()
        HUD.listen(mode, since: startedAt, app: app, how: AppStyle.summary(outcome.tone, outcome.script))
        // Mic first: audio waits in the recognizer while it starts, so the first words aren't cut off.
        self.recognizer = recognizer
        try await openMic(format, into: recognizer)
        Log.add("Listening: \(mode), \(listening), in \(app), with \(mic?.name ?? "?")")
        if mode == .command { selection = Task { await TextBridge.copySelection() } }
        FocusedField.wakeAccessibility() // now, so Electron apps have their text boxes ready when fn is released
        let fieldText = FocusedField.textBeforeCursor()
        let cleanup = LiveCleanup(app: app, fieldText: fieldText)
        self.cleanup = cleanup
        if live { recognizer.settled = cleanup.hear }
        let words = Library.shared.words + Self.contextWords(name: Settings.shared.name, fieldText: fieldText)
        try await recognizer.start(locale: Locale(identifier: listening), words: words)
        Log.add("Recognizer ready")
    }

    private func openMic(_ format: AVAudioFormat, into recognizer: Recognizer) async throws {
        // Unplugged while listening: carry on with the next mic. If there's none, finish with what was heard.
        let mic = try Mic(format: format, boost: Settings.shared.boostQuietVoice, hear: recognizer.hear) { [weak self] in
            Task {
                guard let self, self.isActive, self.recognizer === recognizer else { return }
                Log.add("The microphone went away while listening")
                await self.mic?.stop()
                guard self.mic?.heard == true else { return self.stop() } // or a mic that always fails would be reopened forever
                do { try await self.openMic(format, into: recognizer) } catch { self.stop() }
            }
        }
        mic.heard = self.mic?.heard ?? false // what the last one heard still counts
        await mic.start()
        // Stopped or cancelled while it opened: nothing else would ever close it.
        guard isActive, self.recognizer === recognizer else { return await mic.stop() }
        self.mic = mic
    }

    /// Same recognizer as live dictation, fed from a file; used by `--voice-test`.
    nonisolated static func transcribe(file url: URL, locale code: String) async throws -> String {
        guard #available(macOS 26, *), !SpeechEngine.isOld else { return try await OldRecognizer.transcribe(file: url, locale: code) }
        let transcriber = SpeechTranscriber(locale: Locale(identifier: code), preset: .transcription)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let collect = Task {
            var text = ""
            for try await result in transcriber.results { text += String(result.text.characters) }
            return text
        }
        if let end = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: url)) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collect.value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Names and terms already in the text box (capitalized, or with digits) plus the user's name, so the Mac's
    /// recognizer leans toward them too.
    nonisolated static func contextWords(name: String, fieldText: String?) -> [String] {
        let field = (fieldText ?? "").components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && ($0.first?.isUppercase == true || $0.contains(where: \.isNumber)) }
        var seen = Set<String>()
        return (name.split(separator: " ").map(String.init) + field).filter { seen.insert($0).inserted }.prefix(30).map { $0 }
    }

    private func finish(_ raw: String, mode: Mode, app: String, cleanup: LiveCleanup, selection: String?, seconds: Double, released: Date) async {
        Log.add(String(format: "Heard (%.1fs): %@", seconds, raw))
        guard !raw.isEmpty else { return HUD.show("Didn’t catch that. Try again.", .error) }
        switch mode {
        case .dictate, .handsFree:
            let text = await cleanup.finish(raw)
            Log.add(String(format: "Ready %.2fs after you stopped", Date().timeIntervalSince(released)))
            guard FocusedField.canType else {
                Log.add("No text box focused: offered to copy")
                History.shared.add(action: "Dictation", app: app, original: raw, result: text, kind: "voice", seconds: seconds)
                Library.shared.notes.insert(Note(text: text, app: app), at: 0)
                return HUD.offer(text)
            }
            await TextBridge.paste(text)
            Log.add("Typed: \(text)")
            History.shared.add(action: "Dictation", app: app, original: raw, result: text, kind: "voice", seconds: seconds)
            let saved = History.timeSaved(words: raw.split(whereSeparator: \.isWhitespace).count, speaking: seconds)
            HUD.show(saved < 1 ? "Done" : "+\(History.short(saved)) saved", .done, badge: "⌘Z")
            Task { await DictionaryLearning.watch(pasted: text, app: app) }
        case .command:
            if let selection, !selection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                HUD.hide()
                Palette.shared.openVoiceCommand(raw, on: selection, app: app)
            } else {
                // Nothing selected: treat it as a question, like Wispr's Command Mode.
                guard let link = Self.webSearch(raw, offline: Settings.shared.offlineMode) else {
                    return HUD.show("Offline mode is on: select text for a voice command", .error)
                }
                NSWorkspace.shared.open(link)
                HUD.show("Asked Perplexity", .info("magnifyingglass"))
            }
        }
    }

    /// Where a spoken question goes; nil in Offline mode, which promises that nothing leaves the Mac.
    nonisolated static func webSearch(_ question: String, offline: Bool) -> URL? {
        guard !offline else { return nil }
        var url = URLComponents(string: "https://www.perplexity.ai/search")!
        url.queryItems = [URLQueryItem(name: "q", value: question)]
        return url.url
    }

    private func stopAudio() async {
        await mic?.stop()
        recognizer?.endAudio()
    }

    private func teardown() {
        if let mic { Task { await mic.stop() } } // one reopened while the text was being finished is still on
        mic = nil
        recognizer = nil
        selection = nil
        cleanup?.cancel()
        cleanup = nil
        isActive = false
    }
}
