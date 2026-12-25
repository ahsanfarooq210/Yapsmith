import SwiftUI

/// The main window: three tabs, or the setup guide on the first run.
struct MainView: View {
    @ObservedObject var nav: Navigation
    @ObservedObject var history: History
    @ObservedObject var settings: Settings
    @ObservedObject var library = Library.shared
    @ObservedObject var setup = Setup.shared

    var body: some View {
        Group {
            if let step = nav.setupStep {
                SetupView(step: step, settings: settings, nav: nav, setup: setup)
            } else {
                VStack(spacing: 0) {
                    TitleBar { tabs } trailing: { status }
                    if let missing = setup.missing {
                        Notice(symbol: "exclamationmark.circle", text: missing.problem, button: "Fix it", warns: true) { nav.setupStep = missing }
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(UI.canvas).overlay(alignment: .bottom) { Line() }
                    }
                    switch nav.tab {
                    case .journal: JournalView(history: history, library: library, settings: settings)
                    case .style: StyleView(library: library, history: history, settings: settings, nav: nav)
                    case .words: WordsView(library: library)
                    }
                }
            }
        }
        .font(.app(13.5)).foregroundStyle(UI.ink).tint(UI.accent)
        .background(UI.surface)
        .ignoresSafeArea() // the title bar is ours; the window's traffic lights sit over it
        .frame(minWidth: 900, minHeight: 620)
        .task { await setup.watch() }
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(HomeTab.allCases, id: \.self) { tab in
                let selected = nav.tab == tab
                Button { nav.tab = tab } label: {
                    Text(tab.rawValue).font(.app(13.5, selected ? .semibold : .medium))
                        .foregroundStyle(selected ? UI.ink : UI.secondary)
                        .padding(.horizontal, 14).frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 8).fill(selected ? UI.select : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var status: some View {
        HStack(spacing: 2) {
            LanguageMenu(selection: $settings.voiceLocale, inTitleBar: true).help("The language you speak")
            Button { Navigation.openSettings(.ai) } label: {
                HStack(spacing: 6) {
                    Circle().fill(settings.canRewrite ? UI.accent : UI.warnText).frame(width: 6, height: 6)
                    Text(settings.offlineMode ? "Offline" : settings.hasKey ? settings.provider.label : "No AI key")
                }
            }
            .buttonStyle(AppButton(look: .quiet, color: settings.canRewrite ? UI.ink : UI.warnText))
            .help(settings.canRewrite ? settings.aiLabel : "Dictation works. Cleanup and rewriting need a free key.")
            .accessibilityLabel(settings.canRewrite ? "AI: \(settings.aiLabel)" : "No AI key, dictation only")
            IconButton("gearshape", "Settings", size: 32) { Navigation.openSettings(.general) }
        }
    }
}

/// The strip across the top of the window, as tall as a title bar with a toolbar: room for the traffic lights on the
/// left, something centered, something on the right.
struct TitleBar<Center: View, Trailing: View>: View {
    static var height: CGFloat { 52 }
    @ViewBuilder var center: Center
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ZStack {
            center
            trailing.frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity).frame(height: Self.height)
        .background(UI.canvas)
        .overlay(alignment: .bottom) { Line() }
    }
}
