import SwiftUI

/// Every app on this Mac, to pick the one to add. The ones already dictated into come first.
struct AppPicker: View {
    @ObservedObject var installed: InstalledApps
    @ObservedObject var library: Library
    /// Apps dictated into, most used first.
    let used: [String]
    let pick: (InstalledApp) -> Void
    @State private var search = ""
    @FocusState private var searching: Bool

    var body: some View {
        let found = InstalledApps.matching(search, in: installed.apps)
        let recent = search.isEmpty ? used.compactMap { name in found.first { $0.name == name && library.style(for: name) == nil } }.prefix(4) : []
        VStack(alignment: .leading, spacing: 8) {
            TextField("Search apps", text: $search, prompt: .placeholder("Search apps"))
                .font(.app(13.5, for: search)).focused($searching).fieldBox()
                .onSubmit { if let first = found.first { pick(first) } }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    if !recent.isEmpty {
                        heading("Apps you’ve talked in")
                        ForEach(recent) { row($0) }
                        heading("All apps").padding(.top, 8)
                    }
                    ForEach(found.filter { !recent.contains($0) }) { row($0) }
                    if found.isEmpty {
                        Text(installed.apps.isEmpty ? "Looking for your apps…" : "No app on this Mac is called “\(search)”.")
                            .font(.app(13)).foregroundStyle(UI.secondary).padding(8)
                    }
                }
            }
            .frame(height: 330)
        }
        .padding(10).frame(width: 300)
        .foregroundStyle(UI.ink)
        .task { await installed.load() }
        .onAppear { searching = true }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.app(12.5)).foregroundStyle(UI.secondary).padding(.horizontal, 8).padding(.bottom, 3).accessibilityAddTraits(.isHeader)
    }

    private func row(_ app: InstalledApp) -> some View {
        let added = library.style(for: app.name) != nil
        return Button { pick(app) } label: {
            HStack(spacing: 10) {
                AppIcon(name: app.name, size: 22)
                Text(app.title).font(.app(13.5, .medium, for: app.title)).lineLimit(1)
                Spacer(minLength: 0)
                if added { Text("Added").font(.app(12)).foregroundStyle(UI.secondary) }
            }
            .padding(.horizontal, 8).frame(height: 36).contentShape(Rectangle())
        }
        .buttonStyle(MenuRowStyle())
        .accessibilityLabel(added ? "\(app.title), already added" : "Add \(app.title)")
    }
}
