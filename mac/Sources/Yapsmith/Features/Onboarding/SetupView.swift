import AppKit
import AVFoundation
import SwiftUI

/// The first run, one step at a time: what it's for on the left, what it looks like on the right.
struct SetupView: View {
    let step: SetupStep
    @ObservedObject var settings: Settings
    @ObservedObject var nav: Navigation
    @ObservedObject var setup: Setup
    @State private var practice = ""
    @FocusState private var practicing: Bool

    var body: some View {
        VStack(spacing: 0) {
            TitleBar { steps } trailing: {
                if step != .done { Button("Finish later") { nav.setupStep = nil }.buttonStyle(.quiet) }
            }
            Group {
                if step == .done { done } else { page }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // A permission that turns on moves the guide along, so there's nothing to click on the way back.
        // Someone back to fix one permission returns to the app instead.
        .onChange(of: [step: setup.isDone(step)]) { old, new in
            guard old == [step: false], new == [step: true], [.microphone, .accessibility, .fnKey].contains(step) else { return }
            nav.setupStep = Setup.finished ? setup.missing : step.next
        }
        .onChange(of: step, initial: true) { if step == .done { Setup.finished = true } }
    }

    private var steps: some View {
        HStack(spacing: 10) {
            ForEach(SetupStep.steps) { item in
                let current = item == step, isDone = setup.isDone(item) && !current
                if item != .microphone { Line().frame(width: 18) }
                Button { nav.setupStep = item } label: {
                    HStack(spacing: 7) {
                        Group {
                            if isDone { Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy)) } else { Text("\(item.rawValue)").font(.app(11, .semibold)) }
                        }
                        .foregroundStyle(current ? UI.onAccent : isDone ? UI.accentStrong : UI.secondary)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(current ? UI.accent : isDone ? UI.heat[1] : .clear).strokeBorder(current || isDone ? .clear : UI.field))
                        Text(item.name).font(.app(13, current ? .semibold : .regular)).foregroundStyle(current ? UI.ink : UI.secondary)
                    }
                    .fixedSize().contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Step \(item.rawValue), \(item.name)\(isDone ? ", done" : "")")
                .accessibilityAddTraits(current ? .isSelected : [])
            }
        }
    }

