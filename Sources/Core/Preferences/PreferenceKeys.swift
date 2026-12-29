import Foundation

/// Every key Pasteds stores in UserDefaults, in one place.
enum PreferenceKeys {
    static let appearance = "pasteds.appearance"
    static let pauseCapture = "pasteds.pauseCapture"
    static let pasteSeparator = "pasteds.pasteSeparator"
    static let checkForUpdates = "pasteds.checkForUpdates"
    static let lastUpdateCheck = "pasteds.lastUpdateCheck"
    static let latestVersionSeen = "pasteds.latestVersionSeen"
    static let ignoredApps = "pasteds.ignoredApps"
    static let historyLimit = "pasteds.historyLimit"
    static let historyLifetime = "pasteds.historyLifetime"
    static let clearOnQuit = "pasteds.clearOnQuit"
    static let shortcut = "pasteds.shortcut"
    static let sharesUsage = "pasteds.sharesUsage"
    static let sharesUsageSince = "pasteds.sharesUsageSince"
    static let launchedBefore = "pasteds.launchedBefore"
    static let usageID = "pasteds.usageID"
    static let usageLastSent = "pasteds.usageLastSent"
    static let crashesSentUntil = "pasteds.crashesSentUntil"

    /// Keys that already existed under the old "pastel." prefix.
    private static let all = [appearance, pauseCapture, pasteSeparator, checkForUpdates, lastUpdateCheck, latestVersionSeen]

    /// Before the rename every key began with "pastel.". Moves each old value to its
    /// new key so updating keeps people's settings. Safe to call any number of times.
    static func migrate(_ defaults: UserDefaults) {
        for key in all {
            let old = "pastel." + key.dropFirst("pasteds.".count)
            guard let value = defaults.object(forKey: old) else { continue }
            if defaults.object(forKey: key) == nil { defaults.set(value, forKey: key) }
            defaults.removeObject(forKey: old)
        }
    }
}
