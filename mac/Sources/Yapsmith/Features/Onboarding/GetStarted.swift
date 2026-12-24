import AVFoundation
import SwiftUI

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

/// First-run guide: each setup step with a live check, so a new user knows what's left and how to use Yapsmith.
struct GetStartedView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var nav: Navigation
    @ObservedObject var setup: Setup
    @State private var practice = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56).accessibilityHidden(true)
                    Text("Set up Yapsmith").font(.system(size: 28, weight: .semibold))
                    Text("Hold \(Text.key("fn")) to dictate in any app. Select text and press \(Text.key("⌥2")) to rewrite it. Five steps and you're ready.")
                        .font(.system(size: 14)).foregroundStyle(UI.secondary)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("\(setup.doneCount) of \(SetupStep.allCases.count) done").font(.callout.weight(.medium)).foregroundStyle(UI.secondary)
                    HStack(spacing: 4) {
                        ForEach(SetupStep.allCases) { step in
                            Capsule().fill(step.rawValue <= setup.doneCount ? UI.accent : UI.track).frame(height: 6)
                        }
                    }
                    .accessibilityHidden(true)
                }

                VStack(spacing: 8) {
                    ForEach(SetupStep.allCases) { step($0) }
                }

                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Try it").font(.headline)
                        Text("Click in the box, hold \(Text.key("fn")), say a sentence, then let go.").foregroundStyle(UI.secondary)
                    }
                    TextEditor(text: $practice)
                        .font(.system(size: 15)).scrollContentBackground(.hidden)
                        .padding(8).frame(height: 76)
                        .background(RoundedRectangle(cornerRadius: 10).fill(UI.surface))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(UI.field))
                        .accessibilityLabel("Practice box")
                    FlowLayout(spacing: 16) {
                        tip("fn fn", "hands-free")
                        tip("⌥2", "rewrite a selection")
                        tip("fn ⌃", "say what to change")
                        tip("⌥1", "paste last dictation")
                    }
                    .font(.callout)
                }
                .padding(20)
                .background(RoundedRectangle(cornerRadius: 14).fill(UI.subtle))

                HStack {
                    Spacer()
                    Button("Go to Yapsmith") { nav.tab = .home }
                        .buttonStyle(.borderedProminent).tint(UI.accent).controlSize(.large)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 32).padding(.bottom, 40)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .top) {
            // The row the window's traffic lights sit in.
            HStack {
                Spacer()
                Button("Skip for now") { nav.tab = .home }.buttonStyle(.plain).foregroundStyle(UI.secondary)
            }
            .padding(.horizontal, 20).frame(height: 44)
        }
    }

    /// Done steps collapse to a line; the rest show what to do, the next one highlighted.
    @ViewBuilder
    private func step(_ step: SetupStep) -> some View {
        if setup.isDone(step) {
            HStack(spacing: 14) {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 26, height: 26).background(Circle().fill(UI.ok))
                    .accessibilityLabel("Done")
                Text(step.title).foregroundStyle(UI.secondary)
                Spacer()
                if step == .language {
                    LanguagePicker(selection: $settings.voiceLocale).labelsHidden().fixedSize()
                } else {
                    Text("Done").font(.callout.weight(.medium)).foregroundStyle(UI.okText)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 12).fill(UI.subtle))
        } else {
            let isNext = setup.next == step
            HStack(alignment: .top, spacing: 14) {
                Text("\(step.rawValue)").font(.callout.weight(.semibold))
                    .foregroundStyle(isNext ? .white : UI.secondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(isNext ? UI.accent : .clear))
                    .overlay(Circle().strokeBorder(isNext ? .clear : UI.field, lineWidth: 1.5))
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(step.title).font(.system(size: 15, weight: .semibold))
                            if step == .aiKey { Tag(text: "Optional", color: UI.secondary) }
                        }
                        Text(step.detail).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    action(step)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 12).fill(UI.surface))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(isNext ? UI.accentText : UI.border, lineWidth: isNext ? 1.5 : 1))
        }
    }

    /// What an unfinished step asks the user to do.
    @ViewBuilder
    private func action(_ step: SetupStep) -> some View {
        switch step {
        case .accessibility:
            Button("Allow") {
                _ = TextBridge.isTrusted(prompt: true)
                open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
            }
            .buttonStyle(.borderedProminent).tint(UI.accent)
        case .microphone:
            Button("Allow") {
                if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                    Task { _ = await AVCaptureDevice.requestAccess(for: .audio) } // the next check picks it up
                } else {
                    open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
                }
            }
            .buttonStyle(.borderedProminent).tint(UI.accent)
        case .fnKey:
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text("Press")
                    Image(systemName: "globe").accessibilityLabel("globe")
                    Text("key to")
                    Image(systemName: "arrow.right").foregroundStyle(UI.tertiary).accessibilityHidden(true)
                    Text("Do Nothing").fontWeight(.medium)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6).fill(UI.surface))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(UI.field))
                }
                .font(.callout)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 10).fill(UI.subtle))
                HStack(spacing: 8) {
                    Button("Open Keyboard settings") { open("x-apple.systempreferences:com.apple.Keyboard-Settings.extension") }
                        .buttonStyle(.borderedProminent).tint(UI.accent)
                    Button("I've done it") { setup.fnMarkedDone = true }
                }
                Text("This ticks itself off when Yapsmith sees the change.").font(.callout).foregroundStyle(UI.secondary)
            }
        case .language:
            EmptyView() // always done
        case .aiKey:
            VStack(alignment: .leading, spacing: 12) {
                FlowLayout(spacing: 6) {
                    ForEach(Provider.free) { provider in
                        Chip(title: provider.tagline.map { "\(provider.name) · \($0)" } ?? provider.name,
                             selected: settings.provider == provider) { settings.provider = provider }
                    }
                }
                HStack(spacing: 8) {
                    SecureField("\(settings.provider.name) API key", text: $settings.apiKey, prompt: Text("Paste your \(settings.provider.name) key"))
                        .textFieldStyle(.roundedBorder).labelsHidden()
                    if let page = settings.provider.keyPage {
                        Link("Get a free key", destination: page).font(.callout.weight(.medium)).foregroundStyle(UI.accentText)
                    }
                }
            }
        }
    }

    private func tip(_ keys: String, _ what: String) -> some View {
        HStack(spacing: 6) { KeyCap(keys); Text(what).foregroundStyle(UI.secondary) }
    }

    private func open(_ url: String) {
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }
}
