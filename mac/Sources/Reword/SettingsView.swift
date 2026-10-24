import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var setup: Setup
    @State private var testResult: String?
    @State private var models: [String] = []
    @State private var microphones = Microphones.all()
    @State private var loginOn = LoginItem.isOn
    @State private var loginError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Settings").font(.system(size: 26, weight: .semibold))
                    HStack(spacing: 8) {
                        status(setup.isDone(.accessibility), "Accessibility on", "Accessibility off",
                               "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
                        status(setup.isDone(.microphone), "Microphone on", "Microphone off",
                               "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
                        if !setup.isDone(.fnKey) {
                            status(false, "", "fn opens emoji", "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
                        }
                    }
                }

                section("Appearance") {
                    HStack(spacing: 14) {
                        ForEach(Appearance.allCases, id: \.self) { look in appearanceTile(look) }
                    }
                    Text("System follows your Mac. The rewrite palette and the pill stay dark either way.")
                        .font(.callout).foregroundStyle(UI.secondary)
                }

                section("AI") {
                    RowGroup {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Service").fontWeight(.medium)
                            FlowLayout(spacing: 6) {
                                ForEach(Provider.allCases) { provider in
                                    Chip(title: provider.name, selected: settings.provider == provider) { settings.provider = provider }
                                }
                            }
                            Text(settings.provider.hint).font(.callout).foregroundStyle(UI.secondary)
                            if settings.provider == .custom {
                                TextField("Base URL", text: $settings.customURL, prompt: Text("https://api.example.com/v1/")).textFieldStyle(.roundedBorder)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(18)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("API key").fontWeight(.medium)
                            HStack(spacing: 8) {
                                SecureField("API key", text: $settings.apiKey, prompt: Text("Paste your key"))
                                    .textFieldStyle(.roundedBorder).labelsHidden().onSubmit(test)
                                Button("Test key", action: test).disabled(!settings.hasKey)
                            }
                            HStack {
                                if let testResult {
                                    Text(testResult).font(.callout).foregroundStyle(testResult.hasPrefix("✓") ? UI.okText : UI.secondary)
                                }
                                Spacer()
                                if let page = settings.provider.keyPage { Link("Get a free key", destination: page).font(.callout.weight(.medium)).foregroundStyle(UI.accentText) }
                            }
                        }
                        .padding(18)

                        FormRow(title: "Offline mode", detail: "Nothing leaves this Mac. Apple's on-device model does the work: slower, and best in English") {
                            Toggle("Offline mode", isOn: $settings.offlineMode).toggleStyle(.switch).labelsHidden()
                        }
                        FormRow(title: "Model") {
                            if models.isEmpty {
                                TextField("Model", text: $settings.model, prompt: Text(settings.provider.fallbackModel))
                                    .textFieldStyle(.roundedBorder).labelsHidden().frame(width: 260)
                            } else {
                                // Keeps a model the user typed earlier selectable even if it isn't in the live list.
                                Picker("Model", selection: Binding(get: { settings.activeModel }, set: { settings.model = $0 })) {
                                    ForEach(models.contains(settings.activeModel) ? models : [settings.activeModel] + models, id: \.self) { Text($0).tag($0) }
                                }
                                .labelsHidden().fixedSize()
                            }
                        }

                        Text(settings.hasKey
                             ? "Your key stays in this Mac's Keychain and goes only to \(settings.provider.name). Dictation works without one."
                             : "Dictation works without a key. To rewrite text and clean up spoken lists and corrections, pick a service, click “Get a free key”, sign in, and paste the key here.")
                            .font(.callout).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(18)
                    }
                }
                .onChange(of: settings.provider) { models = []; testResult = nil }
                .task(id: "\(settings.provider.rawValue) \(settings.hasKey)") {
                    guard settings.hasKey else { return }
                    models = (try? await Rewriter.models(settings.provider, key: settings.apiKey)) ?? []
                }

                section("Voice") {
                    RowGroup {
                        FormRow(title: "I speak", detail: "Urdu + English understands both, even mixed in one sentence") {
                            LanguagePicker(selection: $settings.voiceLocale).labelsHidden().fixedSize()
                        }
                        FormRow(title: "Write in", detail: "One switch for every app; ⌥7 or the menu bar changes it") {
                            Picker("Write in", selection: $settings.writeIn) {
                                ForEach(Settings.writeInChoices, id: \.self) { Text(Settings.writeInTitle($0)).tag($0) }
                            }
                            .labelsHidden().fixedSize()
                        }
                        FormRow(title: "Microphone") {
                            Picker("Microphone", selection: $settings.micID) {
                                Text("System default").tag(0)
                                ForEach(microphones, id: \.id) { Text($0.name).tag($0.id) }
                            }
                            .labelsHidden().fixedSize()
                        }
                        FormRow(title: "Clean up with AI", detail: "Fillers, take-backs like “scratch that”, spoken lists, punctuation") {
                            Toggle("Clean up with AI", isOn: $settings.cleanUpVoice).toggleStyle(.switch).labelsHidden()
                        }
                        if settings.cleanUpVoice {
                            FormRow(title: "How much to change", detail: settings.cleanupLevel.detail) {
                                LevelSlider(level: $settings.cleanupLevel)
                            }
                        }
                        FormRow(title: "Whisper mode", detail: "Boosts a quiet voice, for open offices") {
                            Toggle("Whisper mode", isOn: $settings.boostQuietVoice).toggleStyle(.switch).labelsHidden()
                        }
                    }
                    Text("Speech becomes text on this Mac. Simple cleanup (fillers, spoken punctuation) is instant and offline; corrections, spoken lists and app styles use your AI key.")
                        .font(.callout).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                }

                section("Behavior") {
                    RowGroup {
                        FormRow(title: "Show the resting bar", detail: "A small bar marks where the pill appears; drag it to move the pill") {
                            Toggle("Show the resting bar", isOn: $settings.showRestingBar).toggleStyle(.switch).labelsHidden()
                                .onChange(of: settings.showRestingBar) { HUD.hide() } // show or remove it right away
                        }
                        FormRow(title: "Show 3 versions in the palette", detail: "Off: the first result replaces your text right away") {
                            Toggle("Show 3 versions in the palette", isOn: $settings.showVersions).toggleStyle(.switch).labelsHidden()
                        }
                        FormRow(title: "Open Reword at login", detail: loginError) {
                            Toggle("Open Reword at login", isOn: Binding(get: { loginOn }, set: { on in
                                do { try LoginItem.set(on); loginError = nil } catch { loginError = error.localizedDescription }
                                loginOn = LoginItem.isOn
                            }))
                            .toggleStyle(.switch).labelsHidden()
                        }
                    }
                }

                section("Your style") {
                    Text("Notes Reword follows in every rewrite and cleanup").font(.callout).foregroundStyle(UI.secondary)
                    TextField("Tone notes", text: $settings.toneNotes,
                              prompt: Text("Warm but to the point. Short sentences. Keep my emojis."), axis: .vertical)
                        .textFieldStyle(.roundedBorder).lineLimit(3...6).labelsHidden()
                }

                section("Shortcuts") {
                    RowGroup {
                        ForEach(Hotkeys.actions, id: \.id) { action in
                            FormRow(title: action.title) { HotkeyRecorder(id: action.id) }
                        }
                        FlowLayout(spacing: 14) {
                            Text("Fixed:").foregroundStyle(UI.secondary)
                            fixed("hold fn", "dictate")
                            fixed("fn fn", "hands-free")
                            fixed("fn ⌃", "voice command")
                            fixed("⌘Z", "undo")
                        }
                        .font(.callout)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                    }
                }

                section("Developer") {
                    RowGroup {
                        FormRow(title: "Keep a log", detail: "What Reword heard, sent and got back, with timings. Includes your text, never your key.") {
                            Toggle("Keep a log", isOn: $settings.devMode).toggleStyle(.switch).labelsHidden()
                        }
                        if settings.devMode {
                            HStack {
                                Button("Copy log") { TextBridge.copy(Log.shareable()) }
                                Button("Open log") { NSWorkspace.shared.open(Log.url) } // Console shows it live
                                Button("Clear") { Log.clear() }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 18).padding(.vertical, 12)
                        }
                    }
                }
                .onChange(of: settings.devMode) { if settings.devMode { Log.add("Developer mode on · Reword \(Updates.version)") } }
            }
            .pagePadding()
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
    }

    /// Green when a permission is on; amber and clickable (opens System Settings) when it isn't.
    private func status(_ ok: Bool, _ on: String, _ off: String, _ settingsURL: String) -> some View {
        Button { if !ok, let url = URL(string: settingsURL) { NSWorkspace.shared.open(url) } } label: {
            Tag(text: ok ? on : off, systemImage: ok ? "checkmark" : "exclamationmark.circle",
                color: ok ? UI.okText : UI.warnText, fill: ok ? UI.okBackground : UI.warnBackground)
                .fontWeight(.medium)
        }
        .buttonStyle(.plain)
        .help(ok ? "" : "Open System Settings")
    }

    private func appearanceTile(_ look: Appearance) -> some View {
        let selected = settings.appearance == look
        // Each half is the window's own colors, in that half's color scheme.
        let (left, right): (ColorScheme, ColorScheme) = switch look {
        case .system: (.light, .dark)
        case .light: (.light, .light)
        case .dark: (.dark, .dark)
        }
        return Button { settings.appearance = look } label: {
            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    UI.canvas.overlay(alignment: .bottomTrailing) {
                        UnevenRoundedRectangle(topLeadingRadius: 6).fill(UI.surface).padding([.top, .leading], 10)
                    }
                    .environment(\.colorScheme, left)
                    UI.canvas.overlay(alignment: .bottomLeading) {
                        UnevenRoundedRectangle(topTrailingRadius: 6).fill(UI.surface).padding([.top, .trailing], 10)
                    }
                    .environment(\.colorScheme, right)
                }
                .frame(width: 96, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(UI.border))
                .padding(3)
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? UI.accentText : .clear, lineWidth: 2))
                Text(look.rawValue).font(.callout.weight(selected ? .semibold : .regular))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(look.rawValue) appearance")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func fixed(_ keys: String, _ what: String) -> some View {
        HStack(spacing: 6) { KeyCap(keys); Text(what).foregroundStyle(UI.secondary) }
    }

    /// Loads the models this key can use (picking a good one only if none is chosen), then sends a tiny request.
    private func test() {
        testResult = "Testing…"
        Task {
            do {
                if let found = try? await Rewriter.models(settings.provider, key: settings.apiKey), !found.isEmpty {
                    models = found
                    if settings.model.isEmpty, !found.contains(settings.activeModel) { settings.model = found[0] }
                }
                let reply = try await Rewriter.complete(system: "Reply with the single word OK.", text: "ping")
                testResult = "✓ Works with \(settings.activeModel) · replied “\(reply.prefix(20))”"
            } catch {
                testResult = error.localizedDescription
            }
        }
    }
}

