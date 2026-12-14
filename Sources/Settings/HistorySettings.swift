import SwiftUI

/// How long and how much history Pasteds keeps.
struct HistorySettings: View {
    @ObservedObject var settings: AppSettings
    var onClearHistory: () -> Void

    var body: some View {
        SettingsSection("03 — History") {
            SettingRow("Keep clips for", detail: "Clips saved to groups are always kept.") {
                SlidingSegments(selection: $settings.historyLifetime, label: "Keep clips for",
                                options: HistoryLifetime.allCases.map { ($0, $0.title) })
            }
            Hairline()
            SettingRow("Keep up to", detail: "The oldest clips go first.") {
                SlidingSegments(selection: $settings.historyLimit, label: "Keep up to this many clips",
                                options: HistoryLimit.allCases.map { ($0, $0.title) })
            }
            Hairline()
            SettingRow("Clear when quitting", detail: "Start each session with an empty history.") {
                Toggle("Clear history when quitting", isOn: $settings.clearOnQuit).toggleStyle(SettingsSwitch())
            }
            Hairline()
            SettingRow("Clear now", detail: "Clips saved to groups are kept.") {
                Button("Clear History…", action: onClearHistory).buttonStyle(SettingsButtonStyle())
            }
        }
    }
}
