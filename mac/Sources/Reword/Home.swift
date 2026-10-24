import AppKit
import SwiftUI

enum HomeTab: String, CaseIterable, Identifiable {
    case start = "Get started", home = "Home", history = "History", dictionary = "Dictionary", snippets = "Snippets", styles = "App styles", settings = "Settings"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .start: "checklist"
        case .home: "house"
        case .history: "clock"
        case .dictionary: "character.book.closed"
        case .snippets: "text.badge.plus"
        case .styles: "square.grid.2x2"
        case .settings: "slider.horizontal.3"
        }
    }
}

@MainActor
final class Navigation: ObservableObject {
    static let shared = Navigation()
    @Published var tab: HomeTab? = .home
    @Published var settingsPage = SettingsPage.general
}

struct HomeView: View {
    @ObservedObject var nav: Navigation
    @ObservedObject var history: History
    @ObservedObject var settings: Settings
    @ObservedObject var library = Library.shared
    @ObservedObject var setup = Setup.shared

    var body: some View {
        Group {
            if nav.tab == .start {
                // First run: a focused page, no sidebar.
                GetStartedView(settings: settings, nav: nav, setup: setup).panel()
            } else {
                HStack(spacing: 8) {
                    sidebar
                    page.frame(maxWidth: .infinity, maxHeight: .infinity).panel()
                }
            }
        }
        .padding(8)
        .background(UI.canvas)
        .ignoresSafeArea() // the window's traffic lights sit over the sidebar
        .tint(UI.accentText)
        .frame(minWidth: 900, minHeight: 620)
        .task { await setup.watch() }
    }

    @ViewBuilder private var page: some View {
        switch nav.tab ?? .home {
        case .start, .home: DashboardView(nav: nav, history: history, settings: settings, library: library)
        case .history: HistoryView(history: history)
        case .dictionary: DictionaryView(library: library)
        case .snippets: SnippetsView(library: library)
        case .styles: StylesView(library: library, history: history)
        case .settings: SettingsView(settings: settings, setup: setup)
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Reword").fontWeight(.semibold)
                    Text("Version \(Updates.version)").font(.caption).foregroundStyle(UI.secondary)
                }
            }
            .padding(.horizontal, 6).padding(.top, 34)

            VStack(spacing: 2) {
                navRow(.home)
                navRow(.history)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Library").font(.caption.weight(.medium)).foregroundStyle(UI.tertiary).padding(.horizontal, 10).padding(.bottom, 4)
                navRow(.dictionary, count: library.words.count)
                navRow(.snippets, count: library.snippets.count)
                navRow(.styles, count: library.styles.count)
            }
            Spacer(minLength: 0)
            if let next = setup.next { setupCard(next) }
            VStack(alignment: .leading, spacing: 2) {
                navRow(.settings)
                HStack(spacing: 8) {
                    Circle().fill(settings.canRewrite ? UI.ok : UI.warnText).frame(width: 7, height: 7)
                    Text(settings.canRewrite ? settings.aiLabel : "Dictation only · no AI key")
                        .lineLimit(1).truncationMode(.middle)
                }
                .font(.caption).foregroundStyle(UI.secondary).padding(.horizontal, 10).padding(.vertical, 2)
            }
        }
        .padding(.horizontal, 2).padding(.bottom, 4)
        .frame(width: 216)
    }

    private func navRow(_ tab: HomeTab, count: Int? = nil) -> some View {
        let selected = nav.tab == tab
        return Button { nav.tab = tab } label: {
            HStack(spacing: 10) {
                Image(systemName: tab.symbol).frame(width: 18)
                Text(tab.rawValue)
                Spacer()
                if let count { Text("\(count)").font(.caption).foregroundStyle(UI.tertiary) }
            }
            .fontWeight(selected ? .medium : .regular)
            .foregroundStyle(selected ? UI.ink : UI.nav)
            .padding(.horizontal, 10).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8).fill(selected ? UI.surface : .clear)
                .shadow(color: .black.opacity(selected ? 0.07 : 0), radius: 1, y: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func setupCard(_ next: SetupStep) -> some View {
        let done = setup.doneCount, total = SetupStep.allCases.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Finish setup").font(.callout.weight(.semibold))
                Spacer()
                Text("\(done) of \(total)").font(.caption).foregroundStyle(UI.secondary)
            }
            // Drawn by hand: the system bar turns grey whenever the window isn't focused.
            Capsule().fill(UI.track).frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { bar in Capsule().fill(UI.accent).frame(width: bar.size.width * CGFloat(done) / CGFloat(total)) }
                }
                .accessibilityElement().accessibilityLabel("\(done) of \(total) steps done")
            Text(next.hint).font(.caption).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
            Button { nav.tab = .start } label: { Text("Continue setup").frame(maxWidth: .infinity) }
        }
        .card(padding: 12)
    }
}


// MARK: Home

