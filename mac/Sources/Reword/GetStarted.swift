import AVFoundation
import SwiftUI

/// First-run guide: each setup step with a live check, so a new user knows what's left and how to use Reword.
struct GetStartedView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var nav: Navigation
    @State private var trusted = TextBridge.isTrusted(prompt: false)
    @State private var micAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @State private var fnFree = Self.fnIsFree
    @AppStorage("fnStepDone") private var fnStepDone = false
    @State private var practice = ""

    /// System Settings › Keyboard › "Press 🌐 key to": 0 is Do Nothing. Newer macOS keeps it elsewhere, so the user can also tick it off.
    static var fnIsFree: Bool { UserDefaults(suiteName: "com.apple.HIToolbox")?.object(forKey: "AppleFnUsageType") as? Int == 0 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Get started").font(.largeTitle.weight(.semibold))
                    Text("Hold fn to dictate in any app. Select text and press ⌥2 to rewrite it. Five steps and you're ready.")
                        .foregroundStyle(.secondary)
                }

                step(1, "Allow Accessibility", done: trusted,
                     "Lets Reword type where your cursor is and read the text you select.") {
                    Button("Allow") {
                        _ = TextBridge.isTrusted(prompt: true)
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    }
                }

                step(2, "Allow the microphone", done: micAllowed,
                     "Your voice is turned into text on this Mac. It never leaves it.") {
                    Button("Allow") {
                        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                            Task { micAllowed = await AVCaptureDevice.requestAccess(for: .audio) }
                        } else {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                        }
                    }
                }

                step(3, "Free up the fn key", done: fnFree || fnStepDone,
                     "In Keyboard settings, set “Press 🌐 key to” to “Do Nothing”. Otherwise fn opens the emoji picker.") {
                    HStack {
                        Button("Open Keyboard settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
                        }
                        Button("I've done it") { fnStepDone = true }
                    }
                }

                step(4, "Choose how you speak", done: true,
                     "“Urdu + English” understands both, and the two mixed in one sentence.") {
                    Picker("", selection: $settings.voiceLocale) {
                        ForEach(Dictation.languages, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .labelsHidden().fixedSize()
                }

                step(5, "Add a free AI key", done: settings.hasKey,
                     "Optional, but it's what removes “um”s, fixes take-backs like “scratch that”, and rewrites text. \(settings.provider.name) keys are free.") {
                    HStack {
                        SecureField("Paste your \(settings.provider.name) key", text: $settings.apiKey).frame(width: 220)
                        if let page = settings.provider.keyPage { Link("Get a free key", destination: page) }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Try it").font(.title3.weight(.semibold))
                    Text("Click in the box, hold fn, say a sentence, then let go.").foregroundStyle(.secondary)
                    TextEditor(text: $practice)
                        .font(.body).frame(height: 70)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                        GridRow { Text("Hold fn").bold(); Text("Dictate") }
                        GridRow { Text("fn fn").bold(); Text("Dictate hands-free; tap fn to finish") }
                        GridRow { Text("⌥2").bold(); Text("Rewrite selected text: shorter, formal, translate, and more") }
                        GridRow { Text("fn + ⌃").bold(); Text("Select text and say what to change") }
                        GridRow { Text("⌥1").bold(); Text("Paste your last dictation again") }
                    }
                    .font(.callout)
                }

                Button("Done") { nav.tab = .home }.keyboardShortcut(.defaultAction)
            }
            .padding(28)
            .frame(maxWidth: 640, alignment: .leading)
        }
        .task {
            // macOS sends no event when these settings change, so check while the guide is open.
            while !Task.isCancelled {
                trusted = TextBridge.isTrusted(prompt: false)
                micAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
                fnFree = Self.fnIsFree
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func step(_ number: Int, _ title: String, done: Bool, _ detail: String,
                      @ViewBuilder action: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle().fill(done ? Color.green : Color.accentColor.opacity(0.2)).frame(width: 28, height: 28)
                if done { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white) }
                else { Text("\(number)").font(.callout.weight(.semibold)) }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if !done || number >= 4 { action() } // a finished step needs no button; the choices stay editable
            }
        }
    }
}
