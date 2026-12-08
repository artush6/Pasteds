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
            // Content runs under the transparent title bar; the header leaves room for the window buttons.
            host.safeAreaRegions = []
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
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
    @ObservedObject var updates = UpdateChecker.shared
    @Environment(\.colorScheme) private var colorScheme

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 24) {
                section("01 — Appearance") {
                    SettingRow("Theme", detail: "Follow macOS, or choose one.") {
                        SlidingSegments(selection: $settings.theme, label: "App theme",
                                        options: AppTheme.allCases.map { ($0, $0.title) })
                    }
                }

                section("02 — Clipboard") {
                    SettingRow("Pause capture", detail: "Saved clips remain available.") {
                        Toggle("Pause capture", isOn: $settings.pauseCapture).toggleStyle(PastelSwitch())
                    }
                    Hairline()
                    SettingRow("Separate pasted text", detail: "Between selected text clips.") {
                        SlidingSegments(selection: $settings.pasteSeparator, label: "Separate pasted text with",
                                        options: PasteSeparator.allCases.map { ($0, $0.title) })
                    }
                    Hairline()
                    SettingRow("History", detail: "Clips saved to groups are kept.") {
                        Button("Clear History…", action: controller.clearHistory).buttonStyle(PastelButtonStyle())
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    section("03 — System") {
                        SettingRow("Open at Login", detail: controller.loginNeedsApproval
                                   ? "Finish enabling Pasteds in Login Items." : "Keep the shelf ready after you sign in.") {
                            if controller.loginNeedsApproval {
                                Button("Open Login Items…", action: controller.openLoginItems)
                                    .buttonStyle(PastelButtonStyle(prominent: true))
                            } else {
                                Toggle("Open at Login", isOn: Binding(
                                    get: { controller.loginEnabled }, set: controller.setLaunchAtLogin
                                ))
                                .toggleStyle(PastelSwitch())
                            }
                        }
                        Hairline()
                        SettingRow("Open clipboard", detail: "From any app.") {
                            ShortcutKeys(shortcut: controller.shortcutDescription)
                        }
                        Hairline()
                        SettingRow("Automatic paste", detail: controller.hasAccessibility
                                   ? "Accessibility access is enabled."
                                   : "Allow Pasteds to paste into other apps.") {
                            if controller.hasAccessibility {
                                HStack(spacing: 10) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 13)).foregroundStyle(Accent.bright)
                                        .accessibilityLabel("Allowed")
                                    Button("Manage…", action: controller.openAccessibility)
                                        .buttonStyle(PastelButtonStyle())
                                }
                            } else {
                                Button("Allow…", action: controller.openAccessibility)
                                    .buttonStyle(PastelButtonStyle(prominent: true))
                            }
                        }
                    }
                    if let error = controller.systemError {
                        Text(error).font(.system(size: 11.5)).foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    }
                }

                section("04 — Updates") {
                    UpdateRow(updates: updates)
                    Hairline()
                    SettingRow("Check automatically", detail: "Looks at GitHub once a day. Nothing installs on its own.") {
                        Toggle("Check for updates automatically", isOn: $updates.checksAutomatically)
                            .toggleStyle(PastelSwitch())
                    }
                }
            }
            .padding(.horizontal, 28).padding(.bottom, 26)

            footer
        }
        .frame(width: 540)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            ZStack {
                Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.82 : 0.93)
                // A warm glow behind the wordmark: the only colour the window wears at rest.
                RadialGradient(colors: [Accent.bright.opacity(colorScheme == .dark ? 0.2 : 0.13), .clear],
                               center: UnitPoint(x: 0.1, y: 0), startRadius: 0, endRadius: 320)
            }
        }
        .tint(Accent.bright)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: Mark.image)
                .resizable().frame(width: 44, height: 44)
                .shadow(color: .black.opacity(0.08), radius: 6, y: 3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Wordmark(size: 24)
                Text("Settings · v\(version)")
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 28).padding(.top, 50).padding(.bottom, 26)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Wordmark(size: 13)
            Text("Free and open source").font(.system(size: 11.5)).foregroundStyle(.secondary)
            Spacer()
            FooterLink(title: "MIT", url: URL(string: "https://github.com/artush6/Pasteds/blob/main/LICENSE")!)
            FooterLink(title: "GitHub ↗", url: URL(string: "https://github.com/artush6/Pasteds")!)
        }
        .padding(.horizontal, 28).frame(height: 52)
        .overlay(alignment: .top) { Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1) }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 11) {
            Eyebrow(text: title)
            VStack(spacing: 0) { content() }
                // The same surface and hairline as a clip card.
                .background(Color(nsColor: .textBackgroundColor).opacity(colorScheme == .dark ? 0.83 : 0.96), in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.075)))
                .shadow(color: .black.opacity(0.04), radius: 1, y: 1)
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.2 : 0.05), radius: 15, y: 10)
        }
    }
}

