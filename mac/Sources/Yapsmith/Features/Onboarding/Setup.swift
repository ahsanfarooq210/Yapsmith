import AVFoundation
import Combine

/// The setup steps, in order. Setup knows which are done; Get started and the sidebar card show them.
enum SetupStep: Int, CaseIterable, Identifiable {
    case accessibility = 1, microphone, fnKey, language, aiKey
    var id: Self { self }

    var title: String {
        switch self {
        case .accessibility: "Allow Accessibility"
        case .microphone: "Allow the microphone"
        case .fnKey: "Free up the fn key"
        case .language: "Choose how you speak"
        case .aiKey: "Add a free AI key"
        }
    }

    var detail: String {
        switch self {
        case .accessibility: "Lets Yapsmith type where your cursor is and read the text you select."
        case .microphone: "Your voice is turned into text on this Mac. It never leaves it."
        case .fnKey: "Otherwise fn opens the emoji picker. In Keyboard settings, change one menu:"
        case .language: "“Urdu + English” understands both, and the two mixed in one sentence."
        case .aiKey: "Removes “um”s, fixes take-backs like “scratch that”, and unlocks rewriting. Takes about a minute."
        }
    }

    /// The sidebar's setup card, when this is the next step.
    var hint: String {
        switch self {
        case .accessibility: "Next: allow Accessibility so Yapsmith can type for you."
        case .microphone: "Next: allow the microphone."
        case .fnKey: "Next: free up the fn key so it stops opening the emoji picker."
        case .language: "Next: choose how you speak."
        case .aiKey: "Optional: add a free AI key to rewrite text."
        }
    }
}

/// Which setup steps are done. macOS sends no event when these change, so the window checks every second while open.
@MainActor
final class Setup: ObservableObject {
    static let shared = Setup()
    @Published private var trusted = TextBridge.isTrusted(prompt: false)
    @Published private var micAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @Published private var fnFree = Setup.fnIsFree
    @Published var fnMarkedDone = UserDefaults.standard.bool(forKey: "fnStepDone") {
        didSet { UserDefaults.standard.set(fnMarkedDone, forKey: "fnStepDone") }
    }

    /// System Settings › Keyboard › "Press 🌐 key to": 0 is Do Nothing. Newer macOS keeps it elsewhere, so the user can also tick it off.
    static var fnIsFree: Bool { UserDefaults(suiteName: "com.apple.HIToolbox")?.object(forKey: "AppleFnUsageType") as? Int == 0 }

    /// The AI key comes from Settings, so a view showing setup should observe Settings too.
    func isDone(_ step: SetupStep) -> Bool {
        switch step {
        case .accessibility: trusted
        case .microphone: micAllowed
        case .fnKey: fnFree || fnMarkedDone || Settings.shared.dictationKey != .fn
        case .language: true // Urdu + English by default; still editable
        case .aiKey: Settings.shared.hasKey
        }
    }

    var doneCount: Int { SetupStep.allCases.filter(isDone).count }
    /// The first step still to do, nil once everything is set up.
    var next: SetupStep? { SetupStep.allCases.first { !isDone($0) } }

    func watch() async {
        while !Task.isCancelled {
            // Assign only on change: every assignment redraws the window.
            let trusted = TextBridge.isTrusted(prompt: false)
            let micAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
            let fnFree = Self.fnIsFree
            if self.trusted != trusted { self.trusted = trusted }
            if self.micAllowed != micAllowed { self.micAllowed = micAllowed }
            if self.fnFree != fnFree { self.fnFree = fnFree }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
