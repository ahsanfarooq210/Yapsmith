import AppKit
import SwiftUI

/// The Settings tabs, in the order they appear.
enum SettingsPage: String, CaseIterable {
    case general = "General", ai = "AI", voice = "Voice", style = "Style", shortcuts = "Shortcuts", advanced = "Advanced"
}

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var setup: Setup
    @ObservedObject var nav = Navigation.shared
    @State private var testResult: String?
    @State private var models: [String] = []
    @State private var microphones = Microphones.all()
    @State private var loginOn = LoginItem.isOn
    @State private var loginError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PageTitle("Settings")
                HStack(spacing: 6) {
                    ForEach(SettingsPage.allCases, id: \.self) { page in
                        Chip(title: page.rawValue, selected: nav.settingsPage == page, tab: true) { nav.settingsPage = page }
                    }
                }
                switch nav.settingsPage {
                case .general: general
                case .ai: ai
                case .voice: voice
                case .style: style
                case .shortcuts: shortcuts
                case .advanced: advanced
                }
            }
            .columnPage()
        }
        .onChange(of: settings.provider) { models = []; testResult = nil }
        .task(id: "\(settings.provider.rawValue) \(settings.hasKey) \(settings.offlineMode)") {
            guard settings.hasKey, !settings.offlineMode else { return } // offline, only "Test key" contacts the provider
            models = (try? await Rewriter.models(settings.provider, key: settings.apiKey)) ?? []
        }
        .onChange(of: settings.devMode) { if settings.devMode { Log.add("Developer mode on · Yapsmith \(Updates.version)") } }
    }

    // One short page per topic, each a single group of rows with one line of help: nothing to scroll past.

    private var general: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                status(setup.isDone(.accessibility), "Accessibility on", "Accessibility off",
                       "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
                status(setup.isDone(.microphone), "Microphone on", "Microphone off",
                       "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
                if !setup.isDone(.fnKey) {
                    status(false, "", "fn opens emoji", "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
                }
            }
            RowGroup {
                FormRow(title: "Appearance", detail: "The palette follows it too; the pill stays dark green") {
                    HStack(spacing: 14) { ForEach(Appearance.allCases, id: \.self) { appearanceTile($0) } }
                }
                FormRow(title: "Open Yapsmith at login", detail: loginError) {
                    Toggle("Open Yapsmith at login", isOn: Binding(get: { loginOn }, set: { on in
                        do { try LoginItem.set(on); loginError = nil } catch { loginError = error.localizedDescription }
                        loginOn = LoginItem.isOn
                    }))
                    .toggleStyle(.meadow).labelsHidden()
                }
                FormRow(title: "Your name", detail: "Snippets type it where they say {name}") {
                    TextField("Your name", text: $settings.userName, prompt: .placeholder(NSFullUserName()))
                        .font(.app(13.5, for: settings.userName)).labelsHidden().fieldBox().frame(width: 200)
                }
                FormRow(title: "Weekly recap", detail: "A Monday notification with last week's time saved and words") {
                    Toggle("Weekly recap", isOn: $settings.weeklyRecap).toggleStyle(.meadow).labelsHidden()
                }
                FormRow(title: "Show the resting bar", detail: "Drag it to choose where the pill appears") {
                    Toggle("Show the resting bar", isOn: $settings.showRestingBar).toggleStyle(.meadow).labelsHidden()
                        .onChange(of: settings.showRestingBar) { HUD.hide() } // show or remove it right away
                }
            }
        }
    }

    private var ai: some View {
        VStack(alignment: .leading, spacing: 14) {
            RowGroup {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Service").font(.app(14, .semibold))
                    FlowLayout(spacing: 6) {
                        ForEach(Provider.allCases) { provider in
                            Chip(title: provider.name, selected: settings.provider == provider) { settings.provider = provider }
                        }
                    }
                    Text(settings.provider.hint).font(.app(13)).foregroundStyle(UI.secondary)
                    if settings.provider == .custom {
                        TextField("Base URL", text: $settings.customURL, prompt: .placeholder("https://api.example.com/v1/"))
                            .font(.app(13.5)).fieldBox()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 16)

                VStack(alignment: .leading, spacing: 10) {
                    Text("API key").font(.app(14, .semibold))
                    HStack(spacing: 8) {
                        SecureField("API key", text: $settings.apiKey, prompt: .placeholder("Paste your key"))
                            .font(.app(13.5)).labelsHidden().onSubmit(test).fieldBox()
                        Button("Test key", action: test).buttonStyle(.outlined).disabled(!settings.hasKey)
                    }
                    HStack {
                        if let testResult {
                            Text(testResult).font(.app(13, .medium)).foregroundStyle(testResult.hasPrefix("✓") ? UI.accentText : UI.secondary)
                        }
                        Spacer()
                        if let page = settings.provider.keyPage { Link("Get a free key", destination: page).font(.app(13, .bold)).underline().foregroundStyle(UI.accentText) }
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 16)

                FormRow(title: "Model") {
                    if models.isEmpty {
                        TextField("Model", text: $settings.model, prompt: .placeholder(settings.provider.fallbackModel))
                            .font(.app(13.5)).labelsHidden().fieldBox().frame(width: 260)
                    } else {
                        // Keeps a model the user typed earlier selectable even if it isn't in the live list.
                        ChoiceMenu(title: "Model", current: settings.activeModel,
                                   selection: Binding(get: { settings.activeModel }, set: { settings.model = $0 })) {
                            ForEach(models.contains(settings.activeModel) ? models : [settings.activeModel] + models, id: \.self) { Text($0).tag($0) }
                        }
                    }
                }
                FormRow(title: "Offline mode", detail: "Nothing leaves this Mac. Apple's on-device model does the work: slower, and best in English") {
                    Toggle("Offline mode", isOn: $settings.offlineMode).toggleStyle(.meadow).labelsHidden()
                }
            }
            Text(settings.hasKey ? "Your key stays in this Mac's Keychain and goes only to \(settings.provider.name)."
                                 : "Dictation works without a key. A free key adds cleanup and rewriting.")
                .font(.app(13)).foregroundStyle(UI.secondary)
        }
    }

    private var voice: some View {
        RowGroup {
            FormRow(title: "I speak", detail: "Urdu + English understands both, even in one sentence") {
                LanguageMenu(selection: $settings.voiceLocale)
            }
            FormRow(title: "Write in", detail: "One switch for every app; ⌥7 or the menu bar changes it") {
                ChoiceMenu(title: "Write in", current: Settings.writeInTitle(settings.writeIn), selection: $settings.writeIn) {
                    ForEach(Settings.writeInChoices, id: \.self) { Text(Settings.writeInTitle($0)).tag($0) }
                }
            }
            FormRow(title: "Microphone", detail: settings.micID == 0 ? "Uses the Mac's mic when AirPods are connected, so they keep full sound quality" : nil) {
                ChoiceMenu(title: "Microphone", current: microphones.first { $0.id == settings.micID }?.name ?? "Automatic",
                           selection: $settings.micID) {
                    Text("Automatic").tag(0)
                    ForEach(microphones, id: \.id) { Text($0.name).tag($0.id) }
                }
            }
            FormRow(title: "Whisper mode", detail: "Boosts a quiet voice, for open offices") {
                Toggle("Whisper mode", isOn: $settings.boostQuietVoice).toggleStyle(.meadow).labelsHidden()
            }
            FormRow(title: "Clean up with AI", detail: "Fillers, take-backs like “scratch that”, lists, punctuation") {
                Toggle("Clean up with AI", isOn: $settings.cleanUpVoice).toggleStyle(.meadow).labelsHidden()
            }
            if settings.cleanUpVoice {
                FormRow(title: "How much to change", detail: settings.cleanupLevel.detail) {
                    LevelSlider(level: $settings.cleanupLevel)
                }
            }
        }
    }

    private var style: some View {
        RowGroup {
            VStack(alignment: .leading, spacing: 1) {
                Text("Your style").font(.app(14, .semibold))
                Text("Notes Yapsmith follows in every rewrite and cleanup").font(.app(13)).foregroundStyle(UI.secondary)
                TextField("Tone notes", text: $settings.toneNotes,
                          prompt: .placeholder("Warm but to the point. Short sentences. Keep my emojis."), axis: .vertical)
                    .font(.app(14, for: settings.toneNotes)).lineLimit(3...6).labelsHidden().fieldBox()
                    .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 16)
            FormRow(title: "Show 3 versions in the palette", detail: "Off: the first result replaces your text right away") {
                Toggle("Show 3 versions in the palette", isOn: $settings.showVersions).toggleStyle(.meadow).labelsHidden()
            }
            FormRow(title: "Per-app tone, language and changes", detail: "Casual in WhatsApp, formal in Mail") {
                Button("Open App styles") { nav.tab = .styles }.buttonStyle(.outlined)
            }
        }
    }

    private var shortcuts: some View {
        RowGroup {
            FormRow(title: "Dictation key", detail: settings.tapToTalk ? "Tap to start, tap again to stop" : "Hold to talk, double-tap for hands-free", compact: true) {
                HStack(spacing: 8) {
                    ChoiceMenu(title: "Dictation key", current: settings.dictationKey.rawValue, selection: $settings.dictationKey) {
                        ForEach(DictationKey.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Segments(title: "How", options: [(false, "Hold"), (true, "Tap")], selection: $settings.tapToTalk)
                }
            }
            ForEach(Hotkeys.actions, id: \.id) { action in
                FormRow(title: action.title, compact: true) { HotkeyRecorder(id: action.id) }
            }
            FlowLayout(spacing: 16) {
                Text("Also:").foregroundStyle(UI.secondary)
                fixed("\(settings.dictationKey.label) ⌃", "voice command")
                fixed("Esc", "cancel dictation")
                fixed("⌘Z", "undo")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18).padding(.vertical, 13)
        }
    }

    private var advanced: some View {
        RowGroup {
            FormRow(title: "Yapsmith \(Updates.version)", detail: "Updates also arrive on their own, with a notification") {
                Button("Check for Updates") { Task { await Updates.installLatest() } }.buttonStyle(.outlined)
            }
            FormRow(title: "Keep a log", detail: "What Yapsmith heard, sent and got back. Includes your text, never your key") {
                Toggle("Keep a log", isOn: $settings.devMode).toggleStyle(.meadow).labelsHidden()
            }
            if settings.devMode {
                HStack {
                    Button("Copy log") { TextBridge.copy(Log.shareable()) }
                    Button("Open log") { NSWorkspace.shared.open(Log.url) } // Console shows it live
                    Button("Clear") { Log.clear() }
                }
                .buttonStyle(.outlined)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18).padding(.vertical, 13)
            }
        }
    }

    /// Green when a permission is on; amber and clickable (opens System Settings) when it isn't.
    private func status(_ ok: Bool, _ on: String, _ off: String, _ settingsURL: String) -> some View {
        Button { if !ok, let url = URL(string: settingsURL) { NSWorkspace.shared.open(url) } } label: {
            Tag(text: ok ? on : off, systemImage: ok ? "checkmark" : "exclamationmark.circle",
                color: ok ? UI.accentStrong : UI.warnText, fill: ok ? UI.tint : UI.warnBackground, height: 28)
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
                    miniature(inner: .trailing).environment(\.colorScheme, left)
                    miniature(inner: .leading).environment(\.colorScheme, right)
                }
                .frame(width: 92, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.border))
                .padding(4)
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(selected ? UI.accent : .clear, lineWidth: 2))
                Text(look.rawValue).font(.app(13, selected ? .bold : .medium)).foregroundStyle(UI.ink)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(look.rawValue) appearance")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Half of a tiny window: the page on its sidebar color, with a hill along the bottom.
    private func miniature(inner: HorizontalEdge) -> some View {
        UI.canvas
            .overlay {
                UnevenRoundedRectangle(topLeadingRadius: inner == .trailing ? 7 : 0, topTrailingRadius: inner == .leading ? 7 : 0)
                    .fill(UI.surface).padding(.top, 10).padding(inner == .trailing ? .leading : .trailing, 10)
            }
            .overlay(alignment: .bottom) { UI.hills[2].frame(height: 13) }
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
