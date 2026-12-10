import AppKit
import SwiftUI

/// Where this copy stands, and the one thing to do about it.
struct UpdateRow: View {
    @ObservedObject var updates: UpdateChecker

    var body: some View {
        switch updates.state {
        case .available(let version) where updates.downloadStarted:
            SettingRow("Pasteds \(version) is downloading", detail: "Quit Pasteds, open Pasteds.dmg, and drag it into Applications.") {
                HStack(spacing: 8) {
                    Button("Download Again", action: updates.download).buttonStyle(SettingsButtonStyle())
                    Button("Quit Pasteds") { NSApp.terminate(nil) }.buttonStyle(SettingsButtonStyle(prominent: true))
                }
            }
        case .available(let version):
            SettingRow("Pasteds \(version) is available", detail: "You have \(updates.currentVersion).") {
                HStack(spacing: 8) {
                    Button("What’s New", action: updates.openReleaseNotes).buttonStyle(SettingsButtonStyle())
                    Button("Download", action: updates.download).buttonStyle(SettingsButtonStyle(prominent: true))
                }
            }
        case .checking:
            SettingRow("Checking for updates…", detail: "Version \(updates.currentVersion)") {
                ProgressView().controlSize(.small).tint(Accent.bright)
            }
        case .failed(let message):
            SettingRow("Couldn’t check for updates", detail: message) {
                Button("Try Again", action: updates.checkNow).buttonStyle(SettingsButtonStyle())
            }
        case .upToDate, .idle:
            SettingRow(updates.state == .upToDate ? "Pasteds is up to date" : "Updates",
                       detail: lastCheckedText) {
                Button("Check Now", action: updates.checkNow).buttonStyle(SettingsButtonStyle())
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