    private var page: some View {
        HStack(spacing: 56) {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.app(28, .semibold)).tracking(-0.5).accessibilityAddTraits(.isHeader)
                Text(detail).font(.app(15)).lineSpacing(4).foregroundStyle(UI.secondary)
                HStack(spacing: 8) { actions }.padding(.top, 12)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 400, alignment: .leading)
            card
                .padding(24).frame(width: 400)
                .background(RoundedRectangle(cornerRadius: 14).fill(UI.surface).shadow(color: .black.opacity(0.08), radius: 12, y: 6))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(UI.border))
        }
        .padding(.horizontal, 40).padding(.bottom, 32)
    }

    // MARK: Words

    private var heard: Bool { !practice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var key: String { settings.dictationKey.label }

    private var title: String {
        switch step {
        case .microphone: "Let it hear you"
        case .accessibility: "Let it type for you"
        case .fnKey: settings.dictationKey == .fn ? "Free up the fn key" : "Your key is \(key)"
        case .tryIt: heard ? "It heard you" : "\(settings.dictationHint.capitalizedFirst) and say hello"
        case .aiKey, .done: "Want it tidied up?"
        }
    }

    private var detail: String {
        switch step {
        case .microphone: "Your voice is turned into text on this Mac. The sound never leaves it."
        case .accessibility: "Yapsmith types where your cursor is and reads only the text you select. macOS calls this Accessibility."
        case .fnKey: settings.dictationKey != .fn ? "fn can stay as it is. You can pick another key in Settings, under Shortcuts."
            : setup.isDone(.fnKey) ? "fn is yours for talking." : "Right now fn opens the emoji picker. Set it to do nothing, and it’s yours for talking."
        case .tryIt: heard ? "That works in every app: click where you want to type, \(settings.dictationHint) and talk."
            : "\(settings.tapToTalk ? "Tap again" : "Let go") when you’re done.\(SpeechEngine.isOld ? " macOS’s own Dictation has to be on, in System Settings › Keyboard." : " Say it in English, Urdu, or both at once.")"
        case .aiKey, .done: "A free key removes “um”s, fixes take-backs and unlocks rewriting. It takes about a minute, and you can skip it."
        }
    }

    @ViewBuilder private var actions: some View {
        let next = Button("Continue") { nav.setupStep = step.next }.buttonStyle(AppButton(height: 36))
            .keyboardShortcut(step == .tryIt ? nil : .defaultAction) // Return starts a new line in the practice box
        switch step {
        case .microphone:
            if setup.isDone(step) { next } else {
                Button(setup.needsSpeechAccess ? "Allow Speech Recognition" : "Allow the microphone") {
                    if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                        Task { // the next check picks it up
                            if await AVCaptureDevice.requestAccess(for: .audio) { _ = await SpeechEngine.requestAccess() }
                        }
                    } else if setup.needsSpeechAccess, SpeechEngine.canAsk {
                        Task { _ = await SpeechEngine.requestAccess() }
                    } else {
                        step.openSystemSettings()
                    }
                }
                .buttonStyle(AppButton(height: 36)).keyboardShortcut(.defaultAction)
            }
        case .accessibility:
            if setup.isDone(step) { next } else {
                Button("Open System Settings") {
                    _ = TextBridge.isTrusted(prompt: true) // puts Yapsmith in the list
                    step.openSystemSettings()
                }
                .buttonStyle(AppButton(height: 36)).keyboardShortcut(.defaultAction)
            }
        case .fnKey:
            if setup.isDone(step) { next } else {
                Button("Open Keyboard settings") { step.openSystemSettings() }.buttonStyle(AppButton(height: 36)).keyboardShortcut(.defaultAction)
                Button("I’ve done it") { setup.fnMarkedDone = true }.buttonStyle(AppButton(look: .quiet, height: 36, color: UI.ink))
            }
        case .tryIt:
            if heard {
                next
                Button("Say another") { practice = ""; practicing = true }.buttonStyle(AppButton(look: .quiet, height: 36, color: UI.ink))
            } else {
                Text("I speak").foregroundStyle(UI.secondary)
                LanguageMenu(selection: $settings.voiceLocale)
                Button("Skip") { nav.setupStep = step.next }.buttonStyle(AppButton(look: .quiet, height: 36))
            }
        case .aiKey, .done:
            Button("Finish") { nav.setupStep = .done }.buttonStyle(AppButton(height: 36)).keyboardShortcut(.defaultAction).disabled(!settings.hasKey)
            Button("Skip, just dictate") { nav.setupStep = .done }.buttonStyle(AppButton(look: .quiet, height: 36, color: UI.ink))
        }
    }

    // MARK: Pictures

    @ViewBuilder private var card: some View {
        switch step {
        case .microphone:
            VStack(spacing: 18) {
                WaveBars(heights: WaveBars.long, width: 3, spacing: 5, animated: true).frame(height: 114)
                Text("macOS will ask\(SpeechEngine.isOld ? ", for the microphone and for speech" : ""). Choose \(Text("Allow").font(.app(14, .semibold)).foregroundStyle(UI.ink)).").font(.app(14)).foregroundStyle(UI.secondary)
            }
            .frame(maxWidth: .infinity)
        case .accessibility:
            VStack(alignment: .leading, spacing: 14) {
                Text("Privacy & Security › Accessibility").font(.app(12.5, .medium)).foregroundStyle(UI.secondary)
                HStack(spacing: 14) {
                    Logo(size: 32)
                    Text("Yapsmith").font(.app(14.5, .semibold))
                    Spacer()
                    Capsule().fill(UI.accent).frame(width: 40, height: 24)
                        .overlay(alignment: .trailing) { Circle().fill(UI.onAccent).padding(3) }
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 16).padding(.vertical, 14)
                .background(RoundedRectangle(cornerRadius: 10).fill(UI.canvas))
                Text("Turn this on and come back. This page moves on by itself when it’s on.")
                    .font(.app(14)).lineSpacing(3).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
            }
        case .fnKey:
            VStack(spacing: 22) {
                HStack(spacing: 10) {
                    keyPicture("fn", lit: true)
                    ForEach(["⌃", "⌥", "⌘"], id: \.self) { keyPicture($0, lit: false) }
                }
                .accessibilityHidden(true)
                if !setup.isDone(.fnKey) {
                    HStack {
                        Text("Press \(Image(systemName: "globe")) key to")
                        Spacer()
                        HStack(spacing: 8) { Text("Do Nothing").font(.app(14, .semibold)); Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)) }
                            .padding(.horizontal, 12).frame(height: 32)
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(UI.field))
                    }
                    .font(.app(14))
                }
            }
        case .tryIt:
            VStack(alignment: .leading, spacing: 12) {
                TextEditor(text: $practice)
                    .font(.app(17, for: practice)).lineSpacing(4).foregroundStyle(UI.ink).tint(UI.accent).scrollContentBackground(.hidden)
                    .focused($practicing)
                    .padding(.horizontal, -5)
                    .overlay(alignment: .topLeading) {
                        if practice.isEmpty { Text("Your words land here.").font(.app(17)).foregroundStyle(UI.secondary).allowsHitTesting(false) }
                    }
                    .frame(height: 104)
                    .accessibilityLabel("Practice box")
                if heard {
                    Label("It works", systemImage: "checkmark").font(.app(14, .semibold)).foregroundStyle(UI.accentText).frame(height: 64)
                } else {
                    HStack(spacing: 16) {
                        keyPicture(key, lit: true)
                        Text(settings.tapToTalk ? "Tap it and talk" : "Hold it down and talk").font(.app(15, .medium))
                    }
                }
            }
            .onAppear { practicing = true }
        case .aiKey, .done:
            VStack(alignment: .leading, spacing: 10) {
                Text("\(Text("um so").strikethrough()) tell them it’s at \(Text("3 no wait").strikethrough()) 4 tomorrow").font(.app(14)).foregroundStyle(UI.secondary)
                Line()
                Text("Tell them it’s at 4 tomorrow.").font(.app(14.5, .medium)).padding(.bottom, 14)
                Segments(title: "Service", options: Provider.free.map { ($0, $0.label) }, selection: $settings.provider)
                Text(settings.provider.hint).font(.app(13)).foregroundStyle(UI.secondary)
                SecureField("\(settings.provider.label) API key", text: $settings.apiKey, prompt: .placeholder("Paste your \(settings.provider.label) key"))
                    .font(.app(13.5)).fieldBox(height: 40)
                if let page = settings.provider.keyPage {
                    Link(settings.provider.keyLinkTitle, destination: page).font(.app(13.5, .semibold)).foregroundStyle(UI.accentText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func keyPicture(_ label: String, lit: Bool) -> some View {
        HStack(alignment: .bottom) {
            if lit, label == "fn" { Image(systemName: "globe").font(.system(size: 14)) }
            Spacer(minLength: 0)
            Text(label).font(.app(15, .medium)).lineLimit(1).fixedSize()
        }
        .foregroundStyle(lit ? UI.onAccent : UI.secondary)
        .padding(.horizontal, 11).padding(.bottom, 9)
        .frame(width: lit ? 84 : 72, height: 64, alignment: .bottom)
        .background(RoundedRectangle(cornerRadius: 10).fill(lit ? UI.accent : UI.canvas).strokeBorder(lit ? .clear : UI.border))
    }

    // MARK: The end

    private var done: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("You’re all set").font(.app(28, .semibold)).tracking(-0.5).accessibilityAddTraits(.isHeader)
            Text("Close this window. Yapsmith stays in the menu bar and works in every app.")
                .font(.app(15)).lineSpacing(4).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8).padding(.bottom, 20)
            ForEach([(key, settings.tapToTalk ? "Tap and talk" : "Hold and talk")] + (settings.tapToTalk ? [] : [("\(key) \(key)", "Go hands-free")])
                    + [(hotkey("palette"), "Rewrite what you select"), ("\(key) ⌃", "Say what to change"),
                       (hotkey("pasteLast"), "Paste your last dictation"), (hotkey("writeIn"), "Switch the language it writes")], id: \.1) { keys, what in
                Line()
                HStack { Text(what).font(.app(14)); Spacer(); KeyCap(keys) }.frame(height: 42)
            }
            Line()
            Button("Open the Journal") { nav.setupStep = nil; nav.tab = .journal }.buttonStyle(AppButton(height: 36)).keyboardShortcut(.defaultAction).padding(.top, 22)
        }
        .frame(width: 420)
    }

    private func hotkey(_ id: String) -> String { Hotkeys.shortcut(id).label }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
