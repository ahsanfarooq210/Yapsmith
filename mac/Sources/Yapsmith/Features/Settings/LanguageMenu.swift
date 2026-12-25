import SwiftUI

/// The "I speak" choice: in the title bar, the setup guide and Settings.
struct LanguageMenu: View {
    @Binding var selection: String
    var inTitleBar = false
    @State private var offered: Set<String>? // nil until checked; Apple's list differs by Mac

    var body: some View {
        ChoiceMenu(title: "I speak", current: Dictation.languages.first { $0.0 == selection }?.1 ?? selection,
                   selection: $selection, symbol: inTitleBar ? "mic" : nil, bare: inTitleBar) {
            ForEach(Dictation.languages, id: \.0) { code, name in
                let missing = offered.map { !$0.contains(code) } ?? false
                Text(missing ? "\(name) (not on this Mac)" : name).tag(code).selectionDisabled(missing)
            }
        }
        .task { offered = await Dictation.offeredLanguages() }
    }
}
