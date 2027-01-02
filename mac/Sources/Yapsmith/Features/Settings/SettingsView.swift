import AppKit
import AVFoundation
import SwiftUI

/// The Settings pages, in the order they appear.
enum SettingsPage: String, CaseIterable {
    case general = "General", ai = "AI", listening = "Listening", shortcuts = "Shortcuts", about = "About"

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .ai: "sparkle"
        case .listening: "mic"
        case .shortcuts: "keyboard"
        case .about: "info.circle"
        }
    }
}

/// The Settings window: one short page per topic, a name on the left of each row and its control on the right.
struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var setup: Setup
    @ObservedObject var nav: Navigation
    @State private var test: KeyTest?
    @State private var models: [String] = []
    @State private var typingModel = false
    @State private var microphones = Microphones.choices()
    @State private var loginOn = LoginItem.isOn
    @State private var loginError: String?

    private enum KeyTest: Equatable { case running, works(String), failed(String) }

    var body: some View {
        VStack(spacing: 0) {
            tabs
            ScrollView {
                VStack(alignment: .leading, spacing: nav.settingsPage == .shortcuts ? 12 : 18) {
                    switch nav.settingsPage {
                    case .general: general
                    case .ai: ai
                    case .listening: listening
                    case .shortcuts: shortcuts
                    case .about: about
                    }
                }
                .padding(.horizontal, 32).padding(.vertical, nav.settingsPage == .shortcuts ? 18 : 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(nav.settingsPage)
        }
        .font(.app(13.5)).foregroundStyle(UI.ink).tint(UI.accent)
        .background(UI.surface)
        .task { await setup.watch() }
        // Back from System Settings, where it can be switched too.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in loginOn = LoginItem.isOn }
        .onChange(of: settings.provider) { models = []; test = nil; typingModel = false }
        .onChange(of: settings.apiKey) { test = nil }
        .task(id: "\(settings.provider.rawValue) \(settings.hasKey) \(settings.offlineMode)") {
            guard settings.hasKey, !settings.offlineMode else { return } // offline, only "Test key" contacts the provider
            models = (try? await Rewriter.models(settings.provider, key: settings.apiKey)) ?? []
        }
        .onChange(of: settings.devMode) { if settings.devMode { Log.add("Developer mode on · Yapsmith \(Updates.version)") } }
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(SettingsPage.allCases, id: \.self) { page in
                let selected = nav.settingsPage == page
                Button { nav.settingsPage = page } label: {
                    VStack(spacing: 4) {
                        Image(systemName: page.symbol).font(.system(size: 15)).frame(height: 18)
                        Text(page.rawValue).font(.app(12, selected ? .semibold : .medium))
                    }
                    .foregroundStyle(selected ? UI.ink : UI.secondary)
                    .frame(width: 80, height: 48)
                    .background(RoundedRectangle(cornerRadius: 8).fill(selected ? UI.select : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.top, 2).padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(UI.canvas)
        .overlay(alignment: .bottom) { Line() }
    }

    // MARK: General

    @ViewBuilder private var general: some View {
        if setup.missing != nil { permissions }
        row("Appearance") {
            HStack(spacing: 18) { ForEach(Appearance.allCases, id: \.self) { appearanceTile($0) } }.padding(.top, 4)
        }
        row("Your name", "Typed where a phrase has {name}.") {
            TextField("Your name", text: $settings.userName, prompt: .placeholder(NSFullUserName()))
                .font(.app(13.5, for: settings.userName)).fieldBox().frame(width: 220)
        }
        row("Open at login", loginError) {
            Toggle("Open at login", isOn: Binding(get: { loginOn }, set: { on in
                do { try LoginItem.set(on); loginError = nil } catch { loginError = error.localizedDescription }
                loginOn = LoginItem.isOn
            }))
            .toggleStyle(.app).labelsHidden()
        }
        row("Show the resting bar", "The small bar at the edge of the screen. Drag it to move the pill.") {
            Toggle("Show the resting bar", isOn: $settings.showRestingBar).toggleStyle(.app).labelsHidden()
                .onChange(of: settings.showRestingBar) { HUD.hide() } // show or remove it right away
        }
        row("Weekly recap", "A notification on Mondays with last week’s words and time saved.") {
            Toggle("Weekly recap", isOn: $settings.weeklyRecap).toggleStyle(.app).labelsHidden()
        }
        if setup.missing == nil { permissions }
    }

    private var permissions: some View {
        row("Allowed on this Mac", setup.missing == nil ? nil : "Click one to open the right page in System Settings.") {
            HStack(spacing: 8) {
                ForEach([SetupStep.microphone, .accessibility, .fnKey]) { step in
                    if setup.isDone(step) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                            Text(step == .fnKey && settings.dictationKey == .fn ? "fn key is free" : step.name)
                        }
                        .font(.app(13.5, .medium)).foregroundStyle(UI.accentText).padding(.trailing, 6)
                    } else {
                        Button { step.openSystemSettings() } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.circle").font(.system(size: 12, weight: .semibold))
                                Text(step == .fnKey ? "fn opens emoji" : step == .microphone && setup.needsSpeechAccess ? "Speech Recognition is off" : "\(step.name) is off")
                            }
                            .font(.app(13, .semibold)).foregroundStyle(UI.warnText)
                            .padding(.horizontal, 12).frame(height: 28)
                            .background(RoundedRectangle(cornerRadius: 7).fill(UI.warnBackground)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func appearanceTile(_ look: Appearance) -> some View {
        let selected = settings.appearance == look
        return Button { settings.appearance = look } label: {
            VStack(spacing: 7) {
                HStack(spacing: 0) {
                    miniature(side: true).environment(\.colorScheme, look == .dark ? .dark : .light)
                    if look == .system { miniature(side: false).environment(\.colorScheme, .dark) }
                }
                .frame(width: 80, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(selected ? UI.accent : UI.field, lineWidth: selected ? 2 : 1))
                Text(look.rawValue).font(.app(12.5, selected ? .semibold : .regular))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(look.rawValue) appearance")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// A tiny window, or half of one: three lines on the page, beside the side column.
    private func miniature(side: Bool) -> some View {
        HStack(spacing: 0) {
            if side { UI.canvas.frame(width: 16).overlay(alignment: .trailing) { Line(vertical: true) } }
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(UI.ink).frame(width: 14, height: 3)
                Capsule().fill(UI.secondary.opacity(0.5)).frame(height: 3)
                Capsule().fill(UI.accent).frame(width: 10, height: 3)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6).padding(.top, 10)
        }
        .background(UI.surface)
    }

    // MARK: AI

    @ViewBuilder private var ai: some View {
        if Rewriter.hasOnDeviceModel {
            row("Work offline", settings.offlineMode
                ? "Nothing leaves this Mac. Apple’s model does the work: slower, and best in English. The service below waits until you’re back online."
                : "Uses Apple’s model on this Mac instead of a service.") {
                Toggle("Work offline", isOn: $settings.offlineMode).toggleStyle(.app).labelsHidden()
            }
        }
        row("Service", settings.provider.hint) {
            ChoiceMenu(title: "Service", current: settings.provider.label, selection: $settings.provider) {
                ForEach(Provider.allCases, id: \.self) { Text($0.label).tag($0) }
            }
        }
        if settings.provider == .custom {
            row("Base URL") {
                TextField("Base URL", text: $settings.customURL, prompt: .placeholder("https://api.example.com/v1/")).font(.app(13.5)).fieldBox().frame(width: 330)
            }
        }
        row("API key", keyHelp) {
            SecureField("API key", text: $settings.apiKey, prompt: .placeholder(settings.provider == .custom ? "Paste the key" : "Paste your \(settings.provider.label) key"))
                .font(.app(13.5)).onSubmit(testKey).fieldBox().frame(width: 246)
            Button(test == .running ? "Testing…" : "Test key", action: testKey).buttonStyle(.outlined).disabled(!settings.hasKey || test == .running)
        }
        row("Model") {
            if models.isEmpty || typingModel {
                TextField("Model", text: $settings.model, prompt: .placeholder(settings.provider == .custom ? "Model name" : settings.provider.fallbackModel))
                    .font(.app(13.5)).fieldBox().frame(width: 246)
                if !models.isEmpty { Button("Back to the list") { typingModel = false }.buttonStyle(.quiet) }
            } else {
                // Keeps a model the user typed earlier selectable even if it isn't in the live list.
                ChoiceMenu(title: "Model", current: settings.activeModel,
                           selection: Binding(get: { settings.activeModel }, set: { if $0.isEmpty { typingModel = true } else { settings.model = $0 } })) {
                    ForEach(models.contains(settings.activeModel) ? models : [settings.activeModel] + models, id: \.self) { Text($0).tag($0) }
                    Divider()
                    Text("Type a model name…").tag("")
                }
            }
        }
        row("Results", "What the palette does when a rewrite is ready.") {
            Segments(title: "Results", options: [(true, "Show 3 versions"), (false, "Replace right away")], selection: $settings.showVersions)
        }
    }

    private var keyHelp: Text {
        let link = settings.provider.keyPage.map { page in
            var link = AttributedString(settings.provider.keyLinkTitle)
            link.link = page
            link.swiftUI.font = .app(12.5, .semibold)
            link.swiftUI.foregroundColor = UI.accentText
            return Text(link)
        }
        switch test {
        case .works(let model): return Text("\(Text("Works").font(.app(12.5, .semibold)).foregroundStyle(UI.accentText)) with \(model). Kept in this Mac’s Keychain and sent only to your service.")
        case .failed(let problem):
            let problem = Text(problem).font(.app(12.5, .medium)).foregroundStyle(UI.warnText)
            return link.map { Text("\(problem) \($0)") } ?? problem
        case .running, nil:
            if settings.hasKey {
                let kept = Text("Kept in this Mac’s Keychain and sent only to \(settings.provider == .custom ? "your service" : settings.provider.label).")
                return link.map { Text("\(kept) \($0)") } ?? kept
            }
            let why = Text("Dictation works without one. A key adds cleanup and rewriting.")
            return link.map { Text("\($0). \(why)") } ?? why
        }
    }

    /// Loads the models this key can use (picking a good one only if none is chosen), then sends a tiny request.
    private func testKey() {
        guard settings.hasKey else { return }
        test = .running
        let provider = settings.provider, key = settings.apiKey
        // Switched or retyped meanwhile: the answer is about the old one, and its model would be saved for the new one.
        let isCurrent = { settings.provider == provider && settings.apiKey == key }
        Task {
            do {
                let found = try? await Rewriter.models(provider, key: key)
                guard isCurrent() else { return }
                if let found, !found.isEmpty {
                    models = found
                    if settings.model.isEmpty, !found.contains(settings.activeModel) { settings.model = found[0] }
                }
                _ = try await Rewriter.complete(system: "Reply with the single word OK.", text: "ping")
                guard isCurrent() else { return }
                test = .works(settings.offlineMode ? "Apple’s model on this Mac" : settings.activeModel)
            } catch {
                guard isCurrent() else { return }
                test = .failed(error.localizedDescription)
            }
        }
    }

    // MARK: Listening

    @ViewBuilder private var listening: some View {
        row("I speak", settings.voiceLocale == "ur-IN" ? "Understands both, even mixed in one sentence." : nil) { LanguageMenu(selection: $settings.voiceLocale) }
        row("Microphone", micHint) {
            ChoiceMenu(title: "Microphone", current: microphones.first { $0.uid == settings.micUID }?.name ?? "Automatic", selection: $settings.micUID) {
                ForEach(microphones, id: \.uid) { Text($0.name).tag($0.uid) }
            }
        }
        .onAppear { microphones = Microphones.choices() }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasConnectedNotification)
            .merge(with: NotificationCenter.default.publisher(for: AVCaptureDevice.wasDisconnectedNotification))
            .receive(on: RunLoop.main)) { _ in microphones = Microphones.choices() }
        row("Whisper mode", "Boosts a quiet voice, for open offices.") {
            Toggle("Whisper mode", isOn: $settings.boostQuietVoice).toggleStyle(.app).labelsHidden()
        }
        HStack(spacing: 14) {
            Text("Looking for cleanup, language or your style notes? They’re in Style, next to an example.")
                .font(.app(13)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Button("Open Style") { nav.styledApp = nil; Navigation.open(.style) }.buttonStyle(.outlined)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 10).fill(UI.canvas))
        .padding(.leading, 170).padding(.top, 6)
    }

    private var micHint: String {
        guard !settings.micUID.isEmpty else { return "With Bluetooth earphones in, uses the Mac’s own mic so they keep full sound quality." }
        guard let mic = Microphones.all().first(where: { $0.uniqueID == settings.micUID }) else { return "Until it’s back, the automatic one is used." }
        return Microphones.isBluetooth(mic) ? "Wait a second before you talk: Bluetooth mics start late. What you hear drops to call quality meanwhile." : "Used whenever it’s connected."
    }

    // MARK: Shortcuts

    @ViewBuilder private var shortcuts: some View {
        HStack(spacing: 14) {
            KeyCap(settings.dictationKey.label)
            VStack(alignment: .leading, spacing: 1) {
                Text(settings.tapToTalk ? "Tap and talk" : "Hold and talk").font(.app(14, .semibold))
                Text("\(settings.tapToTalk ? "Tap again to finish." : "Double-tap to go hands-free.") Add ⌃ to say what to change.")
                    .font(.app(12.5)).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Segments(title: "How to talk", options: [(false, "Hold"), (true, "Tap")], selection: $settings.tapToTalk)
            ChoiceMenu(title: "Dictation key", current: settings.dictationKey.label, selection: $settings.dictationKey) {
                ForEach(DictationKey.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.border))
        HotkeyList()
    }

    // MARK: About

    @ViewBuilder private var about: some View {
        VStack(spacing: 2) {
            Logo(size: 72).padding(.bottom, 8)
            Text("Yapsmith").font(.app(19, .semibold))
            Text("Version \(Updates.version)").foregroundStyle(UI.secondary)
            Button("Check for updates") { Task { await Updates.installLatest() } }.buttonStyle(.outlined).padding(.top, 10)
        }
        .frame(maxWidth: .infinity).padding(.top, 6).padding(.bottom, 10)
        row("Keep a log", "What Yapsmith heard, sent and got back. Includes your text, never your key.") {
            Toggle("Keep a log", isOn: $settings.devMode).toggleStyle(.app).labelsHidden()
        }
        if settings.devMode {
            row("") {
                Button("Copy log") { TextBridge.copy(Log.shareable()); HUD.copied() }
                Button("Open log") { NSWorkspace.shared.open(Log.url) } // Console shows it live
                Button("Clear") { Log.clear() }
            }
            .buttonStyle(.outlined)
        }
        row("") {
            Button("Go through setup again") { Navigation.openSetup() }
                .buttonStyle(AppButton(look: .quiet, color: UI.accentText)).padding(.leading, -8)
        }
    }

    // MARK: Rows

    private func row(_ title: String, _ help: String?, @ViewBuilder control: () -> some View) -> some View {
        row(title, help.map { Text($0) }, control: control)
    }

    private func row(_ title: String, _ help: Text? = nil, @ViewBuilder control: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 18) {
            Text(title).font(.app(13.5, .medium)).multilineTextAlignment(.trailing)
                .frame(width: 152, alignment: .trailing).frame(minHeight: 32)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) { control() }.frame(minHeight: 32)
                if let help {
                    help.font(.app(12.5)).lineSpacing(1).foregroundStyle(UI.secondary)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 370, alignment: .leading)
                }
            }
        }
    }
}
