import AppKit
import AVFoundation
import ObjCCatch
import Speech

/// Hold fn to dictate, double-tap fn for hands-free, fn + ⌃ for a voice command. Speech stays on the Mac (SpeechAnalyzer).
@MainActor
final class Dictation {
    static let shared = Dictation()
    /// Held fn, double-tapped fn (keeps listening until fn again), or fn + ⌃ with text selected.
    enum Mode { case dictate, handsFree, command }
    nonisolated static let languages = [("ur-IN", "Urdu + English"), ("en-US", "English"), ("en-IN", "English (India)"), ("hi-IN", "Hindi")]

    private(set) var isActive = false
    private var mode = Mode.dictate
    private var starting: Task<Void, Never>?
    private var engine: AVAudioEngine?
    private var analyzer: SpeechAnalyzer?
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var transcript: Task<String, Error>?
    private var selection: Task<String?, Never>?
    private var startedAt = Date()
    private var app = ""
    private var fieldText: String?

    func start(_ mode: Mode) {
        guard !isActive else { return }
        isActive = true
        self.mode = mode
        starting = Task { await begin() }
    }

    func stop() {
        Task {
            await starting?.value
            guard isActive, let analyzer else { return }
            stopAudio()
            Log.add("Stopped listening") // to "Heard" is the recognizer finishing; to "Typed" is cleanup and paste
            HUD.show("Writing…", .progress)
            do {
                try await analyzer.finalizeAndFinishThroughEndOfInput()
                let raw = (try await transcript?.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let seconds = Date().timeIntervalSince(startedAt)
                let selected = await selection?.value
                let (mode, app, fieldText) = (self.mode, self.app, self.fieldText)
                teardown()
                await finish(raw, mode: mode, app: app, fieldText: fieldText, selection: selected, seconds: seconds)
            } catch {
                teardown()
                HUD.show(error.localizedDescription, .error)
            }
        }
    }

    func cancel(quietly: Bool = false) {
        Task {
            await starting?.value
            guard isActive else { return }
            stopAudio()
            await analyzer?.cancelAndFinishNow()
            teardown()
            if quietly { HUD.hide() } else { HUD.show("Cancelled", .info("xmark")) }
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
        app = Library.appName(NSWorkspace.shared.frontmostApplication?.localizedName)
        FocusedField.wakeAccessibility() // now, so Electron apps have their text boxes ready when fn is released
        fieldText = FocusedField.textBeforeCursor()
        if mode == .command { selection = Task { await TextBridge.copySelection() } }
        do {
            try await startRecognizer()
            startedAt = Date()
            Log.add("Listening: \(mode), \(listening), in \(app)")
            let outcome = Library.shared.outcome(in: app)
            HUD.listen(mode, since: startedAt, app: app, how: AppStyle.summary(outcome.tone, outcome.script))
        } catch {
            stopAudio()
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
        languages.first { $0.0 == code }?.1 ?? (code == "mul-IN" ? "Indian languages" : code)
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
        for (code, _) in languages where await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: code)) != nil { offered.insert(code) }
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
        for code in Self.fallbacks(for: chosen) {
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: code)) else {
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
        HUD.show("Couldn't get a speech model. Check your internet connection and try again.", .error)
        throw failure ?? YapsmithError(message: "Speech recognition isn't available on this Mac.")
    }

    private func install(_ locale: Locale, code: String) async throws -> AVAudioFormat {
        if let format = readyFormats[code] { return format }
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
        return format
    }

    private func startRecognizer() async throws {
        let format = try await prepare()
        // Mic first: audio waits in the stream while the analyzer starts, so the first words aren't cut off.
        let (stream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        let engine = AVAudioEngine()
        let mic = Settings.shared.micID != 0 ? Settings.shared.micID : Microphones.automatic() ?? 0
        if Settings.shared.micID == 0, mic != 0 { Log.add("Bluetooth mic is the default; listening with the Mac's built-in mic") }
        // A picked mic that's gone (AirPods put away) must not be set: the input is left with no device, so no audio
        // arrives and the dictation never finishes.
        if mic != 0, Microphones.all().contains(where: { $0.id == mic }) {
            do { try engine.inputNode.auAudioUnit.setDeviceID(AUAudioObjectID(mic)) } catch {
                Log.add("Couldn't switch to the microphone picked in Settings: \(error.localizedDescription)")
            }
        } else if mic != 0 {
            Log.add("The microphone picked in Settings (\(mic)) isn't connected; using the default")
        }
        do {
            try Self.tap(engine, to: format, boost: Settings.shared.boostQuietVoice, into: continuation)
        } catch let error as TapError {
            // Bluetooth mics like AirPods switch format as they open; by now the switch is usually done.
            Log.add("Microphone tap failed, trying again: \(error.reason)")
            try await Task.sleep(for: .milliseconds(300))
            try Self.tap(engine, to: format, boost: Settings.shared.boostQuietVoice, into: continuation)
        }
        engine.prepare()
        try engine.start()
        self.engine = engine
        self.input = continuation
        // A mic switching under the engine (AirPods going into call mode, a headset plugged in) stops it silently, so
        // no more audio would arrive. Tap the new mic and carry on; if that fails, finish with what was heard.
        deviceChange = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.resume(engine, format: format) }
        }

        let transcriber = SpeechTranscriber(locale: Locale(identifier: listening), preset: .transcription)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let words = Library.shared.words + Self.contextWords(name: Settings.shared.name, fieldText: fieldText)
        if !words.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = words
            try await analyzer.setContext(context)
        }
        transcript = Task {
            var text = ""
            for try await result in transcriber.results { text += String(result.text.characters) }
            return text
        }
        try await analyzer.start(inputSequence: stream)
        self.analyzer = analyzer
    }

    /// Same recognizer as live dictation, fed from a file; used by `--voice-test`.
    nonisolated static func transcribe(file url: URL, locale code: String) async throws -> String {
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

    /// The microphone refused the tap, usually because it changed format just then.
    struct TapError: LocalizedError {
        let reason: String
        var errorDescription: String? { "The microphone changed. Try again." }
    }

    /// Runs on the audio thread, so it must not touch main-actor state.
    nonisolated static func tap(_ engine: AVAudioEngine, to format: AVAudioFormat, boost: Bool,
                                        into continuation: AsyncStream<AnalyzerInput>.Continuation) throws {
        let inputFormat = engine.inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, let converter = AVAudioConverter(from: inputFormat, to: format) else {
            throw YapsmithError(message: "No microphone found. Pick one in Settings › Listening.")
        }
        let block: AVAudioNodeTapBlock = { buffer, _ in
            if boost, let channels = buffer.floatChannelData {
                // Whisper mode: lift quiet speech so the recognizer hears it.
                for channel in 0..<Int(buffer.format.channelCount) {
                    for frame in 0..<Int(buffer.frameLength) { channels[channel][frame] = max(-1, min(1, channels[channel][frame] * 2.5)) }
                }
            }
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * format.sampleRate / inputFormat.sampleRate) + 1
            guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
            var consumed = false
            var error: NSError?
            converter.convert(to: output, error: &error) { _, status in
                if consumed { status.pointee = .noDataNow; return nil }
                consumed = true
                status.pointee = .haveData
                return buffer
            }
            if error == nil, output.frameLength > 0 { continuation.yield(AnalyzerInput(buffer: output)) }
            if let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 {
                let count = Int(buffer.frameLength)
                var sum: Float = 0
                for frame in 0..<count { sum += samples[frame] * samples[frame] }
                let level = (sum / Float(count)).squareRoot()
                Task { @MainActor in Meter.shared.level = level }
            }
        }
        // AVAudioEngine raises an Objective-C exception, not a Swift error, when the mic changes format under it.
        if let failure = YapsmithCatch({ engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: inputFormat, block: block) }) {
            throw TapError(reason: failure.localizedDescription)
        }
    }

    /// Names and terms already in the text box (capitalized, or with digits) plus the user's name, so the Mac's
    /// recognizer leans toward them too.
    nonisolated static func contextWords(name: String, fieldText: String?) -> [String] {
        let field = (fieldText ?? "").components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && ($0.first?.isUppercase == true || $0.contains(where: \.isNumber)) }
        var seen = Set<String>()
        return (name.split(separator: " ").map(String.init) + field).filter { seen.insert($0).inserted }.prefix(30).map { $0 }
    }

    private func finish(_ raw: String, mode: Mode, app: String, fieldText: String?, selection: String?, seconds: Double) async {
        Log.add(String(format: "Heard (%.1fs): %@", seconds, raw))
        guard !raw.isEmpty else { return HUD.show("Didn’t catch that. Try again.", .error) }
        switch mode {
        case .dictate, .handsFree:
            let text = await Cleanup.withSnippets(raw, Library.shared.snippets) { await Cleanup.run($0, app: app, fieldText: fieldText) }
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

    private var deviceChange: NSObjectProtocol?

    private func resume(_ engine: AVAudioEngine, format: AVAudioFormat) {
        guard isActive, self.engine === engine, let input else { return }
        engine.inputNode.removeTap(onBus: 0)
        do {
            try Self.tap(engine, to: format, boost: Settings.shared.boostQuietVoice, into: input)
            engine.prepare()
            try engine.start()
            Log.add("The microphone changed while listening; listening again")
        } catch {
            Log.add("The microphone changed while listening and couldn't be reopened: \(error.localizedDescription)")
            stop()
        }
    }

    private func stopAudio() {
        Meter.shared.level = 0
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        input?.finish()
    }

    private func teardown() {
        if let deviceChange { NotificationCenter.default.removeObserver(deviceChange) }
        deviceChange = nil
        engine = nil
        analyzer = nil
        input = nil
        transcript = nil
        selection = nil
        isActive = false
    }
}
