import SwiftUI

/// Apps whose copies Pasteds never saves, and whether it may share anonymous reports.
struct PrivacySettings: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var usage = UsageReporter.shared
    var onAddApp: () -> Void

    var body: some View {
        SettingsSection("04 — Privacy") {
            SettingRow("Share anonymous reports", detail: "Features used, crashes and a random number. Never your clips.") {
                Toggle("Share anonymous usage and crash reports", isOn: Binding(get: { usage.isOn }, set: usage.setSharing))
                    .toggleStyle(SettingsSwitch())
            }
            Hairline()
            SettingRow("Ignored apps", detail: "Copies made in these apps are never saved.") {
                Button("Add App…", action: onAddApp).buttonStyle(SettingsButtonStyle())
            }
            ForEach(shownApps, id: \.self) { bundleID in
                Hairline()
                row(bundleID)
            }
        }
    }

    /// Default password managers that aren't installed stay ignored but aren't listed.
    private var shownApps: [String] {
        settings.ignoredApps.filter { id in
            !AppSettings.defaultIgnoredApps.contains(id) || AppMeta.shared.name(for: id) != nil
        }
    }

    private func row(_ bundleID: String) -> some View {
        let name = AppMeta.shared.name(for: bundleID)
        return HStack(spacing: 10) {
            if let icon = AppMeta.shared.info(for: bundleID).icon {
                Image(nsImage: icon).resizable().frame(width: 20, height: 20)
            } else {
                Image(systemName: "app.dashed").font(.system(size: 15)).foregroundStyle(.secondary).frame(width: 20)
            }
            Text(name ?? bundleID).font(.system(size: 12.5)).lineLimit(1)
            if name == nil {
                Text("Not installed").font(.system(size: 11)).foregroundStyle(.tertiary)
            }
            Spacer()
            Button {
                settings.ignoredApps.removeAll { $0 == bundleID }
            } label: {
                Image(systemName: "minus.circle.fill").font(.system(size: 14)).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain).help("Save copies from this app again")
            .accessibilityLabel("Stop ignoring \(name ?? bundleID)")
        }
        .padding(.horizontal, 18).frame(height: 40)
    }
}
