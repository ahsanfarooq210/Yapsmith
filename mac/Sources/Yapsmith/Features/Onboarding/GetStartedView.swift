import AppKit
import AVFoundation
import SwiftUI

/// First-run guide: each setup step with a live check, so a new user knows what's left and how to use Yapsmith.
struct GetStartedView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var nav: Navigation
    @ObservedObject var setup: Setup
    @State private var practice = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 12) {
                    progress.padding(.top, 14).padding(.bottom, 8)
                    ForEach(SetupStep.allCases) { step($0) }
                    tryIt.padding(.top, 6)
                    Button("Go to Yapsmith") { nav.tab = .home }
                        .buttonStyle(CapsuleButton(height: 38))
                        .keyboardShortcut(.defaultAction)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 4)
                }
                .frame(width: 580)
                .padding(.bottom, 40)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Logo(size: 52)
                Text("Set up Yapsmith").font(.app(32, .bold)).tracking(-0.64).accessibilityAddTraits(.isHeader)
            }
            Text("Hold \(Text.key("fn")) to dictate in any app. Select text and press \(Text.key("⌥2")) to rewrite it. Five steps and you're ready.")
                .font(.app(15, .medium)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(UI.ink)
        .frame(width: 580, alignment: .leading)
        .padding(.top, 40)
        .frame(maxWidth: .infinity)
        .frame(height: 270, alignment: .top)
        .overlay(alignment: .topTrailing) {
            Button { nav.tab = .home } label: {
                Text("Skip for now").font(.app(13, .semibold)).foregroundStyle(UI.ink).contentShape(Rectangle())
            }
            .buttonStyle(.plain).padding(.horizontal, 20).padding(.top, 14)
        }
        .background { Hills() }
        .background(UI.sky)
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(setup.doneCount) of \(SetupStep.allCases.count) done").font(.app(14, .semibold))
            HStack(spacing: 5) {
                ForEach(SetupStep.allCases) { step in
                    Capsule().fill(step.rawValue <= setup.doneCount ? UI.accent : UI.control).frame(height: 7)
                }
            }
            .accessibilityHidden(true)
        }
    }

    private var tryIt: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                SectionTitle("Try it")
                Text("Click in the box, hold \(Text.key("fn")), say a sentence, then let go.").font(.app(14)).foregroundStyle(UI.secondary)
            }
            TextEditor(text: $practice)
                .font(.app(15, for: practice)).foregroundStyle(UI.ink).tint(UI.accent).scrollContentBackground(.hidden)
                .padding(8).frame(height: 70)
                .background(RoundedRectangle(cornerRadius: 12).fill(UI.surface))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.field))
                .accessibilityLabel("Practice box")
            FlowLayout(spacing: 12) {
                tip("fn fn", "hands-free")
                tip("⌥2", "rewrite a selection")
                tip("fn ⌃", "say what to change")
                tip("⌥1", "paste last dictation")
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 18).fill(UI.canvas))
    }

    /// Done steps collapse to a line; the rest show what to do, the next one highlighted.
    @ViewBuilder
    private func step(_ step: SetupStep) -> some View {
        if setup.isDone(step) {
            HStack(spacing: 14) {
                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(UI.onAccent)
                    .frame(width: 28, height: 28).background(Circle().fill(UI.accent))
                    .accessibilityLabel("Done")
                Text(step.title).font(.app(14, .semibold))
                Spacer()
                if step == .language {
                    LanguageMenu(selection: $settings.voiceLocale)
                } else {
                    Text("Done").font(.app(13, .semibold)).foregroundStyle(UI.accentStrong)
                }
            }
            .frame(minHeight: 32)
            .padding(.horizontal, 18).padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 16).fill(UI.tint))
        } else {
            let isNext = setup.next == step
            HStack(alignment: .top, spacing: 14) {
                Text("\(step.rawValue)").font(.app(13, .bold))
                    .foregroundStyle(isNext ? UI.onAccent : UI.secondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(isNext ? UI.accent : .clear))
                    .overlay(Circle().strokeBorder(isNext ? .clear : UI.field, lineWidth: 1.5))
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 8) {
                            Text(step.title).font(.app(15, .bold))
                            if step == .aiKey { Tag(text: "Optional") }
                        }
                        Text(step.detail).font(.app(14)).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    action(step)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 16).fill(UI.surface))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(isNext ? UI.accent : UI.border, lineWidth: isNext ? 2 : 1))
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
            .buttonStyle(.filled)
        case .microphone:
            Button("Allow") {
                if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                    Task { _ = await AVCaptureDevice.requestAccess(for: .audio) } // the next check picks it up
                } else {
                    open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
                }
            }
            .buttonStyle(.filled)
        case .fnKey:
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text("Press")
                    Image(systemName: "globe").accessibilityLabel("globe")
                    Text("key to")
                    Image(systemName: "arrow.right").foregroundStyle(UI.secondary).accessibilityHidden(true)
                    Text("Do Nothing").font(.app(13, .semibold))
                        .padding(.horizontal, 10).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 7).fill(UI.surface))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(UI.field))
                }
                .font(.app(13))
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 12).fill(UI.subtle))
                HStack(spacing: 8) {
                    Button("Open Keyboard settings") { open("x-apple.systempreferences:com.apple.Keyboard-Settings.extension") }
                        .buttonStyle(.filled)
                    Button("I've done it") { setup.fnMarkedDone = true }.buttonStyle(.outlined)
                }
                Text("This ticks itself off when Yapsmith sees the change.").font(.app(13)).foregroundStyle(UI.secondary)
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
                HStack(spacing: 12) {
                    SecureField("\(settings.provider.name) API key", text: $settings.apiKey, prompt: .placeholder("Paste your \(settings.provider.name) key"))
                        .labelsHidden().fieldBox()
                    if let page = settings.provider.keyPage {
                        Link("Get a free key", destination: page).font(.app(13, .bold)).underline().foregroundStyle(UI.accentText)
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
