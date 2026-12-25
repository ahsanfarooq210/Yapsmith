import AppKit
import SwiftUI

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
                GetStartedView(settings: settings, nav: nav, setup: setup)
            } else {
                HStack(spacing: 0) {
                    sidebar
                    page.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .font(.app(13)).foregroundStyle(UI.ink)
        .background(UI.surface)
        .ignoresSafeArea() // the window's traffic lights sit over the sidebar
        .tint(UI.accent)
        .frame(minWidth: 900, minHeight: 620)
        .task { await setup.watch() }
    }

    @ViewBuilder private var page: some View {
        switch nav.tab ?? .home {
        case .start, .home: DashboardView(nav: nav, history: history, settings: settings)
        case .history: HistoryView(history: history)
        case .notes: NotesView(library: library)
        case .dictionary: DictionaryView(library: library)
        case .snippets: SnippetsView(library: library)
        case .styles: StylesView(library: library, history: history)
        case .settings: SettingsView(settings: settings, setup: setup)
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                Logo(size: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Yapsmith").font(.app(16, .bold)).tracking(-0.16)
                    Text("Version \(Updates.version)").font(.app(12)).foregroundStyle(UI.secondary)
                }
            }
            .padding(.horizontal, 6).padding(.top, 46)

            VStack(spacing: 2) {
                navRow(.home)
                navRow(.history)
                navRow(.notes, count: library.notes.count)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Library").font(.app(12, .semibold)).foregroundStyle(UI.secondary).padding(.horizontal, 10).padding(.bottom, 5)
                navRow(.dictionary, count: library.words.count)
                navRow(.snippets, count: library.snippets.count)
                navRow(.styles, count: library.styles.count)
            }
            Spacer(minLength: 0)
            if let next = setup.next { setupCard(next) }
            VStack(alignment: .leading, spacing: 6) {
                navRow(.settings)
                HStack(spacing: 8) {
                    Circle().fill(settings.canRewrite ? UI.accent : UI.warnText).frame(width: 7, height: 7)
                    Text(settings.canRewrite ? settings.aiLabel : "Dictation only · no AI key")
                        .lineLimit(1).truncationMode(.middle)
                }
                .font(.app(12)).foregroundStyle(UI.secondary).padding(.horizontal, 10)
            }
        }
        .padding(.horizontal, 12).padding(.bottom, 14)
        .frame(width: 224)
        .frame(maxHeight: .infinity)
        .background(UI.canvas)
    }

    private func navRow(_ tab: HomeTab, count: Int? = nil) -> some View {
        let selected = nav.tab == tab
        return Button { nav.tab = tab } label: {
            HStack(spacing: 10) {
                Image(systemName: tab.symbol).font(.system(size: 14, weight: .medium)).frame(width: 18)
                    .foregroundStyle(selected ? UI.accentStrong : UI.secondary)
                Text(tab.rawValue).font(.app(14, selected ? .bold : .medium))
                Spacer()
                if let count { Text("\(count)").font(.app(12, selected ? .bold : .regular)).foregroundStyle(selected ? UI.accentStrong : UI.secondary) }
            }
            .foregroundStyle(selected ? UI.accentStrong : UI.ink)
            .padding(.horizontal, 10).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 8).fill(selected ? UI.control : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func setupCard(_ next: SetupStep) -> some View {
        let done = setup.doneCount, total = SetupStep.allCases.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Finish setup").font(.app(14, .bold))
                Spacer()
                Text("\(done) of \(total)").font(.app(12)).foregroundStyle(UI.secondary)
            }
            // Drawn by hand: the system bar turns grey whenever the window isn't focused.
            Capsule().fill(UI.control).frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { bar in Capsule().fill(UI.accent).frame(width: bar.size.width * CGFloat(done) / CGFloat(total)) }
                }
                .accessibilityElement().accessibilityLabel("\(done) of \(total) steps done")
            Text(next.hint).font(.app(12)).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
            Button { nav.tab = .start } label: { Text("Continue setup").frame(maxWidth: .infinity) }
                .buttonStyle(CapsuleButton(height: 30))
        }
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 14).fill(UI.surface))
    }
}
