import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsController: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = SettingsController()
    @Published private(set) var loginEnabled = false
    @Published private(set) var loginNeedsApproval = false
    @Published private(set) var hasAccessibility = false
    @Published private(set) var systemError: String?
    @Published var shortcutDescription = "⇧⌘V"
    private var window: NSWindow?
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
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 624),
                                  styleMask: [.titled, .closable],
                                  backing: .buffered, defer: false)
            window.title = "Pastel Settings"
            window.isReleasedWhenClosed = false
            window.contentView = host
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

    func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }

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

private struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var controller: SettingsController

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 34, height: 34)
                    .accessibilityHidden(true)
                Text("pastel").font(.system(size: 18, weight: .medium))
                Spacer()
            }
            .padding(.horizontal, 28).padding(.top, 20).padding(.bottom, 4)

            Form {
                Section("Appearance") {
                    LabeledContent("Theme") {
                        Picker("Theme", selection: $settings.theme) {
                            ForEach(AppTheme.allCases) { theme in Text(theme.title).tag(theme) }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 238)
                        .accessibilityLabel("App theme")
                    }
                }

                Section("Clipboard") {
                    LabeledContent {
                        Toggle("Pause capture", isOn: $settings.pauseCapture)
                            .labelsHidden().toggleStyle(.switch)
                    } label: {
                        rowLabel("Pause capture", detail: "Saved clips remain available.")
                    }

                    LabeledContent {
                        Picker("Separate pasted text with", selection: $settings.pasteSeparator) {
                            ForEach(PasteSeparator.allCases) { separator in
                                Text(separator.title).tag(separator)
                            }
                        }
                        .labelsHidden().frame(width: 152)
                    } label: {
                        rowLabel("Separate pasted text with", detail: "Between selected text clips.")
                    }

                    LabeledContent {
                        Button("Clear History…", action: controller.clearHistory)
                    } label: {
                        rowLabel("History", detail: "Clips saved to groups are kept.")
                    }
                }

                Section {
                    LabeledContent {
                        if controller.loginNeedsApproval {
                            Button("Open Login Items…", action: controller.openLoginItems)
                        } else {
                            Toggle("Open at Login", isOn: Binding(
                                get: { controller.loginEnabled }, set: controller.setLaunchAtLogin
                            ))
                            .labelsHidden().toggleStyle(.switch)
                        }
                    } label: {
                        rowLabel("Open at Login", detail: controller.loginNeedsApproval
                                 ? "Finish enabling Pastel in Login Items." : nil)
                    }

                    LabeledContent("Open clipboard") {
                        Text(controller.shortcutDescription)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 6))
                    }

                    LabeledContent {
                        Button(controller.hasAccessibility ? "Manage…" : "Allow…",
                               action: controller.openAccessibility)
                    } label: {
                        rowLabel("Automatic paste", detail: controller.hasAccessibility
                                 ? "Accessibility access is enabled."
                                 : "Allow Pastel to paste into other apps.")
                    }
                } header: {
                    Text("System")
                } footer: {
                    if let error = controller.systemError {
                        Text(error).font(.system(size: 11)).foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .controlSize(.regular)
            .font(.system(size: 13))

            Divider().padding(.horizontal, 28)
            HStack(spacing: 12) {
                Text("Free and open source").foregroundStyle(.secondary)
                Spacer()
                Text("v\(version)").foregroundStyle(.tertiary)
                Link("MIT", destination: URL(string: "https://github.com/artush6/Pastel/blob/main/LICENSE")!)
                Link("GitHub ↗", destination: URL(string: "https://github.com/artush6/Pastel")!)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 28).padding(.vertical, 18)
        }
        .frame(width: 560, height: 624)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(.primary)
    }

    private func rowLabel(_ title: String, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            if let detail {
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 3)
    }
}
