import Combine
import Foundation

final class Settings: ObservableObject {
    static let shared = Settings()
    private let defaults = UserDefaults.standard

    @Published var provider: Provider {
        didSet {
            defaults.set(provider.rawValue, forKey: "provider")
            apiKey = Keychain.read(provider.rawValue)
            model = defaults.string(forKey: "model.\(provider.rawValue)") ?? ""
        }
    }
    @Published var apiKey: String { didSet { Keychain.save(apiKey, for: provider.rawValue) } }
    @Published var model: String { didSet { defaults.set(model, forKey: "model.\(provider.rawValue)") } }
    @Published var customURL: String { didSet { defaults.set(customURL, forKey: "customURL") } }
    @Published var showVersions: Bool { didSet { defaults.set(showVersions, forKey: "showVersions") } }
    @Published var devMode: Bool { didSet { defaults.set(devMode, forKey: "devMode") } } // read by Log
    @Published var showRestingBar: Bool { didSet { defaults.set(showRestingBar, forKey: "showRestingBar") } }
    @Published var toneNotes: String { didSet { defaults.set(toneNotes, forKey: "toneNotes") } }
    @Published var voiceLocale: String { didSet { defaults.set(voiceLocale, forKey: "voiceLocale") } }
    @Published var micID: Int { didSet { defaults.set(micID, forKey: "micID") } } // 0 = system default
    @Published var boostQuietVoice: Bool { didSet { defaults.set(boostQuietVoice, forKey: "boostQuietVoice") } }
    @Published var cleanUpVoice: Bool { didSet { defaults.set(cleanUpVoice, forKey: "cleanUpVoice") } }
    /// Nothing leaves the Mac: rewrites and cleanup use Apple's on-device model instead of the cloud key.
    @Published var offlineMode: Bool { didSet { defaults.set(offlineMode, forKey: "offlineMode") } }
    @Published var cleanupLevel: CleanupLevel { didSet { defaults.set(cleanupLevel.rawValue, forKey: "cleanupLevel") } }
    /// "Write in" from the menu bar or ⌥7: one switch for every app. nil follows each app's style.
    @Published var writeIn: Script? { didSet { defaults.set(writeIn?.rawValue, forKey: "writeIn") } }
    static let writeInChoices: [Script?] = [nil, .romanUrdu, .urdu, .english, .auto]

    nonisolated static func writeInTitle(_ script: Script?) -> String {
        script.map { $0 == .auto ? "As spoken" : $0.rawValue } ?? "Each app's style"
    }

    /// ⌥7 steps through the ones people switch between; "As spoken" stays in the menu.
    nonisolated static func nextWriteIn(after script: Script?) -> Script? {
        let cycle: [Script?] = [nil, .romanUrdu, .urdu, .english]
        return cycle[((cycle.firstIndex(of: script) ?? 0) + 1) % cycle.count]
    }
    /// What {name} types in snippets; empty uses the Mac account's full name.
    @Published var userName: String { didSet { defaults.set(userName, forKey: "userName") } }
    var name: String { userName.trimmingCharacters(in: .whitespaces).isEmpty ? NSFullUserName() : userName }
    /// The medal animation when an award is earned.
    @Published var celebrate: Bool { didSet { defaults.set(celebrate, forKey: "celebrate") } }
    /// A Monday notification with last week's numbers. Off until the user turns it on.
    @Published var weeklyRecap: Bool { didSet { defaults.set(weeklyRecap, forKey: "weeklyRecap") } }
    @Published var dictationKey: DictationKey { didSet { defaults.set(dictationKey.rawValue, forKey: "dictationKey") } }
    /// Tap to start and tap again to stop, instead of holding the key while talking.
    @Published var tapToTalk: Bool { didSet { defaults.set(tapToTalk, forKey: "tapToTalk") } }
    /// "hold fn" or "tap right ⌥": how to start dictating, for hints around the app.
    var dictationHint: String { (tapToTalk ? "tap " : "hold ") + dictationKey.label }
    @Published var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } } // applied by AppDelegate

    var hasKey: Bool { !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /// Rewrites work with a cloud key, or on this Mac in Offline mode.
    var canRewrite: Bool { hasKey || offlineMode }
    /// What the palette, Home and the menu bar say is doing the AI work.
    var aiLabel: String { offlineMode ? "On this Mac · offline" : hasKey ? "\(provider.name) · \(activeModel)" : "No AI key" }
    var activeModel: String { model.isEmpty || Self.retired.contains(model) ? provider.fallbackModel : model }
    /// Groq shut these down on 2026-08-16; a key tested before then may still have one saved.
    private static let retired: Set = ["llama-3.3-70b-versatile", "llama-3.1-8b-instant"]

    private init() {
        // Urdu + English by default: Apple's Urdu model hears English and mixed speech too; the English one mangles Urdu.
        defaults.register(defaults: ["showVersions": true, "voiceLocale": "ur-IN", "boostQuietVoice": true, "cleanUpVoice": true, "showRestingBar": true])
        // Groq is the fastest for dictation. Gemini was the default before, so a Gemini key saved then keeps Gemini.
        let provider = Provider(rawValue: defaults.string(forKey: "provider") ?? "")
            ?? (Keychain.read(Provider.gemini.rawValue).isEmpty ? .groq : .gemini)
        self.provider = provider
        apiKey = Keychain.read(provider.rawValue)
        model = defaults.string(forKey: "model.\(provider.rawValue)") ?? ""
        customURL = defaults.string(forKey: "customURL") ?? ""
        voiceLocale = defaults.string(forKey: "voiceLocale") ?? "ur-IN"
        micID = defaults.integer(forKey: "micID")
        boostQuietVoice = defaults.bool(forKey: "boostQuietVoice")
        cleanUpVoice = defaults.bool(forKey: "cleanUpVoice")
        cleanupLevel = CleanupLevel(rawValue: defaults.string(forKey: "cleanupLevel") ?? "") ?? .balanced
        offlineMode = defaults.bool(forKey: "offlineMode")
        writeIn = defaults.string(forKey: "writeIn").flatMap(Script.init)
        showVersions = defaults.bool(forKey: "showVersions")
        devMode = defaults.bool(forKey: "devMode")
        showRestingBar = defaults.bool(forKey: "showRestingBar")
        toneNotes = defaults.string(forKey: "toneNotes") ?? ""
        appearance = Appearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        dictationKey = DictationKey(rawValue: defaults.string(forKey: "dictationKey") ?? "") ?? .fn
        tapToTalk = defaults.bool(forKey: "tapToTalk")
        weeklyRecap = defaults.bool(forKey: "weeklyRecap")
        celebrate = defaults.object(forKey: "celebrate") as? Bool ?? true
        userName = defaults.string(forKey: "userName") ?? ""
    }
}
