import AppKit
import Combine
import SwiftUI
import UserNotifications

/// Our windows: text fields in them get the app's cursor and selection colors.
final class AppWindow: NSWindow {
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
    private var settingsWindow: NSWindow?
    private var settingsTitle: AnyCancellable?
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
        statusItem.button?.image = Mark.menuBarImage

        let menu = NSMenu()
        menu.delegate = self
        for id in ["palette", "rephrase", "shorten", "formalize", "prompt", "translate", "", "pasteLast"] {
            guard let action = Hotkeys.actions.first(where: { $0.id == id }) else { menu.addItem(.separator()); continue }
            let entry = item(id == "palette" ? "Rewrite selection…" : action.title, #selector(runAction(_:)))
            entry.representedObject = id
            menu.addItem(entry)
            actionItems.append(entry)
        }
        writeInItem = NSMenuItem(title: "Write in", action: nil, keyEquivalent: "")
        writeInItem.submenu = NSMenu()
        for (index, script) in Settings.writeInChoices.enumerated() {
            let choice = item(Settings.writeInTitle(script), #selector(chooseWriteIn(_:)))
            choice.tag = index
            writeInItem.submenu?.addItem(choice)
            if script == nil { writeInItem.submenu?.addItem(.separator()) }
        }
        menu.addItem(writeInItem)
        let mics = NSMenuItem(title: "Microphone", action: nil, keyEquivalent: "")
        mics.submenu = MicMenu()
        menu.addItem(mics)
        menu.addItem(.separator())
        menu.addItem(item("Open Yapsmith", #selector(openHome)))
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(.separator())
        usageItem = NSMenuItem(title: "Yapsmith \(Updates.version)", action: nil, keyEquivalent: "")
        usageItem.isEnabled = false
        menu.addItem(usageItem)
        updateItem = item("Check for updates…", #selector(updateNow))
        menu.addItem(updateItem)
        menu.addItem(NSMenuItem(title: "Quit Yapsmith", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        Hotkeys.run = { id in Task { await AppDelegate.perform(id) } }
        Hotkeys.apply()
        VoiceKeys.install()
        HUD.hide() // the resting dash, where the pill will appear
        Task { _ = try? await Dictation.shared.prepare() } // warm the speech model so the first fn press is instant

        UNUserNotificationCenter.current().delegate = self
        Task { await watchForUpdates() }
        Task { await sendWeeklyRecaps() }

        if CommandLine.arguments.contains("--dictation-test") {
            Task { await Self.dictationTest() }
            return
        }
        // Someone who set everything up before there was a guide to finish doesn't need it.
        if TextBridge.isTrusted(prompt: false), Settings.shared.hasKey { Setup.finished = true }
        if !Setup.finished { showSetup(Setup.shared.next) } else if !Self.openedAtLogin(NSAppleEventManager.shared().currentAppleEvent) { showHome() }
    }

    /// Whether macOS started the app at login, from the event it launched with. Nobody asked for the window then, and it
    /// takes about as much memory as the rest of the app.
    nonisolated static func openedAtLogin(_ event: NSAppleEventDescriptor?) -> Bool {
        event?.eventID == AEEventID(kAEOpenApplication) && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    /// Opening the app again from Finder, Spotlight or the Dock brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showHome()
        return true
    }

    // Back to a menu bar–only app once the last window is closed.
    func windowWillClose(_ notification: Notification) {
        let closing = notification.object as? NSWindow
        if closing === homeWindow, Navigation.shared.setupStep == .done { Navigation.shared.setupStep = nil } // it said to close the window
        DispatchQueue.main.async { self.forget(closing) } // once it's done closing
        guard ![homeWindow, settingsWindow].contains(where: { $0 !== closing && ($0?.isVisible == true || $0?.isMiniaturized == true) }) else { return }
        NSApp.setActivationPolicy(.accessory)
    }

    /// Frees a closed window; opening it again makes a new one.
    private func forget(_ window: NSWindow?) {
        guard let window, !window.isVisible, !window.isMiniaturized else { return } // opened again meanwhile
        if window === homeWindow { homeWindow = nil } else if window === settingsWindow { (settingsWindow, settingsTitle) = (nil, nil) } else { return }
        window.contentView = nil
    }

    func menuWillOpen(_ menu: NSMenu) {
        for entry in actionItems {
            guard let id = entry.representedObject as? String else { continue }
            let shortcut = Hotkeys.shortcut(id)
            entry.keyEquivalent = shortcut.menuKey ?? ""
            entry.keyEquivalentModifierMask = shortcut.menuModifiers
            entry.badge = shortcut.menuKey == nil ? NSMenuItemBadge(string: shortcut.label) : nil
        }
        let settings = Settings.shared
        usageItem.title = "Yapsmith \(Updates.version) · " + (settings.offlineMode ? "offline" : settings.hasKey ? settings.provider.name : "no AI key")
        writeInItem.badge = NSMenuItemBadge(string: Hotkeys.shortcut("writeIn").label)
        writeInItem.title = settings.writeIn == nil ? "Write in" : "Write in: \(Settings.writeInTitle(settings.writeIn))"
        for choice in writeInItem.submenu?.items ?? [] where !choice.isSeparatorItem {
            choice.state = Settings.writeInChoices[choice.tag] == settings.writeIn ? .on : .off
        }
    }

    @objc private func chooseWriteIn(_ sender: NSMenuItem) {
        Settings.shared.writeIn = Settings.writeInChoices[sender.tag]
        Self.showWriteIn()
    }

    private static func showWriteIn() {
        let script = Settings.shared.writeIn
        HUD.show(script == nil ? "Writing in each app’s style" : script == .auto ? "Writing as spoken" : "Writing in \(Settings.writeInTitle(script))", .info("globe"))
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
            showWriteIn()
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
        await MainActor.run { showHome() }
    }

    // Shown, and kept in Notification Center, even while the Yapsmith window is in front.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    @objc private func openHome() { showHome() }
    @objc private func openSettings() { showSettings(Navigation.shared.settingsPage) }

    func showSetup(_ step: SetupStep) {
        Navigation.shared.setupStep = step
        showHome()
    }

    func showSettings(_ page: SettingsPage) {
        Navigation.shared.settingsPage = page
        if settingsWindow == nil {
            let window = AppWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 532), styleMask: [.titled, .closable, .miniaturizable],
                                   backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.backgroundColor = NSColor(UI.canvas) // behind the title
            window.isReleasedWhenClosed = false
            window.collectionBehavior.insert(.moveToActiveSpace)
            window.delegate = self
            let host = NSHostingView(rootView: SettingsView(settings: .shared, setup: .shared, nav: .shared))
            host.sizingOptions = []
            window.contentView = host
            window.center()
            settingsTitle = Navigation.shared.$settingsPage.sink { [weak window] in window?.title = $0.rawValue }
            settingsWindow = window
        }
        bringForward(settingsWindow)
    }

    /// On `tab`, or where it was left.
    func showHome(_ tab: HomeTab? = nil) {
        if let tab {
            Navigation.shared.tab = tab
            Navigation.shared.setupStep = nil
        }
        let isNew = homeWindow == nil
        if isNew {
            let window = AppWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
                                    styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                    backing: .buffered, defer: false)
            window.title = "Yapsmith"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.toolbar = NSToolbar() // empty: it makes the title bar as tall as ours, with the traffic lights in its middle
            window.toolbarStyle = .unified
            window.isReleasedWhenClosed = false
            // Without this, opening the window while a full-screen app is in front left it on the desktop, out of sight:
            // becoming a regular app (below) moves it there, and macOS stayed on the full-screen app.
            window.collectionBehavior.insert(.moveToActiveSpace)
            window.delegate = self
            let host = NSHostingView(rootView: MainView(nav: .shared, history: .shared, settings: .shared))
            host.safeAreaRegions = [] // our title bar covers it; with one, scroll views reach up over the bar and take its clicks (apps built with the macOS 26 SDK)
            window.contentView = host
            window.setFrameAutosaveName("YapsmithHome")
            if !window.setFrameUsingName("YapsmithHome") { window.center() }
            homeWindow = window
            Task { await InstalledApps.shared.load() } // for their icons
        }
        bringForward(homeWindow)
        if isNew { homeWindow?.makeFirstResponder(nil) } // or the search field starts out with the cursor in it
    }

    private func bringForward(_ window: NSWindow?) {
        NSApp.setActivationPolicy(.regular) // Dock icon and ⌘Tab while a window is open
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Without these menus, ⌘V/⌘C/⌘Q/⌘W don't work in our windows (e.g. pasting the API key).
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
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
