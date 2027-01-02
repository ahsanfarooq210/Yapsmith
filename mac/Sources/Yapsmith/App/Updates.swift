import AppKit
import Security
import UserNotifications

struct Release {
    let version: String
    let page: URL
    let dmg: URL?
}

/// New versions are GitHub releases with the DMG attached; no server of ours involved.
enum Updates {
    static let repo = "ahsanfarooq210/Yapsmith" // must be public: the app asks GitHub without logging in
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"

    /// The latest release if it's newer than this build; nil when up to date. Throws when GitHub can't be reached.
    static func newer() async throws -> Release? {
        let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!
        let (data, _) = try await URLSession.shared.data(from: url)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let page = (json["html_url"] as? String).flatMap(URL.init(string:)) else {
            throw YapsmithError(message: "Couldn't check for updates. Try again later.") // rate limited, or no release yet
        }
        let latest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
        guard latest.compare(version, options: .numeric) == .orderedDescending else { return nil }
        let dmg = (json["assets"] as? [[String: Any]])?
            .compactMap { $0["browser_download_url"] as? String }.first { $0.hasSuffix(".dmg") }.flatMap(URL.init(string:))
        return Release(version: latest, page: page, dmg: dmg)
    }

    /// A macOS notification; clicking it installs (AppDelegate is the delegate). The first one asks for permission.
    static func notify(_ release: Release) async {
        await post("update", "Yapsmith \(release.version) is out", "Click to install it. Yapsmith restarts on its own.") // the menu still offers it
    }

    /// Shows a notification now; the identifier tells the click handler what it was ("update", "recap").
    static func post(_ id: String, _ title: String, _ body: String) async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    @MainActor private static var installing = false

    /// One click, from the menu or the notification: ask GitHub again, download, swap the app in place, relaunch.
    /// Downloads made by the app aren't quarantined, so there's no "Open Anyway" for updates.
    @MainActor
    static func installLatest() async {
        guard !installing else { return } // from the menu and the notification at once
        installing = true
        defer { installing = false }
        HUD.show("Checking for updates…", .progress)
        var page: URL? // once a release is found, anything that goes wrong falls back to its page
        do {
            guard let release = try await newer() else { return HUD.show("Yapsmith \(version) is the latest", .done) }
            page = release.page
            guard let dmg = release.dmg else { throw YapsmithError(message: "Yapsmith \(release.version) has no download yet") }
            HUD.show("Downloading Yapsmith \(release.version)…", .progress)
            let (file, _) = try await URLSession.shared.download(from: dmg)
            HUD.show("Installing…", .progress)
            let app = Bundle.main.bundleURL
            try await Task.detached {
                defer { try? FileManager.default.removeItem(at: file) }
                try replace(app, withAppIn: file)
            }.value
            relaunch(app)
        } catch {
            Log.add("Update failed: \(error.localizedDescription)")
            HUD.show(error.localizedDescription, .error)
            if let page { NSWorkspace.shared.open(page) }
        }
    }

    /// Mounts the DMG and replaces `installed` with the Yapsmith.app inside, if it's signed like `installed`.
    nonisolated static func replace(_ installed: URL, withAppIn dmg: URL) throws {
        let mount = FileManager.default.temporaryDirectory.appendingPathComponent("yapsmith-update-\(UUID())")
        try run("/usr/bin/hdiutil", ["attach", "-quiet", "-nobrowse", "-readonly", "-mountpoint", mount.path, dmg.path])
        defer { try? run("/usr/bin/hdiutil", ["detach", "-quiet", "-force", mount.path]) }
        let new = mount.appendingPathComponent("Yapsmith.app")
        try requireSameSigner(new, as: installed)
        // Stage next to the installed copy so the swap is a same-volume rename.
        let staged = installed.deletingLastPathComponent().appendingPathComponent(".Yapsmith-update-\(UUID()).app")
        do {
            try FileManager.default.copyItem(at: new, to: staged)
            _ = try FileManager.default.replaceItemAt(installed, withItemAt: staged)
        } catch {
            try? FileManager.default.removeItem(at: staged)
            throw YapsmithError(message: "Couldn't replace Yapsmith in \(installed.deletingLastPathComponent().path). Install the update from the release page.")
        }
    }

    /// Only builds signed with the same certificate as the installed app may replace it.
    nonisolated static func requireSameSigner(_ new: URL, as installed: URL) throws {
        var installedCode: SecStaticCode?, requirement: SecRequirement?, newCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(installed as CFURL, [], &installedCode) == errSecSuccess, let installedCode,
              SecCodeCopyDesignatedRequirement(installedCode, [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCreateWithPath(new as CFURL, [], &newCode) == errSecSuccess, let newCode,
              SecStaticCodeCheckValidity(newCode, [], requirement) == errSecSuccess else {
            throw YapsmithError(message: "This update isn't signed like your Yapsmith, so it wasn't installed. Get it from the release page.")
        }
    }

    @MainActor
    private static func relaunch(_ app: URL) {
        let opener = Process()
        opener.executableURL = URL(fileURLWithPath: "/bin/sh")
        opener.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", app.path] // outlives us, then opens the new copy
        try? opener.run()
        NSApp.terminate(nil)
    }

    nonisolated private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw YapsmithError(message: "Couldn't open the update (\(tool) failed).") }
    }
}
