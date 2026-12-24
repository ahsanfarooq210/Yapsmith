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
        case .start, .home: DashboardView(nav: nav, history: history, settings: settings)
        case .history: HistoryView(history: history)
        case .notes: NotesView(library: library)
        case .rewards: RewardsView(rewards: .shared)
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
                    Text("Yapsmith").fontWeight(.semibold)
                    Text("Version \(Updates.version)").font(.caption).foregroundStyle(UI.secondary)
                }
            }
            .padding(.horizontal, 6).padding(.top, 34)

            VStack(spacing: 2) {
                navRow(.home)
                navRow(.history)
                navRow(.notes, count: library.notes.count)
                navRow(.rewards)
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
