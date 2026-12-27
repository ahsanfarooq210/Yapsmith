import AVFoundation
import os
import Speech

/// Turns one dictation's audio into text, on this Mac. Two engines: Apple's SpeechAnalyzer on macOS 26 and later,
/// and the older SFSpeechRecognizer on macOS 14 and 15.
@MainActor
protocol Recognizer: AnyObject {
    /// Takes audio in the format `Dictation.prepare` returned. Works before `start` has finished, so the first words
    /// aren't cut off, and is called on the audio thread.
    nonisolated var hear: @Sendable (AVAudioPCMBuffer) -> Void { get }
    /// Told everything heard so far, each time more of it is final. The older engine can still change all of it, so it never calls this.
    var settled: ((String) -> Void)? { get set }
    func start(locale: Locale, words: [String]) async throws
    func endAudio()
    /// Everything heard, once the engine is through the audio.
    func finish() async throws -> String
    func cancel() async
}

enum SpeechEngine {
    /// macOS 14 and 15, or `--old-speech` to try what they do on a newer Mac.
    static let isOld: Bool = {
        if #available(macOS 26, *) { return CommandLine.arguments.contains("--old-speech") }
        return true
    }()

    /// More English to try after `Dictation.fallbacks`: the older engine only has the ones macOS downloaded for its own Dictation.
    static let otherEnglish = isOld ? ["en-GB", "en-AU", "en-CA", "en-NZ", "en-IE", "en-SG", "en-ZA"] : []

    /// The engine's name for a language it can hear on this Mac; nil when it can't.
    static func locale(for code: String) async -> Locale? {
        let locale = Locale(identifier: code)
        if #available(macOS 26, *), !isOld { return await SpeechTranscriber.supportedLocale(equivalentTo: locale) }
        // Without a model on this Mac the older engine would send the audio to Apple.
        return SFSpeechRecognizer(locale: locale)?.supportsOnDeviceRecognition == true ? locale : nil
    }

    /// The older engine refuses to work, and has no speech models, until macOS's own Dictation is on.
    static let needsDictation = YapsmithError(message: "Turn on Dictation in System Settings › Keyboard, then try again")

    // Only the older engine needs the Speech Recognition permission.
    static var hasAccess: Bool { !isOld || SFSpeechRecognizer.authorizationStatus() == .authorized }
    static var canAsk: Bool { SFSpeechRecognizer.authorizationStatus() == .notDetermined }
    static func requestAccess() async -> Bool {
        if hasAccess { return true }
        return await withCheckedContinuation { done in SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) } }
    }

    @MainActor static func make(locale: Locale) throws -> Recognizer {
        if #available(macOS 26, *), !isOld { return AnalyzerRecognizer() }
        return try OldRecognizer(locale: locale)
    }
}

/// macOS 26 and later.
@available(macOS 26, *)
final class AnalyzerRecognizer: Recognizer {
    private let stream: AsyncStream<AnalyzerInput>
    private let input: AsyncStream<AnalyzerInput>.Continuation
    private var analyzer: SpeechAnalyzer?
    private var text = "", failure: Error?, done = false
    var settled: ((String) -> Void)?
    private var lastNews = Date()
    /// Keeps the speech model loaded between dictations.
    static let options = SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .processLifetime)
    nonisolated let hear: @Sendable (AVAudioPCMBuffer) -> Void

    init() {
        let (stream, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
        (self.stream, self.input) = (stream, input)
        hear = { input.yield(AnalyzerInput(buffer: $0)) }
    }

    func start(locale: Locale, words: [String]) async throws {
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        let analyzer = SpeechAnalyzer(modules: [transcriber], options: Self.options)
        if !words.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = words
            try await analyzer.setContext(context)
        }
        Task { @MainActor in
            do {
                for try await result in transcriber.results {
                    text += String(result.text.characters)
                    lastNews = Date()
                    settled?(text)
                }
            } catch { failure = error }
            done = true
        }
        try await analyzer.start(inputSequence: stream)
        self.analyzer = analyzer
    }

    func endAudio() { input.finish() }

    func finish() async throws -> String {
        lastNews = Date()
        let analyzer = analyzer
        Task { do { try await analyzer?.finalizeAndFinishThroughEndOfInput() } catch { Log.add("Speech engine: \(error.localizedDescription)") } }
        // The results can fail to end; what was heard until then beats "Writing…" staying up forever.
        while !done, Date().timeIntervalSince(lastNews) < 10 { try await Task.sleep(for: .milliseconds(20)) }
        if !done {
            Log.add("The speech engine never finished; using what it had")
            Task { await analyzer?.cancelAndFinishNow() }
        }
        if let failure, text.isEmpty { throw failure }
        return text
    }

    func cancel() async { await analyzer?.cancelAndFinishNow() }
}

/// macOS 14 and 15. Needs Dictation turned on in System Settings › Keyboard, which also downloads the speech models.
@MainActor
final class OldRecognizer: Recognizer {
    private let recognizer: SFSpeechRecognizer
    /// Read on the audio thread, and replaced here when the engine stops early.
    private let request: OSAllocatedUnfairLock<SFSpeechAudioBufferRecognitionRequest>
    private var task: SFSpeechRecognitionTask?
    private var words: [String] = []
    private var text = SpokenText()
    var settled: ((String) -> Void)?
    private var audioEnded = false, done = false
    private var failure: Error?
    private var quickStops = 0 // in a row
    private var listeningSince = Date(), lastNews = Date()
    nonisolated let hear: @Sendable (AVAudioPCMBuffer) -> Void