/// Where this copy stands, and the one thing to do about it.
private struct UpdateRow: View {
    @ObservedObject var updates: UpdateChecker

    var body: some View {
        switch updates.state {
        case .available(let version) where updates.downloadStarted:
            SettingRow("Pasteds \(version) is downloading", detail: "Quit Pasteds, open Pasteds.dmg, and drag it into Applications.") {
                HStack(spacing: 8) {
                    Button("Download Again", action: updates.download).buttonStyle(PastelButtonStyle())
                    Button("Quit Pasteds") { NSApp.terminate(nil) }.buttonStyle(PastelButtonStyle(prominent: true))
                }
            }
        case .available(let version):
            SettingRow("Pasteds \(version) is available", detail: "You have \(updates.currentVersion).") {
                HStack(spacing: 8) {
                    Button("What’s New", action: updates.openReleaseNotes).buttonStyle(PastelButtonStyle())
                    Button("Download", action: updates.download).buttonStyle(PastelButtonStyle(prominent: true))
                }
            }
        case .checking:
            SettingRow("Checking for updates…", detail: "Version \(updates.currentVersion)") {
                ProgressView().controlSize(.small).tint(Accent.bright)
            }
        case .failed(let message):
            SettingRow("Couldn’t check for updates", detail: message) {
                Button("Try Again", action: updates.checkNow).buttonStyle(PastelButtonStyle())
            }
        case .upToDate, .idle:
            SettingRow(updates.state == .upToDate ? "Pasteds is up to date" : "Updates",
                       detail: lastCheckedText) {
                Button("Check Now", action: updates.checkNow).buttonStyle(PastelButtonStyle())
            }
        }
    }

    private var lastCheckedText: String {
        let version = "Version \(updates.currentVersion)"
        guard let date = updates.lastChecked else { return "\(version) · Not checked yet" }
        if Date().timeIntervalSince(date) < 60 { return "\(version) · Checked just now" }
        return "\(version) · Checked \(date.formatted(.relative(presentation: .named)))"
    }
}

