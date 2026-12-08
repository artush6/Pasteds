import AppKit
import Combine

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var appearanceName: NSAppearance.Name? {
        switch self {
        case .system: nil
        case .light: .aqua
        case .dark: .darkAqua
        }
    }
}

enum PasteSeparator: String, CaseIterable, Identifiable {
    case newline, blankLine, space
    var id: String { rawValue }
    var title: String {
        switch self {
        case .newline: "New line"
        case .blankLine: "Blank line"
        case .space: "Space"
        }
    }
    var stringValue: String {
        switch self {
        case .newline: "\n"
        case .blankLine: "\n\n"
        case .space: " "
        }
    }
}

/// Preferences live in UserDefaults, separately from clipboard history.
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let defaults: UserDefaults
    private let appliesAppearance: Bool

    @Published var theme: AppTheme {
        didSet {
            defaults.set(theme.rawValue, forKey: "pastel.appearance")
            applyAppearance()
        }
    }
    @Published var pauseCapture: Bool {
        didSet { defaults.set(pauseCapture, forKey: "pastel.pauseCapture") }
    }
    @Published var pasteSeparator: PasteSeparator {
        didSet { defaults.set(pasteSeparator.rawValue, forKey: "pastel.pasteSeparator") }
    }

    init(defaults: UserDefaults = .standard, appliesAppearance: Bool = true) {
        self.defaults = defaults
        self.appliesAppearance = appliesAppearance
        theme = AppTheme(rawValue: defaults.string(forKey: "pastel.appearance") ?? "") ?? .system
        pauseCapture = defaults.bool(forKey: "pastel.pauseCapture")
        pasteSeparator = PasteSeparator(rawValue: defaults.string(forKey: "pastel.pasteSeparator") ?? "") ?? .newline
    }

    func applyAppearance() {
        guard appliesAppearance, NSApp != nil else { return }
        NSApp.appearance = theme.appearanceName.flatMap(NSAppearance.init(named:))
        // Clear any window override so both existing windows and popovers inherit the app.
        for window in NSApp.windows { window.appearance = nil }
    }
}
