import SwiftUI

/// The "I speak" choice, on Home, in Get started and in Settings.
struct LanguagePicker: View {
    @Binding var selection: String
    @State private var offered: Set<String>? // nil until checked; Apple's list differs by Mac

    var body: some View {
        Picker("I speak", selection: $selection) {
            ForEach(Dictation.languages, id: \.0) { code, name in
                let missing = offered.map { !$0.contains(code) } ?? false
                Text(missing ? "\(name) (not on this Mac)" : name).tag(code).selectionDisabled(missing)
            }
        }
        .task { offered = await Dictation.offeredLanguages() }
    }
}
