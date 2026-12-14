import AppKit
import SwiftUI

struct SettingsView: View {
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
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 24) {
                    section("01 — Appearance") {
                        SettingRow("Theme", detail: "Follow macOS, or choose one.") {
                            SlidingSegments(selection: $settings.theme, label: "App theme",
                                            options: AppTheme.allCases.map { ($0, $0.title) })
                        }
                    }

                    section("02 — Clipboard") {
                        SettingRow("Pause capture", detail: "Saved clips remain available.") {
                            Toggle("Pause capture", isOn: $settings.pauseCapture).toggleStyle(SettingsSwitch())
                        }
                        Hairline()
                        SettingRow("Separate pasted text", detail: "Between selected text clips.") {
                            SlidingSegments(selection: $settings.pasteSeparator, label: "Separate pasted text with",
                                            options: PasteSeparator.allCases.map { ($0, $0.title) })
                        }
                    }

                    HistorySettings(settings: settings, onClearHistory: controller.clearHistory)
                    PrivacySettings(settings: settings, onAddApp: controller.chooseAppsToIgnore)

                    VStack(alignment: .leading, spacing: 10) {
                        section("05 — System") {
                            SettingRow("Open at Login", detail: controller.loginNeedsApproval
                                       ? "Finish enabling Pasteds in Login Items." : "Keep the shelf ready after you sign in.") {
                                if controller.loginNeedsApproval {
                                    Button("Open Login Items…", action: controller.openLoginItems)
                                        .buttonStyle(SettingsButtonStyle(prominent: true))
                                } else {
                                    Toggle("Open at Login", isOn: Binding(
                                        get: { controller.loginEnabled }, set: controller.setLaunchAtLogin
                                    ))
                                    .toggleStyle(SettingsSwitch())
                                }
                            }
                            Hairline()
                            SettingRow("Open clipboard", detail: controller.isRecordingShortcut
                                       ? "Press the new shortcut. Esc cancels." : "From any app. Click to change.") {
                                HStack(spacing: 10) {
                                    if controller.shortcut != .standard, !controller.isRecordingShortcut {
                                        Button("Reset") { controller.recordShortcut(.standard) }
                                            .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(Accent.text)
                                            .help("Use ⇧⌘V again")
                                    }
                                    ShortcutRecorder(shortcut: controller.shortcut, isRecording: $controller.isRecordingShortcut,
                                                     onRecord: controller.recordShortcut)
                                }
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
                                            .buttonStyle(SettingsButtonStyle())
                                    }
                                } else {
                                    Button("Allow…", action: controller.openAccessibility)
                                        .buttonStyle(SettingsButtonStyle(prominent: true))
                                }
                            }
                        }
                        if let error = controller.shortcutError ?? controller.systemError {
                            Text(error).font(.system(size: 11.5)).foregroundStyle(.red)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 4)
                        }
                    }

                    section("06 — Updates") {
                        UpdateRow(updates: updates)
                        Hairline()
                        SettingRow("Check automatically", detail: "Looks at GitHub once a day. Nothing installs on its own.") {
                            Toggle("Check for updates automatically", isOn: $updates.checksAutomatically)
                                .toggleStyle(SettingsSwitch())
                        }
                    }
                }
                .padding(.horizontal, 28).padding(.top, 2).padding(.bottom, 26)
            }
            .scrollIndicators(.automatic)

            footer
        }
        .frame(width: 540, height: SettingsController.windowHeight)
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
        SettingsSection(title, content: content)
    }
}
