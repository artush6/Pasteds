import AppKit

@main
struct AppSettingsTests {
    @MainActor static func main() {
        let suite = "PastedsSettingsTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let fresh = AppSettings(defaults: defaults, appliesAppearance: false)
        precondition(fresh.theme == .system)
        precondition(!fresh.pauseCapture)
        precondition(fresh.pasteSeparator == .newline)
        precondition(fresh.ignoredApps == AppSettings.defaultIgnoredApps, "Password managers are ignored by default")
        precondition(fresh.historyLimit == .fiveHundred && fresh.historyLifetime == .forever && !fresh.clearOnQuit)
        fresh.ignoredApps = []
        fresh.ignore(bundleID: "com.example.Bank")
        fresh.ignore(bundleID: "com.example.Bank")
        fresh.historyLimit = .hundred
        fresh.historyLifetime = .week
        fresh.clearOnQuit = true
        let reloaded = AppSettings(defaults: defaults, appliesAppearance: false)
        precondition(reloaded.ignoredApps == ["com.example.Bank"], "An emptied list stays empty and holds no duplicates")
        precondition(reloaded.historyLimit == .hundred && reloaded.historyLifetime == .week && reloaded.clearOnQuit)
        precondition(HistoryLifetime.day.duration == 86_400 && HistoryLifetime.forever.duration == nil)
        precondition(reloaded.shortcut == .standard && Shortcut.standard.display == "⇧⌘V")
        let custom = Shortcut(keyCode: 49, modifiers: [.control, .option], key: "Space")
        reloaded.shortcut = custom
        precondition(AppSettings(defaults: defaults, appliesAppearance: false).shortcut == custom, "A recorded shortcut persists")
        precondition(custom.symbols == ["⌃", "⌥", "Space"])
        defaults.set(Data("not json".utf8), forKey: PreferenceKeys.shortcut)
        precondition(AppSettings(defaults: defaults, appliesAppearance: false).shortcut == .standard, "A damaged shortcut falls back to ⇧⌘V")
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
        defaults.set("unrecognized", forKey: PreferenceKeys.appearance)
        defaults.set("unrecognized", forKey: PreferenceKeys.pasteSeparator)
        let repaired = AppSettings(defaults: defaults, appliesAppearance: false)
        precondition(repaired.theme == .system && repaired.pasteSeparator == .newline)
        precondition(AppTheme.light.appearanceName == .aqua && AppTheme.dark.appearanceName == .darkAqua)
        precondition(AppTheme.system.appearanceName == nil)

        // Settings saved before the rename, under "pastel." keys, survive the update once.
        let legacySuite = "PastedsLegacySettingsTests-" + UUID().uuidString
        let legacy = UserDefaults(suiteName: legacySuite)!
        defer { legacy.removePersistentDomain(forName: legacySuite) }
        legacy.set("dark", forKey: "pastel.appearance")
        legacy.set(true, forKey: "pastel.pauseCapture")
        legacy.set(PasteSeparator.space.rawValue, forKey: "pastel.pasteSeparator")
        let migrated = AppSettings(defaults: legacy, appliesAppearance: false)
        precondition(migrated.theme == .dark && migrated.pauseCapture && migrated.pasteSeparator == .space)
        precondition(legacy.object(forKey: "pastel.appearance") == nil, "old keys are removed after moving")
        // A value already saved under the new key wins over a stale old one.
        legacy.set("light", forKey: "pastel.appearance")
        precondition(AppSettings(defaults: legacy, appliesAppearance: false).theme == .dark)
        print("PASS: preference defaults, roundtrip persistence, invalid-value fallback, theme mappings, paste separators, ignored apps, history limits, shortcuts, and legacy key migration")
    }
}