/// Click, then press the new shortcut. Esc cancels, Delete resets to the default.
struct HotkeyRecorder: View {
    let id: String
    @State private var label = ""
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 10) {
            if recording { Text("esc cancels · delete resets").font(.caption).foregroundStyle(UI.secondary) }
            Button { recording ? stop() : start() } label: {
                Text(recording ? "Press keys…" : label)
                    .font(recording ? .callout.weight(.medium) : .system(.body, design: .monospaced))
                    .frame(minWidth: 72)
            }
            .buttonStyle(.bordered)
            .tint(recording ? UI.accent : nil)
        }
        .onAppear { label = Hotkeys.shortcut(id).label }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch event.keyCode {
            case 53: break // Esc: keep the old one
            case 51: Hotkeys.set(id, nil) // Delete: back to default
            default:
                guard let shortcut = Hotkeys.shortcut(from: event) else { return nil } // needs a modifier
                Hotkeys.set(id, shortcut)
            }
            label = Hotkeys.shortcut(id).label
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}

/// Three stops from "keep my words" to "make it read well". Apps can pick their own in App styles.
struct LevelSlider: View {
    @Binding var level: CleanupLevel

    var body: some View {
        let levels = CleanupLevel.allCases
        VStack(spacing: 2) {
            Slider(value: Binding(get: { Double(levels.firstIndex(of: level) ?? 1) },
                                  set: { level = levels[Int($0.rounded())] }),
                   in: 0...Double(levels.count - 1), step: 1)
                .accessibilityValue(level.rawValue)
            HStack {
                ForEach(levels, id: \.self) { option in
                    Text(option.rawValue).font(.caption.weight(option == level ? .semibold : .regular))
                        .foregroundStyle(option == level ? UI.ink : UI.tertiary)
                    if option != levels.last { Spacer() }
                }
            }
        }
        .frame(width: 240)
    }
}

/// The "I speak" choice, on Home, in Get started and in Settings.
struct LanguagePicker: View {
    @Binding var selection: String

    var body: some View {
        Picker("I speak", selection: $selection) {
            ForEach(Dictation.languages, id: \.0) { Text($0.1).tag($0.0) }
        }
    }
}
