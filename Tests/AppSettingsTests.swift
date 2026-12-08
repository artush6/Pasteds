import AppKit

@main
struct AppSettingsTests {
    @MainActor static func main() {
        let suite = "PastelSettingsTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let fresh = AppSettings(defaults: defaults, appliesAppearance: false)
        precondition(fresh.theme == .system)
        precondition(!fresh.pauseCapture)
        precondition(fresh.pasteSeparator == .newline)
        fresh.theme = .dark
        fresh.pauseCapture = true
        fresh.pasteSeparator = .blankLine
        let restored = AppSettings(defaults: defaults, appliesAppearance: false)
        precondition(restored.theme == .dark)
        precondition(restored.pauseCapture)
        precondition(restored.pasteSeparator.stringValue == "\n\n")
        restored.theme = .light
        restored.pauseCapture = false
        restored.pasteSeparator = .space
        let changed = AppSettings(defaults: defaults, appliesAppearance: false)
        precondition(changed.theme == .light && !changed.pauseCapture && changed.pasteSeparator.stringValue == " ")
        defaults.set("unrecognized", forKey: "pastel.appearance")
        defaults.set("unrecognized", forKey: "pastel.pasteSeparator")
        let repaired = AppSettings(defaults: defaults, appliesAppearance: false)
        precondition(repaired.theme == .system && repaired.pasteSeparator == .newline)
        precondition(AppTheme.light.appearanceName == .aqua && AppTheme.dark.appearanceName == .darkAqua)
        precondition(AppTheme.system.appearanceName == nil)
        print("PASS: preference defaults, roundtrip persistence, invalid-value fallback, theme mappings, and paste separators")
    }
}
