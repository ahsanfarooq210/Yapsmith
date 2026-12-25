import AppKit
import Combine

enum HomeTab: String, CaseIterable {
    case journal = "Journal", style = "Style", words = "Words"
}

@MainActor
final class Navigation: ObservableObject {
    static let shared = Navigation()
    @Published var tab = HomeTab.journal
    @Published var setupStep: SetupStep? // the setup guide covers the window while this is set
    @Published var settingsPage = SettingsPage.general
    @Published var styledApp: AppStyle.ID? // the app Style shows; nil is Everywhere

    /// Opens the Settings window on one of its pages.
    static func openSettings(_ page: SettingsPage) { (NSApp.delegate as? AppDelegate)?.showSettings(page) }
    /// Brings the main window forward on the setup guide.
    static func openSetup() { (NSApp.delegate as? AppDelegate)?.showSetup(.microphone) }
    /// Brings the main window forward on one of its tabs.
    static func open(_ tab: HomeTab) { (NSApp.delegate as? AppDelegate)?.showHome(tab) }
}