/// The website's section label: an orange square, then monospaced orange text.
private struct Eyebrow: View {
    let text: String
    var body: some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 1.5).fill(Accent.bright).frame(width: 6, height: 6)
            Text(text).font(.system(size: 11.5, weight: .medium, design: .monospaced)).foregroundStyle(Accent.text)
        }
        .padding(.leading, 2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct SettingRow<Control: View>: View {
    let title: String
    let detail: String?
    let control: Control

    init(_ title: String, detail: String? = nil, @ViewBuilder control: () -> Control) {
        self.title = title; self.detail = detail; self.control = control()
    }

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let detail {
                    Text(detail).font(.system(size: 11.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .frame(minHeight: 56)
    }
}

private struct Hairline: View {
    var body: some View {
        Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1).padding(.leading, 18)
    }
}

/// The website's segmented control: an orange knob that springs between options.
private struct SlidingSegments<Value: Hashable>: View {
    @Binding var selection: Value
    let label: String
    let options: [(value: Value, title: String)]
    @Namespace private var knob
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let isOn = option.value == selection
                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.72)) {
                        selection = option.value
                    }
                } label: {
                    Text(option.title).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isOn ? Color.white : Color.secondary)
                        .padding(.horizontal, 12).frame(height: 26)
                        .background {
                            if isOn {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Accent.fill)
                                    .shadow(color: Accent.bright.opacity(0.4), radius: 6, y: 1)
                                    .matchedGeometryEffect(id: "knob", in: knob)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? [.isSelected] : [])
            }
        }
        .padding(3)
        .fixedSize()
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// A switch that lights up orange, with a soft glow, when on.
private struct PastelSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { SwitchView(configuration: configuration) }

    private struct SwitchView: View {
        let configuration: Configuration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let on = configuration.isOn
            Capsule()
                .fill(on ? AnyShapeStyle(Accent.fill) : AnyShapeStyle(Color.primary.opacity(0.13)))
                .overlay(Capsule().strokeBorder(Color.black.opacity(0.05)))
                .frame(width: 40, height: 24)
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle().fill(.white)
                        .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
                        .frame(width: 19, height: 19).padding(2.5)
                }
                .shadow(color: on ? Accent.bright.opacity(0.4) : .clear, radius: 7, y: 1)
                .contentShape(Capsule())
                .onTapGesture {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7)) {
                        configuration.isOn.toggle()
                    }
                }
                .accessibilityRepresentation {
                    Toggle(isOn: configuration.$isOn) { configuration.label }
                }
        }
    }
}

/// Buttons in the website's shape: soft wash by default, orange for the one action that matters.
private struct PastelButtonStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration, prominent: prominent)
    }

    private struct StyledButton: View {
        let configuration: Configuration
        let prominent: Bool
        @State private var hovering = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(prominent ? Color.white : Color.primary)
                .padding(.horizontal, 12).frame(height: 28)
                .background {
                    shape.fill(prominent ? AnyShapeStyle(Accent.fill) : AnyShapeStyle(Color.primary.opacity(hovering ? 0.085 : 0.055)))
                        .shadow(color: prominent ? Accent.bright.opacity(hovering ? 0.5 : 0.32) : .clear,
                                radius: hovering ? 10 : 7, y: 2)
                }
                .overlay(shape.strokeBorder(prominent ? Color.white.opacity(0.12) : Color.primary.opacity(0.06)))
                .contentShape(shape)
                .scaleEffect(configuration.isPressed ? 0.96 : hovering ? 1.02 : 1)
                .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6), value: hovering)
                .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
                .onHover { hovering = $0 }
        }
    }
}

/// ⇧⌘V drawn as keys, the last one orange, as on the website.
private struct ShortcutKeys: View {
    let shortcut: String

    var body: some View {
        let keys = shortcut.map(String.init)
        if !shortcut.isEmpty, shortcut.count <= 5, !shortcut.contains(" ") {
            HStack(spacing: 5) {
                ForEach(keys.indices, id: \.self) { index in
                    Keycap(key: keys[index], accent: index == keys.count - 1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Shortcut \(shortcut)")
        } else {
            Text(shortcut).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }
}

private struct Keycap: View {
    let key: String
    let accent: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let dark = colorScheme == .dark
        Text(key).font(.system(size: 12, weight: .medium))
            .foregroundStyle(accent ? Color.white : Color.primary)
            .frame(minWidth: 26, minHeight: 24)
            .background {
                shape.fill(accent ? AnyShapeStyle(Accent.fill)
                                  : AnyShapeStyle(dark ? Color.white.opacity(0.1) : Color.white))
                    .shadow(color: accent ? Accent.deep : (dark ? Color.black.opacity(0.6) : Color(white: 0.89)), radius: 0, y: 2)
            }
            .overlay(shape.strokeBorder(accent ? Color.clear : Color.primary.opacity(0.1)))
            .padding(.bottom, 2)
    }
}

private struct FooterLink: View {
    let title: String
    let url: URL
    @State private var hovering = false

    var body: some View {
        Link(destination: url) {
            Text(title).font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(hovering ? Accent.text : Color.secondary)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
