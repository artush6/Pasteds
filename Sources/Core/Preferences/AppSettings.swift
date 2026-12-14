import AppKit
import Combine

/// Preferences live in UserDefaults, separately from clipboard history.
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let defaults: UserDefaults
    private let appliesAppearance: Bool

    @Published var theme: AppTheme {
        didSet {
            defaults.set(theme.rawValue, forKey: PreferenceKeys.appearance)
            applyAppearance()
        }
    }
    @Published var pauseCapture: Bool {
        didSet { defaults.set(pauseCapture, forKey: PreferenceKeys.pauseCapture) }
    }
    @Published var pasteSeparator: PasteSeparator {
        didSet { defaults.set(pasteSeparator.rawValue, forKey: PreferenceKeys.pasteSeparator) }
    }
    /// Bundle identifiers of apps whose copies are never saved.
    @Published var ignoredApps: [String] {
        didSet { defaults.set(ignoredApps, forKey: PreferenceKeys.ignoredApps) }
    }
    @Published var historyLimit: HistoryLimit {
        didSet { defaults.set(historyLimit.rawValue, forKey: PreferenceKeys.historyLimit) }
    }
    @Published var historyLifetime: HistoryLifetime {
        didSet { defaults.set(historyLifetime.rawValue, forKey: PreferenceKeys.historyLifetime) }
    }
    @Published var clearOnQuit: Bool {
        didSet { defaults.set(clearOnQuit, forKey: PreferenceKeys.clearOnQuit) }
    }
    /// The shortcut that opens the shelf from any app.
    @Published var shortcut: Shortcut {
        didSet { defaults.set(try? JSONEncoder().encode(shortcut), forKey: PreferenceKeys.shortcut) }
    }

    /// Password managers that don't always mark their copies as concealed. Ignored until removed.
    static let defaultIgnoredApps = [
        "com.1password.1password", "com.agilebits.onepassword7", "com.bitwarden.desktop",
        "com.apple.Passwords", "com.apple.keychainaccess",
    ]

    init(defaults: UserDefaults = .standard, appliesAppearance: Bool = true) {
        self.defaults = defaults
        self.appliesAppearance = appliesAppearance
        PreferenceKeys.migrate(defaults)
        theme = AppTheme(rawValue: defaults.string(forKey: PreferenceKeys.appearance) ?? "") ?? .system
        pauseCapture = defaults.bool(forKey: PreferenceKeys.pauseCapture)
        pasteSeparator = PasteSeparator(rawValue: defaults.string(forKey: PreferenceKeys.pasteSeparator) ?? "") ?? .newline
        ignoredApps = defaults.stringArray(forKey: PreferenceKeys.ignoredApps) ?? Self.defaultIgnoredApps
        historyLimit = HistoryLimit(rawValue: defaults.integer(forKey: PreferenceKeys.historyLimit)) ?? .fiveHundred
        historyLifetime = HistoryLifetime(rawValue: defaults.string(forKey: PreferenceKeys.historyLifetime) ?? "") ?? .forever
        clearOnQuit = defaults.bool(forKey: PreferenceKeys.clearOnQuit)
        shortcut = defaults.data(forKey: PreferenceKeys.shortcut)
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .standard
    }

    func ignore(bundleID: String) {
        guard !ignoredApps.contains(bundleID) else { return }
        ignoredApps.append(bundleID)
    }

    func applyAppearance() {
        guard appliesAppearance, NSApp != nil else { return }
        NSApp.appearance = theme.appearanceName.flatMap(NSAppearance.init(named:))
        // Clear any window override so both existing windows and popovers inherit the app.
        for window in NSApp.windows { window.appearance = nil }
    }
}
