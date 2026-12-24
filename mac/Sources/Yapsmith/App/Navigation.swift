import Combine

enum HomeTab: String, CaseIterable, Identifiable {
    case start = "Get started", home = "Home", history = "History", notes = "Notes", rewards = "Rewards", dictionary = "Dictionary", snippets = "Snippets", styles = "App styles", settings = "Settings"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .start: "checklist"
        case .home: "house"
        case .history: "clock"
        case .notes: "note.text"
        case .rewards: "rosette"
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
    @Published var historyEntry: HistoryEntry.ID? // the entry History shows in detail
}
