import AppKit
import Combine
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = ClipStore.shared
    private var watcher: PasteboardWatcher!
    private var retention: HistoryRetention!
    private var imageText: ImageTextIndexer!
    private var panel: PanelController!
    private var hotKey: HotKey!
    private var statusItem: NSStatusItem!
    private var stackObserver: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: url) {
            NSApp.applicationIconImage = icon
        }
        AppSettings.shared.applyAppearance()
        setUpMainMenu()
        retention = HistoryRetention(store: store, settings: .shared)
        retention.start()
        imageText = ImageTextIndexer(store: store)
        imageText.start()
        watcher = PasteboardWatcher(store: store)
        watcher.start()
        panel = PanelController(store: store, watcher: watcher)

        hotKey = HotKey { [weak self] in self?.panel.toggle() }
        registerSavedShortcut()
        let settingsWindow = SettingsController.shared
        settingsWindow.changeShortcut = { [weak self] shortcut in self?.changeShortcut(to: shortcut) ?? false }
        settingsWindow.pauseShortcut = { [weak self] paused in
            if paused { self?.hotKey.unregister() } else { self?.registerSavedShortcut() }
        }
        setUpStatusItem()
        stackObserver = panel.stack.$waiting.combineLatest(panel.stack.$isActive).sink { [weak self] waiting, active in
            // The clip on the clipboard now counts too: it is the next one to paste.
            self?.showStackCount(active ? waiting.count + 1 : nil)
        }
        enableLaunchAtLoginOnFirstRun()
        UpdateChecker.shared.start()

        if !Paster.hasAccessibility { Paster.requestAccessibility() }
        if ProcessInfo.processInfo.arguments.contains("--show") { panel.show() }
        UsageReporter.shared.start()
        // After launch has finished: the question waits for an answer.
        DispatchQueue.main.async { UsagePrompt.askIfNeeded() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        if AppSettings.shared.clearOnQuit { store.clear() }
        store.flushPendingWrites()
    }

    // MARK: Shortcut

    /// The saved shortcut. The standard ⇧⌘V falls back to ⌥⌘V when another app owns it.
    private func registerSavedShortcut() {
        let saved = AppSettings.shared.shortcut
        hotKey.register(saved, fallback: saved == .standard ? .standardFallback : nil)
        shortcutDidChange()
    }

    private func changeShortcut(to shortcut: Shortcut) -> Bool {
        guard hotKey.register(shortcut, fallback: shortcut == .standard ? .standardFallback : nil) else {
            registerSavedShortcut()
            return false
        }
        AppSettings.shared.shortcut = shortcut
        shortcutDidChange()
        return true
    }

    private func shortcutDidChange() {
        SettingsController.shared.shortcut = hotKey.registered
        statusItem?.button?.toolTip = hotKey.displayShortcut.map { "Pasteds · \($0)" } ?? "Pasteds · Open from menu bar"
    }

    // MARK: Menu bar

    private func setUpMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem(title: "Pasteds", action: nil, keyEquivalent: "")
        let appMenu = NSMenu(title: "Pasteds")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)
        appMenu.addItem(NSMenuItem(title: "About Pasteds", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""))
        let updates = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        updates.target = self
        appMenu.addItem(updates)
        appMenu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Hide Pasteds", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        let hideOthers = NSMenuItem(title: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(NSMenuItem(title: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Quit Pasteds", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        let editMenuItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)
        editMenu.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redo)
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))

        let windowMenuItem = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
        let windowMenu = NSMenu(title: "Window")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)
        windowMenu.addItem(NSMenuItem(title: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowMenu.addItem(.separator())
        windowMenu.addItem(NSMenuItem(title: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: ""))

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf"),
               let image = NSImage(contentsOf: url) {
                image.size = NSSize(width: 18, height: 18)
                image.isTemplate = true
                button.image = image
            } else {
                button.image = NSImage(systemSymbolName: "p.circle", accessibilityDescription: "Pasteds")
            }
            button.setAccessibilityLabel("Pasteds clipboard history")
        }
        shortcutDidChange()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    /// While pasting one by one, the menu bar shows how many clips are still waiting.
    private func showStackCount(_ count: Int?) {
        guard let button = statusItem?.button else { return }
        button.title = count.map { " \($0)" } ?? ""
        button.imagePosition = count == nil ? .imageOnly : .imageLeading
        statusItem.length = count == nil ? NSStatusItem.squareLength : NSStatusItem.variableLength
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if panel.stack.isActive {
            let left = panel.stack.waiting.count + 1
            let stop = NSMenuItem(title: "Stop Pasting One by One (\(left) left)",
                                  action: #selector(stopStack), keyEquivalent: "")
            stop.target = self
            menu.addItem(stop)
            menu.addItem(.separator())
        }

        if let version = UpdateChecker.shared.availableVersion {
            let update = NSMenuItem(title: "Pasteds \(version) Is Available…", action: #selector(openSettings), keyEquivalent: "")
            update.target = self
            update.image = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(paletteColors: [NSColor(srgbRed: 0.949, green: 0.420, blue: 0.165, alpha: 1)]))
            menu.addItem(update)
            menu.addItem(.separator())
        }

        let open = NSMenuItem(title: "Open Pasteds", action: #selector(openBar),
                             keyEquivalent: hotKey.menuKeyEquivalent)
        open.keyEquivalentModifierMask = hotKey.menuModifiers
        open.target = self
        menu.addItem(open)

        if !hotKey.isRegistered {
            let unavailable = NSMenuItem(title: "Shortcut unavailable — open from menu bar",
                                         action: nil, keyEquivalent: "")
            unavailable.isEnabled = false
            menu.addItem(unavailable)
        }

        let count = NSMenuItem(title: "\(store.clips.count) items in history", action: nil, keyEquivalent: "")
        count.isEnabled = false
        menu.addItem(count)
        menu.addItem(.separator())

        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        let paused = NSMenuItem(title: "Pause Capture", action: #selector(toggleCapture), keyEquivalent: "")
        paused.target = self
        paused.state = AppSettings.shared.pauseCapture ? .on : .off
        menu.addItem(paused)

        let login = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        if !Paster.hasAccessibility {
            let ax = NSMenuItem(title: "Allow Pasting (Accessibility)…", action: #selector(askAccessibility), keyEquivalent: "")
            ax.target = self
            menu.addItem(ax)
        }

        let clear = NSMenuItem(title: "Clear History…", action: #selector(clearHistory), keyEquivalent: "")
        clear.target = self
        menu.addItem(clear)

        if UpdateChecker.shared.availableVersion == nil {
            let updates = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
            updates.target = self
            menu.addItem(updates)
        }

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Pasteds", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func openBar() { panel.show() }

    @objc private func stopStack() { panel.stack.stop() }

    @objc private func openSettings() {
        panel.hide(animated: false)
        SettingsController.shared.show()
    }

    @objc private func checkForUpdates() {
        UpdateChecker.shared.checkNow()
        openSettings()
    }

    @objc private func toggleCapture() {
        AppSettings.shared.pauseCapture.toggle()
    }

    @objc private func askAccessibility() {
        Paster.requestAccessibility()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSLog("Pasteds: login item change failed: \(error)")
        }
    }

    @objc private func clearHistory() {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Clear clipboard history?"
        alert.informativeText = "History will be cleared. Items saved in your groups will stay. This can’t be undone."
        alert.addButton(withTitle: "Clear")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        if alert.runModal() == .alertFirstButtonReturn { store.clear() }
    }

    private func enableLaunchAtLoginOnFirstRun() {
        let key = "didConfigureLoginItem"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        do {
            try SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: key)
        } catch {
            NSLog("Pasteds: initial login item registration failed: \(error)")
        }
    }
}