struct DashboardView: View {
    @ObservedObject var nav: Navigation
    @ObservedObject var history: History
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    @State private var filter = HistoryFilter.all

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .bottom, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(greeting).font(.system(size: 26, weight: .semibold))
                        Text("Hold \(Text.key("fn")) and talk to type anywhere. Select text and press \(Text.key("⌥2")) to rewrite it.")
                            .foregroundStyle(UI.secondary)
                    }
                    Spacer(minLength: 0)
                    Menu {
                        LanguagePicker(selection: $settings.voiceLocale).pickerStyle(.inline)
                    } label: {
                        Label(Dictation.languages.first { $0.0 == settings.voiceLocale }?.1 ?? settings.voiceLocale, systemImage: "mic")
                    }
                    .fixedSize()
                    .help("The language you speak")
                }

                stats

                Columns(sideWidth: 260) {
                    recent
                } side: {
                    VStack(alignment: .leading, spacing: 16) {
                        shortcuts
                        dictionary
                    }
                }
            }
            .pagePadding()
            .frame(maxWidth: 1040, alignment: .leading)
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }

    private var stats: some View {
        let streak = history.streak
        let saved = Duration.seconds(history.timeSaved).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        return HStack(spacing: 1) {
            stat("Today", "\(history.today)", streak > 1 ? "\(streak) days in a row" : "rewrites and dictations")
            stat("This week", "\(history.thisWeek)", "\(history.entries.count) in total")
            stat("Words spoken", history.wordsSpoken.formatted(), history.wordsPerMinute.map { "\($0) words a minute" } ?? "hold fn to start")
            stat("Time saved", saved, "vs typing at 40 words a minute")
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(UI.border)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.border))
    }

    private func stat(_ title: String, _ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.callout).foregroundStyle(UI.secondary)
            Text(value).font(.system(size: 24, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
            Text(caption).font(.callout).foregroundStyle(UI.secondary).lineLimit(1)
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(UI.surface)
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("Recent").font(.headline)
                Spacer()
                Picker("Show", selection: $filter) {
                    ForEach(HistoryFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                if !history.entries.isEmpty { Button("See all") { nav.tab = .history }.buttonStyle(.link).foregroundStyle(UI.accentText) }
            }
            .padding(.bottom, 6)
            let shown = Array(filter.apply(history.entries).prefix(5))
            if history.entries.isEmpty {
                emptyState.padding(.top, 8)
            } else if shown.isEmpty {
                Text("Nothing here yet.").foregroundStyle(UI.tertiary).padding(.vertical, 14)
            } else {
                ForEach(DayGroup.split(shown)) { group in
                    Text(group.title).font(.caption.weight(.medium)).foregroundStyle(UI.tertiary).padding(.top, 10)
                    ForEach(group.entries) { entry in
                        RecentRow(entry: entry)
                        if entry.id != group.entries.last?.id { Rectangle().fill(UI.divider).frame(height: 1) }
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Rewrite your first message").font(.system(size: 15, weight: .semibold))
            Text("Hold fn and talk in any app, or select some text in Slack, WhatsApp or Mail and press ⌥2. It all shows up here.")
                .foregroundStyle(UI.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.field, style: StrokeStyle(lineWidth: 1, dash: [5])))
    }

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Shortcuts").font(.headline)
            shortcut("Rewrite palette", Hotkeys.shortcut("palette").label)
            shortcut("Rephrase", Hotkeys.shortcut("rephrase").label)
            shortcut("Shorten", Hotkeys.shortcut("shorten").label)
            shortcut("Formalize", Hotkeys.shortcut("formalize").label)
            Rectangle().fill(UI.divider).frame(height: 1)
            shortcut("Dictate", "hold fn")
            shortcut("Hands-free", "fn fn")
            shortcut("Voice command", "fn ⌃")
            shortcut("Paste last dictation", Hotkeys.shortcut("pasteLast").label)
            shortcut("Undo a rewrite", "⌘Z")
            Button("Change shortcuts") { nav.tab = .settings }.buttonStyle(.link).foregroundStyle(UI.accentText).padding(.top, 2)
        }
        .card(padding: 16)
    }

    private func shortcut(_ title: String, _ keys: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            KeyCap(keys)
        }
    }

    private var dictionary: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Always spelled right").font(.headline)
            if library.words.isEmpty {
                Text("Names and words Reword should always hear and spell right.").font(.callout).foregroundStyle(UI.secondary)
            } else {
                FlowLayout(spacing: 6) {
                    ForEach(library.words.prefix(3), id: \.self) { Tag(text: $0) }
                    if library.words.count > 3 { Tag(text: "+\(library.words.count - 3)") }
                }
            }
            Button("Add a word") { nav.tab = .dictionary }.buttonStyle(.link).foregroundStyle(UI.accentText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 16)
    }
}

private struct RecentRow: View {
    let entry: HistoryEntry

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            AppIcon(name: entry.app, size: 32)
            VStack(alignment: .leading, spacing: 4) {
                ChangeText(original: entry.original, result: entry.result)
                Text(entry.meta).font(.caption).foregroundStyle(UI.tertiary)
            }
            Spacer(minLength: 8)
            Button { TextBridge.copy(entry.result) } label: {
                Image(systemName: "doc.on.doc").frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(UI.tertiary)
            .help("Copy result").accessibilityLabel("Copy result")
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contextMenu {
            Button("Copy result") { TextBridge.copy(entry.result) }
            Button("Copy original") { TextBridge.copy(entry.original) }
        }
    }
}
