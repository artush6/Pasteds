import AppKit

@main
struct UpdateTests {
    @MainActor static func main() {
        let newer = UpdateChecker.isVersion
        precondition(newer("1.3", "1.2"))
        precondition(newer("1.10", "1.9"))
        precondition(newer("2.0", "1.99.9"))
        precondition(newer("1.2.1", "1.2"))
        precondition(!newer("1.2", "1.2"))
        precondition(!newer("1.2.0", "1.2"))
        precondition(!newer("1.1", "1.2"))
        precondition(!newer("1.2", "1.10"))
        precondition(newer("1.3-beta", "1.2"))

        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>CFBundleShortVersionString</key><string> 1.4 </string>
        </dict></plist>
        """
        precondition(UpdateChecker.version(fromPlist: Data(plist.utf8)) == "1.4")
        precondition(UpdateChecker.version(fromPlist: Data("<html>Not found</html>".utf8)) == nil)
        precondition(UpdateChecker.version(fromPlist: Data()) == nil)

        let suite = "PastedsUpdateTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let fresh = UpdateChecker(defaults: defaults, currentVersion: "1.2")
        precondition(fresh.checksAutomatically, "automatic checks default to on")
        precondition(fresh.state == .idle && fresh.availableVersion == nil)
        fresh.checksAutomatically = false
        precondition(!UpdateChecker(defaults: defaults, currentVersion: "1.2").checksAutomatically)

        // A version found earlier is still offered after a relaunch, and forgotten once installed.
        defaults.set("1.3", forKey: PreferenceKeys.latestVersionSeen)
        precondition(UpdateChecker(defaults: defaults, currentVersion: "1.2").availableVersion == "1.3")
        precondition(UpdateChecker(defaults: defaults, currentVersion: "1.3").availableVersion == nil)

        // Preferences saved under the old "pastel." keys carry over after the rename.
        let legacySuite = "PastedsUpdateLegacyTests-" + UUID().uuidString
        let legacy = UserDefaults(suiteName: legacySuite)!
        defer { legacy.removePersistentDomain(forName: legacySuite) }
        legacy.set(false, forKey: "pastel.checkForUpdates")
        legacy.set("1.4", forKey: "pastel.latestVersionSeen")
        let migrated = UpdateChecker(defaults: legacy, currentVersion: "1.3")
        precondition(!migrated.checksAutomatically && migrated.availableVersion == "1.4")
        precondition(legacy.object(forKey: "pastel.checkForUpdates") == nil)
        print("PASS: version ordering, manifest parsing, automatic-check preference, remembered offers, legacy key migration")
    }
}
