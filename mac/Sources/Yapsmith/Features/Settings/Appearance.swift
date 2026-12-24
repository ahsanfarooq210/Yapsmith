import AppKit

enum Appearance: String, CaseIterable {
    case system = "System", light = "Light", dark = "Dark"

    @MainActor func apply() {
        NSApp?.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}
