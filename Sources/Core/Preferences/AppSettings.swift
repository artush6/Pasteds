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

    init(defaults: UserDefaults = .standard, appliesAppearance: Bool = true) {
        self.defaults = defaults
        self.appliesAppearance = appliesAppearance
        PreferenceKeys.migrate(defaults)
        theme = AppTheme(rawValue: defaults.string(forKey: PreferenceKeys.appearance) ?? "") ?? .system
        pauseCapture = defaults.bool(forKey: PreferenceKeys.pauseCapture)
        pasteSeparator = PasteSeparator(rawValue: defaults.string(forKey: PreferenceKeys.pasteSeparator) ?? "") ?? .newline
    }

    func applyAppearance() {
        guard appliesAppearance, NSApp != nil else { return }
        NSApp.appearance = theme.appearanceName.flatMap(NSAppearance.init(named:))
        // Clear any window override so both existing windows and popovers inherit the app.
        for window in NSApp.windows { window.appearance = nil }
    }
}