    init(locale: Locale) throws {
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition else {
            throw YapsmithError(message: "Speech recognition isn't available on this Mac.")
        }
        self.recognizer = recognizer
        let request = OSAllocatedUnfairLock(uncheckedState: Self.newRequest(words: []))
        self.request = request
        hear = { buffer in request.withLockUnchecked { $0.append(buffer) } }
    }

    private static func newRequest(words: [String]) -> SFSpeechAudioBufferRecognitionRequest {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true // the sound never leaves the Mac
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.contextualStrings = words
        return request
    }

    func start(locale: Locale, words: [String]) async throws {
        self.words = words
        let request = request.withLockUnchecked { $0 } // may hold the first words already
        request.contextualStrings = words
        listen(to: request)
    }

    private func listen(to request: SFSpeechAudioBufferRecognitionRequest) {
        listeningSince = Date()
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in // on the main queue, its default
            MainActor.assumeIsolated {
                guard let self, !self.done, self.request.withLockUnchecked({ $0 === request }) else { return }
                if let result {
                    self.lastNews = Date()
                    self.text.hear(result.bestTranscription.formattedString, ended: result.isFinal || result.speechRecognitionMetadata != nil)
                }
                if error != nil || result?.isFinal == true { self.stopped(error as NSError?) }
            }
        }
    }

    /// The engine stopped: because the audio ended, or by itself, as it can after a long silence. Then it's started
    /// again, so hands-free dictation keeps listening.
    private func stopped(_ error: NSError?) {
        if let error { Log.add("Speech engine: \(error.domain) \(error.code) \(error.localizedDescription)") }
        if error?.domain == "kLSRErrorDomain", error?.code == 201 {
            failure = SpeechEngine.needsDictation
        } else {
            quickStops = Date().timeIntervalSince(listeningSince) < 1 ? quickStops + 1 : 0
            let silence = error == nil || error?.code == 1110 // 1110: no speech in it
            if quickStops >= 3 || (audioEnded && !silence) { failure = error ?? YapsmithError(message: "Speech recognition keeps stopping. Try again.") }
        }
        text.endUtterance()
        guard !audioEnded, failure == nil else { return done = true }
        let next = Self.newRequest(words: words)
        request.withLockUnchecked { $0 = next }
        listen(to: next)
    }

    func endAudio() {
        audioEnded = true
        lastNews = Date()
        request.withLockUnchecked { $0.endAudio() }
    }

    func finish() async throws -> String {
        // The last result can fail to come; what was heard until then beats waiting forever. Longer while nothing has
        // been heard: the first dictation also loads the model.
        while !done, Date().timeIntervalSince(lastNews) < (text.all.isEmpty ? 10 : 3) { try await Task.sleep(for: .milliseconds(30)) }
        done = true
        task?.cancel()
        if let failure, text.all.isEmpty { throw failure }
        return text.all
    }

    func cancel() async {
        done = true
        task?.cancel()
    }

    /// For `--transcribe` and `--voice-test`.
    static func transcribe(file url: URL, locale code: String) async throws -> String {
        guard await SpeechEngine.requestAccess() else { throw YapsmithError(message: "Speech Recognition isn't allowed.") }
        let recognizer = try OldRecognizer(locale: Locale(identifier: code))
        try await recognizer.start(locale: Locale(identifier: code), words: [])
        let file = try AVAudioFile(forReading: url)
        while file.framePosition < file.length, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096) {
            try file.read(into: buffer)
            recognizer.hear(buffer)
            // As fast as a microphone: the engine can stop at a pause, and is only started again while audio is coming.
            try await Task.sleep(for: .seconds(Double(buffer.frameLength) / file.processingFormat.sampleRate))
        }
        recognizer.endAudio()
        return try await recognizer.finish().trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Joins the older engine's results. Each one replaces the last, but after a pause some macOS versions start over with
/// only the new words, and others repeat everything so far.
struct SpokenText {
    private var before: [String] = []
    private var current = ""
    private var ended = false

    var all: String { (before + [current]).filter { !$0.isEmpty }.joined(separator: " ") }

    /// `ended`: the engine says the utterance is over.
    mutating func hear(_ text: String, ended: Bool) {
        guard !text.isEmpty else { return endUtterance(ended) } // the last result can be empty
        let new = Self.words(text), old = Self.words(current)
        // It doesn't always say so. Corrections never halve what was heard, so then it started over too.
        let startedOver = self.ended || (old.count >= 3 && new.count * 2 <= old.count)
        if !before.isEmpty, Self.repeats(new, Self.words(all)) {
            before = []
        } else if startedOver, !current.isEmpty, !Self.repeats(new, old) {
            before.append(current)
        }
        current = text
        self.ended = ended
    }

    mutating func endUtterance(_ ended: Bool = true) { self.ended = self.ended || ended }

    private static func words(_ text: String) -> [String] {
        text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    /// Whether `new` starts by saying `old` again, give or take a corrected word.
    private static func repeats(_ new: [String], _ old: [String]) -> Bool {
        var left = Array(new.prefix(old.count + 1))
        let shared = old.filter { word in left.firstIndex(of: word).map { left.remove(at: $0) } != nil }.count
        return Double(shared) >= Double(old.count) * 0.8
    }
}
