import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class SettingsController: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = SettingsController()
    @Published private(set) var loginEnabled = false
    @Published private(set) var loginNeedsApproval = false
    @Published private(set) var hasAccessibility = false
    @Published private(set) var systemError: String?
    /// The shortcut actually registered; nil when every choice was taken by other apps.
    @Published var shortcut: Shortcut?
    @Published var shortcutError: String?
    /// While recording, the current shortcut is released so pressing it again can be recorded.
    @Published var isRecordingShortcut = false {
        didSet { if isRecordingShortcut != oldValue { pauseShortcut?(isRecordingShortcut) } }
    }
    /// Set by the app: tries a new shortcut and reports whether it could be registered.
    var changeShortcut: ((Shortcut) -> Bool)?
    var pauseShortcut: ((Bool) -> Void)?
    private var window: NSWindow?
    /// Tall enough for most sections, short enough for a small laptop screen. The rest scrolls.
    static var windowHeight: CGFloat {
        min(760, (NSScreen.main?.visibleFrame.height ?? 800) - 60)
    }
    private var activationObserver: NSObjectProtocol?

    private override init() {
        super.init()
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshSystemState() }
        }
    }

    func show() {
        refreshSystemState()
        if window == nil {
            let host = NSHostingView(rootView: SettingsView(settings: .shared, controller: self))
            // Content runs under the transparent title bar; the header leaves room for the window buttons.
            host.safeAreaRegions = []
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: Self.windowHeight),
                                  styleMask: [.titled, .closable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "Pasteds Settings"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.backgroundColor = .clear
            window.isOpaque = false
            window.isReleasedWhenClosed = false
            // The same Liquid Glass the shelf sits on.
            let glass = NSGlassEffectView()
            glass.cornerRadius = 0
            glass.contentView = host
            window.contentView = glass
            window.delegate = self
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func refreshSystemState() {
        let status = SMAppService.mainApp.status
        loginEnabled = status == .enabled
        loginNeedsApproval = status == .requiresApproval
        hasAccessibility = Paster.hasAccessibility
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        systemError = nil
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            systemError = "Couldn’t change Open at Login. \(error.localizedDescription)"
        }
        refreshSystemState()
    }

    func openAccessibility() {
        Paster.requestAccessibility()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func recordShortcut(_ shortcut: Shortcut) {
        shortcutError = nil
        guard changeShortcut?(shortcut) ?? false else {
            shortcutError = "\(shortcut.display) is already used by another app. Try a different combination."
            return
        }
    }

    func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }

    /// Lets the user pick apps in /Applications whose copies are never saved.
    func chooseAppsToIgnore() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Ignore"
        panel.message = "Copies made in the chosen apps won’t be saved."
        panel.beginSheetModal(for: window) { response in
            guard response == .OK else { return }
            let ids = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
            MainActor.assumeIsolated { ids.forEach(AppSettings.shared.ignore(bundleID:)) }
        }
    }

    func clearHistory() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "Clear clipboard history?"
        alert.informativeText = "Items saved in your groups will stay. Other clips will be permanently removed."
        alert.addButton(withTitle: "Clear History")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        alert.beginSheetModal(for: window) { response in
            if response == .alertFirstButtonReturn {
                MainActor.assumeIsolated { ClipStore.shared.clear() }
            }
        }
    }
}
