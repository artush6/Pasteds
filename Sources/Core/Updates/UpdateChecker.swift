import AppKit
import Combine

/// Learns about new versions by reading the version number on the repository's main branch.
/// It never downloads or installs anything by itself: a new version is offered, and the person
/// downloads the disk image and drags it into Applications, exactly like the first install.
@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    /// The Info.plist on main is the single source of truth for the latest version.
    static let manifestURL = URL(string: "https://raw.githubusercontent.com/artush6/Pasteds/main/Resources/Info.plist")!
    /// scripts/release.sh uploads the disk image under this stable name.
    static let downloadURL = URL(string: "https://github.com/artush6/Pasteds/releases/latest/download/Pasteds.dmg")!
    static let releaseNotesURL = URL(string: "https://github.com/artush6/Pasteds/releases/latest")!

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String)
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var lastChecked: Date?
    /// Set once the disk image has been opened in the browser: what's left is quitting and replacing.
    @Published private(set) var downloadStarted = false
    @Published var checksAutomatically: Bool {
        didSet {
            defaults.set(checksAutomatically, forKey: Keys.automatic)
            scheduleAutomaticChecks()
        }
    }

    let currentVersion: String
    var availableVersion: String? {
        if case .available(let version) = state { version } else { nil }
    }

    private enum Keys {
        static let automatic = PreferenceKeys.checkForUpdates
        static let lastChecked = PreferenceKeys.lastUpdateCheck
        static let latestSeen = PreferenceKeys.latestVersionSeen
    }
    private static let interval: TimeInterval = 24 * 60 * 60
    private let defaults: UserDefaults
    private var timer: Timer?
    private var task: Task<Void, Never>?

    init(defaults: UserDefaults = .standard,
         currentVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0") {
        self.defaults = defaults
        self.currentVersion = currentVersion
        PreferenceKeys.migrate(defaults)
        checksAutomatically = defaults.object(forKey: Keys.automatic) as? Bool ?? true
        lastChecked = defaults.object(forKey: Keys.lastChecked) as? Date
        // Remember a version found earlier, so the offer survives a relaunch without a new request.
        if let seen = defaults.string(forKey: Keys.latestSeen), Self.isVersion(seen, newerThan: currentVersion) {
            state = .available(version: seen)
        }
    }

    /// Called once at launch. With automatic checks on, looks at most once a day.
    func start() {
        scheduleAutomaticChecks()
    }

    func checkNow() {
        task?.cancel()
        task = Task { await check() }
    }

    func download() {
        NSWorkspace.shared.open(Self.downloadURL)
        downloadStarted = true
    }

    func openReleaseNotes() {
        NSWorkspace.shared.open(Self.releaseNotesURL)
    }

    private func scheduleAutomaticChecks() {
        timer?.invalidate()
        timer = nil
        guard checksAutomatically else { return }
        // A gentle hourly tick; the request itself happens only once a day has passed.
        timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
        timer?.tolerance = 10 * 60
        // Leave launch alone; look a little later.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            self?.checkIfDue()
        }
    }

    private func checkIfDue() {
        guard checksAutomatically, state != .checking else { return }
        if let lastChecked, Date().timeIntervalSince(lastChecked) < Self.interval { return }
        checkNow()
    }

    private func check() async {
        state = .checking
        var request = URLRequest(url: Self.manifestURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("Pasteds/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let latest = Self.version(fromPlist: data) else {
                throw URLError(.badServerResponse)
            }
            guard !Task.isCancelled else { return }
            lastChecked = Date()
            defaults.set(lastChecked, forKey: Keys.lastChecked)
            defaults.set(latest, forKey: Keys.latestSeen)
            state = Self.isVersion(latest, newerThan: currentVersion) ? .available(version: latest) : .upToDate
        } catch {
            guard !Task.isCancelled else { return }
            state = .failed("Couldn’t reach GitHub. Check your connection and try again.")
        }
    }

    // MARK: Pure helpers (covered by Tests/Updates/UpdateTests.swift)

    nonisolated static func version(fromPlist data: Data) -> String? {
        let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        guard let version = (plist?["CFBundleShortVersionString"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !version.isEmpty else { return nil }
        return version
    }

    /// Compares dotted numeric versions: 1.10 is newer than 1.9, and 1.2 equals 1.2.0.
    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        func parts(_ version: String) -> [Int] {
            version.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        }
        let a = parts(candidate), b = parts(current)
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0
            let y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }
}
