import AppKit
import AVFoundation
import Combine

/// The setup guide's pages, in order.
enum SetupStep: Int, Identifiable {
    case microphone = 1, accessibility, fnKey, tryIt, aiKey, done
    var id: Self { self }

    /// The numbered ones; `done` is the page after them.
    static let steps: [SetupStep] = [.microphone, .accessibility, .fnKey, .tryIt, .aiKey]

    var next: SetupStep { SetupStep(rawValue: rawValue + 1) ?? .done }

    var name: String {
        switch self {
        case .microphone: "Microphone"
        case .accessibility: "Accessibility"
        case .fnKey: "fn key"
        case .tryIt: "Try it"
        case .aiKey: "AI key"
        case .done: "Done"
        }
    }

    /// What's wrong while it isn't done, for the Journal.
    @MainActor var problem: String {
        switch self {
        case .microphone: Setup.shared.needsSpeechAccess ? "Yapsmith can’t turn speech into text. Speech Recognition is off."
            : "Yapsmith can’t hear you. The microphone is off."
        case .accessibility: "Yapsmith can’t type for you. Accessibility is off."
        case .fnKey: "The fn key still opens the emoji picker."
        case .tryIt, .aiKey, .done: ""
        }
    }

    /// The System Settings page where it's changed.
    @MainActor func openSystemSettings() {
        let page: String? = switch self {
        case .microphone: "com.apple.preference.security?Privacy_\(Setup.shared.needsSpeechAccess ? "SpeechRecognition" : "Microphone")"
        case .accessibility: "com.apple.preference.security?Privacy_Accessibility"
        case .fnKey: "com.apple.Keyboard-Settings.extension"
        case .tryIt, .aiKey, .done: nil
        }
        if let url = page.flatMap({ URL(string: "x-apple.systempreferences:\($0)") }) { NSWorkspace.shared.open(url) }
    }
}

/// Which setup steps are done. macOS sends no event when these change, so the windows check every second while open.
@MainActor
final class Setup: ObservableObject {
    static let shared = Setup()
    @Published private var trusted = TextBridge.isTrusted(prompt: false)
    @Published private var micAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @Published private var speechAllowed = SpeechEngine.hasAccess
    @Published private var fnFree = Setup.fnIsFree
    @Published var fnMarkedDone = UserDefaults.app.bool(forKey: "fnStepDone") {
        didSet { UserDefaults.app.set(fnMarkedDone, forKey: "fnStepDone") }
    }

    /// The guide was gone through to its end, with or without a key, so it doesn't open again on its own.
    static var finished: Bool {
        get { UserDefaults.app.bool(forKey: "setupFinished") }
        set { UserDefaults.app.set(newValue, forKey: "setupFinished") }
    }

    /// Yapsmith keeps fn from macOS once Accessibility is on. Without that, it's System Settings › Keyboard › "Press 🌐 key to":
    /// 0 is Do Nothing. Newer macOS keeps it elsewhere, so the user can also tick it off.
    static var fnIsFree: Bool { VoiceKeys.ownsFn || UserDefaults(suiteName: "com.apple.HIToolbox")?.object(forKey: "AppleFnUsageType") as? Int == 0 }

    /// The microphone is on, but the older speech engine (macOS 14 and 15) also needs its own permission.
    var needsSpeechAccess: Bool { micAllowed && !speechAllowed }

    /// The key and dictations come from elsewhere, so a view showing setup should observe Settings and History too.
    func isDone(_ step: SetupStep) -> Bool {
        if Demo.isOn, step != .aiKey { return !Demo.missing.contains(step) }
        return switch step {
        case .microphone: micAllowed && speechAllowed
        case .accessibility: trusted
        case .fnKey: fnFree || fnMarkedDone || Settings.shared.dictationKey != .fn
        case .tryIt: History.shared.entries.contains(where: \.isVoice)
        case .aiKey: Settings.shared.hasKey
        case .done: Self.finished
        }
    }

    /// The first thing that keeps dictation from working. nil once it does.
    var missing: SetupStep? { [.microphone, .accessibility, .fnKey].first { !isDone($0) } }
    /// Where the guide picks up.
    var next: SetupStep { SetupStep.steps.first { !isDone($0) } ?? .done }

    func watch() async {
        while !Task.isCancelled {
            // Assign only on change: every assignment redraws the window.
            let trusted = TextBridge.isTrusted(prompt: false)
            let micAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
            let speechAllowed = SpeechEngine.hasAccess
            if trusted { VoiceKeys.captureFn() }
            let fnFree = Self.fnIsFree
            if self.trusted != trusted { self.trusted = trusted }
            if self.micAllowed != micAllowed { self.micAllowed = micAllowed }
            if self.speechAllowed != speechAllowed { self.speechAllowed = speechAllowed }
            if self.fnFree != fnFree { self.fnFree = fnFree }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
