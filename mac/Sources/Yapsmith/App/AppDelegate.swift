import AppKit
import Combine
import SwiftUI
import UserNotifications

/// The main window: text fields in it get the app's cursor and selection colors.
final class HomeWindow: NSWindow {
    override func fieldEditor(_ createFlag: Bool, for object: Any?) -> NSText? {
        let editor = super.fieldEditor(createFlag, for: object)
        editor?.useAppColors()
        return editor
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate, UNUserNotificationCenterDelegate {
    private var statusItem: NSStatusItem!
    private var usageItem: NSMenuItem!
    private var updateItem: NSMenuItem!
    private var homeWindow: NSWindow?
    private var actionItems: [NSMenuItem] = []
    private var writeInItem: NSMenuItem!
    private var appearance: AnyCancellable?
    private let palette = Palette.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies (say /Applications and a dev build) would both hear fn and paste everything twice; the newest wins.
        NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0 != NSRunningApplication.current }
            .forEach { $0.terminate() }
        NSApp.mainMenu = Self.mainMenu()
        appearance = Settings.shared.$appearance.sink { $0.apply() } // now, and whenever Settings changes it
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = Songbird.menuBarImage

        let menu = NSMenu()
        menu.delegate = self
        usageItem = NSMenuItem(title: "Yapsmith \(Updates.version)", action: nil, keyEquivalent: "")
        usageItem.isEnabled = false
        menu.addItem(usageItem)
        updateItem = NSMenuItem(title: "Check for Updates…", action: #selector(updateNow), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)
        menu.addItem(.separator())
        let open = NSMenuItem(title: "Open Yapsmith", action: #selector(openHome), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        for action in Hotkeys.actions {
            let entry = NSMenuItem(title: action.title, action: #selector(runAction(_:)), keyEquivalent: "")
            entry.representedObject = action.id
            entry.target = self
            menu.addItem(entry)
            actionItems.append(entry)
        }
        writeInItem = NSMenuItem(title: "Write in", action: nil, keyEquivalent: "")
        writeInItem.submenu = NSMenu()
        for (index, script) in Settings.writeInChoices.enumerated() {
            let choice = NSMenuItem(title: Settings.writeInTitle(script), action: #selector(chooseWriteIn(_:)), keyEquivalent: "")
            choice.tag = index
            choice.target = self
            writeInItem.submenu?.addItem(choice)
            if script == nil { writeInItem.submenu?.addItem(.separator()) }
        }
        menu.addItem(writeInItem)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(NSMenuItem(title: "Quit Yapsmith", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        Hotkeys.run = { id in Task { await AppDelegate.perform(id) } }
        Hotkeys.apply()
        VoiceKeys.install()
        HUD.hide() // the resting dash, where the pill will appear
        Task { try? await Dictation.shared.prepare() } // warm the speech model so the first fn press is instant

        UNUserNotificationCenter.current().delegate = self
        Task { await watchForUpdates() }
        Task { await sendWeeklyRecaps() }

        if CommandLine.arguments.contains("--dictation-test") {
            Task { await Self.dictationTest() }
            return
        }
        if CommandLine.arguments.contains("--tap-test") {
            Task { await Self.tapTest() }
            return
        }
        // First launch, or something still missing: the guide walks through each step.
        showHome(TextBridge.isTrusted(prompt: false) && Settings.shared.hasKey ? .home : .start)
    }

    /// Opening the app again from Finder, Spotlight or the Dock brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showHome(.home)
        return true
    }

    // Back to a menu bar–only app once the window is closed.
    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func menuWillOpen(_ menu: NSMenu) {
        for entry in actionItems {
            guard let id = entry.representedObject as? String, let action = Hotkeys.actions.first(where: { $0.id == id }) else { continue }
            entry.title = "\(action.title)    \(Hotkeys.shortcut(id).label)"
        }
        let settings = Settings.shared
        usageItem.title = "Yapsmith \(Updates.version) · " + (settings.offlineMode ? "offline" : settings.hasKey ? settings.provider.name : "dictation only (no AI key)")
        writeInItem.title = settings.writeIn == nil ? "Write in" : "Write in: \(Settings.writeInTitle(settings.writeIn))"
        for choice in writeInItem.submenu?.items ?? [] where !choice.isSeparatorItem {
            choice.state = Settings.writeInChoices[choice.tag] == settings.writeIn ? .on : .off
        }
    }

    @objc private func chooseWriteIn(_ sender: NSMenuItem) {
        Settings.shared.writeIn = Settings.writeInChoices[sender.tag]
        HUD.show("Writing in \(Settings.writeInTitle(Settings.shared.writeIn).lowercased())", .done)
    }

    @objc private func runAction(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        Task { await Self.perform(id) }
    }

    static func perform(_ id: String) async {
        Log.add("Shortcut: \(id)")
        switch id {
        case "palette": await Palette.shared.open()
        case "rephrase": await Palette.shared.quick(Action.rewrite[0])
        case "shorten": await Palette.shared.quick(Action.rewrite[1])
        case "prompt": await Palette.shared.quick(Action.promptEngineer)
        case "translate": await Palette.shared.quick(Action.translate)
        case "writeIn":
            Settings.shared.writeIn = Settings.nextWriteIn(after: Settings.shared.writeIn)
            HUD.show("Writing in \(Settings.writeInTitle(Settings.shared.writeIn).lowercased())", .done)
        case "pasteLast":
            // For when the text landed in the wrong place, or the field lost it.
            guard let last = History.shared.entries.first(where: \.isVoice) else { return HUD.show("Nothing dictated yet", .error) }
            await TextBridge.paste(last.result)
        default: await Palette.shared.quick(Action.rewrite[2])
        }
    }

    /// GitHub can't push to the app, so it asks at launch and every 3 hours (a menu bar app runs for days) until there's one.
    /// Installing asks again, so a release that lands after this one still gets picked up.
    private func watchForUpdates() async {
        while true {
            if let update = try? await Updates.newer() {
                updateItem.title = "Install update: v\(update.version)"
                return await Updates.notify(update)
            }
            try? await Task.sleep(for: .seconds(3 * 3600))
        }
    }

    /// Once a week, from Monday morning: last week's numbers as a notification. Checked hourly, since the app runs for days.
    private func sendWeeklyRecaps() async {
        while true {
            let calendar = Calendar.current
            let week = calendar.dateInterval(of: .weekOfYear, for: .now)?.start.timeIntervalSince1970 ?? 0
            let morning = calendar.component(.hour, from: .now) >= 9 || !calendar.isDate(.now, inSameDayAs: Date(timeIntervalSince1970: week))
            if Settings.shared.weeklyRecap, morning, UserDefaults.standard.double(forKey: "recapWeek") != week {
                UserDefaults.standard.set(week, forKey: "recapWeek")
                if let line = History.shared.lastWeekRecap { await Updates.post("recap", "Your week with Yapsmith", line) }
            }
            try? await Task.sleep(for: .seconds(3600))
        }
    }

    @objc private func updateNow() { Task { await Updates.installLatest() } }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if response.notification.request.identifier == "update" { return await Updates.installLatest() }
        await MainActor.run { showHome(.home) }
    }

    // Shown, and kept in Notification Center, even while the Yapsmith window is in front.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    @objc private func openHome() { showHome(.home) }
    @objc private func openSettings() { showHome(.settings) }

    func showHome(_ tab: HomeTab) {
        Navigation.shared.tab = tab
        if homeWindow == nil {
            let window = HomeWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 660),
                                    styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                    backing: .buffered, defer: false)
            window.title = "Yapsmith"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            // Without this, opening the window while a full-screen app is in front left it on the desktop, out of sight:
            // becoming a regular app (below) moves it there, and macOS stayed on the full-screen app.
            window.collectionBehavior.insert(.moveToActiveSpace)
            window.delegate = self
            window.contentView = NSHostingView(rootView: HomeView(nav: .shared, history: .shared, settings: .shared))
            window.setFrameAutosaveName("YapsmithHome")
            if !window.setFrameUsingName("YapsmithHome") { window.center() }
            homeWindow = window
        }
        NSApp.setActivationPolicy(.regular) // Dock icon and ⌘Tab while the window is open
        NSApp.activate(ignoringOtherApps: true)
        homeWindow?.makeKeyAndOrderFront(nil)
    }

    /// Without these menus, ⌘V/⌘C/⌘Q/⌘W don't work in our windows (e.g. pasting the API key).
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Quit Yapsmith", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        for submenu in [appMenu, edit] {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }
        return main
    }
}
