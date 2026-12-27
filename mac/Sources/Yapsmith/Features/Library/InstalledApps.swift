import AppKit
import Combine

struct InstalledApp: Identifiable, Hashable {
    /// What macOS calls it while it runs, which is what History and styles are kept under: "Code".
    let name: String
    /// What Finder calls it: "Visual Studio Code".
    let title: String
    let url: URL
    var id: URL { url }
}

/// The apps on this Mac, to pick from and to find icons with.
@MainActor
final class InstalledApps: ObservableObject {
    static let shared = InstalledApps()
    @Published private(set) var apps: [InstalledApp] = []

    /// Looks again, since apps come and go. A tenth of a second or so, off the main thread.
    func load() async {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.bundleURL)
        let found = await Task.detached(priority: .userInitiated) { Self.scan(running) }.value
        guard found != apps else { return }
        apps = found
        AppIcons.forgetMissing()
    }

    /// Every app in the usual folders and theirs (Utilities, Setapp, Chrome Apps), plus running ones from anywhere else.
    nonisolated static func scan(_ running: [URL] = []) -> [InstalledApp] {
        let files = FileManager.default
        // Safari lives in the last one.
        let folders = ["/Applications", NSHomeDirectory() + "/Applications", "/System/Applications", "/System/Cryptexes/App/System/Applications"]
        var urls: [URL] = []
        for folder in folders {
            let inside = files.enumerator(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: nil, options: [.skipsPackageDescendants, .skipsHiddenFiles])
            while let url = inside?.nextObject() as? URL {
                if url.pathExtension == "app" { urls.append(url) } else if (inside?.level ?? 0) >= 3 { inside?.skipDescendants() }
            }
        }
        var seen = Set<String>()
        return (urls + running).compactMap { url -> InstalledApp? in
            let bundle = Bundle(url: url), infos = [bundle?.localizedInfoDictionary, bundle?.infoDictionary]
            let title = Library.appName(files.displayName(atPath: url.path)).replacingOccurrences(of: ".app", with: "", options: [.anchored, .backwards])
            let name = infos.lazy.compactMap { ($0?["CFBundleDisplayName"] ?? $0?["CFBundleName"]) as? String }.first.map(Library.appName)
            guard bundle?.bundleIdentifier != Bundle.main.bundleIdentifier || bundle?.bundleIdentifier == nil else { return nil }
            return InstalledApp(name: name.flatMap { $0.isEmpty ? nil : $0 } ?? title, title: title, url: url)
        }
        .filter { seen.insert($0.name.lowercased()).inserted }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    nonisolated static func matching(_ search: String, in apps: [InstalledApp]) -> [InstalledApp] {
        let search = search.trimmingCharacters(in: .whitespaces)
        return search.isEmpty ? apps : apps.filter { $0.title.localizedStandardContains(search) || $0.name.localizedStandardContains(search) }
    }
}
