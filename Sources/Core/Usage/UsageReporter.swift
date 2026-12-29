import Foundation
import Combine

/// Tells the people who make Pasteds which features are used and where it crashed. Off until the person agrees,
/// and it never sends anything they copy or type.
///
/// Each feature is reported at most once a day, so the numbers say how many copies used it, not how often.
@MainActor
final class UsageReporter: ObservableObject {
    static let shared = UsageReporter()

    /// PostHog's address and the shared project's key. The key is public: it can only send, never read.
    static let address = URL(string: "https://eu.i.posthog.com/i/v0/e/")!
    static let projectKey = "phc_uvgZNjAqJ2JqQQNRDiovqXyECt29xJ94yDT9dJpw8EUp"

    /// Sends one event and says whether it arrived.
    typealias Send = @MainActor ([String: Any]) async -> Bool

    @Published private(set) var isOn: Bool
    /// True on the second launch, if the person hasn't been asked yet.
    private(set) var shouldAsk = false

    private enum Keys {
        static let isOn = PreferenceKeys.sharesUsage
        static let agreedAt = PreferenceKeys.sharesUsageSince
        static let launchedBefore = PreferenceKeys.launchedBefore
        static let anonymousID = PreferenceKeys.usageID
        static let lastSent = PreferenceKeys.usageLastSent
        static let crashesSentUntil = PreferenceKeys.crashesSentUntil
    }
    private let defaults: UserDefaults
    private let bundleID: String
    private let crashFolder: URL
    private let send: Send
    /// On their way, so using a feature twice in a row doesn't send it twice. Holds the agreement and the name.
    private var sending: Set<String> = []

    init(defaults: UserDefaults = .standard, bundleID: String = Bundle.main.bundleIdentifier ?? "",
         crashFolder: URL = URL.libraryDirectory.appending(path: "Logs/DiagnosticReports"),
         send: @escaping Send = UsageReporter.post) {
        self.defaults = defaults
        self.bundleID = bundleID
        self.crashFolder = crashFolder
        self.send = send
        isOn = defaults.bool(forKey: Keys.isOn)
    }

    /// Called once at launch.
    func start() {
        shouldAsk = defaults.object(forKey: Keys.isOn) == nil && defaults.bool(forKey: Keys.launchedBefore)
        defaults.set(true, forKey: Keys.launchedBefore)
        guard isOn else { return }
        sendOnceToday("app_used")
        Task {
            // Leave launch alone; look a little later.
            try? await Task.sleep(for: .seconds(5))
            await sendNewCrashes()
        }
    }

    /// The person's answer, from the question or from Settings. Off forgets the anonymous ID as well.
    func setSharing(_ share: Bool) {
        shouldAsk = false
        defaults.set(share, forKey: Keys.isOn)
        if share {
            // A new number for every yes, so nothing connects it to an earlier one.
            defaults.set(UUID().uuidString, forKey: Keys.anonymousID)
            defaults.removeObject(forKey: Keys.lastSent)
            // Only what happens from now on: they hadn't agreed to share earlier crashes.
            defaults.set(Date(), forKey: Keys.agreedAt)
            defaults.set(Date(), forKey: Keys.crashesSentUntil)
        } else {
            for key in [Keys.anonymousID, Keys.agreedAt, Keys.lastSent, Keys.crashesSentUntil] { defaults.removeObject(forKey: key) }
        }
        isOn = share
        if share { sendOnceToday("app_used") }
    }

    func used(_ feature: UsageFeature) {
        sendOnceToday("app_used")
        sendOnceToday("feature_used", feature: feature)
    }

    private func sendOnceToday(_ event: String, feature: UsageFeature? = nil) {
        let name = feature?.rawValue ?? event
        let now = Date()
        let today = now.formatted(.iso8601.year().month().day())
        guard let agreement, lastSent[name] != today, sending.insert(agreement + name).inserted else { return }
        let event = self.event(event, feature.map { ["feature": $0.rawValue] } ?? [:], at: now, from: agreement)
        Task {
            defer { sending.remove(agreement + name) }
            // Turned off before it left: don't send it. Turned off on its way: remember nothing.
            guard agreement == self.agreement, await send(event), agreement == self.agreement else { return }
            lastSent[name] = today
        }
    }

    /// The random number reports are sent with, and nil while sharing is off. It's new after every yes, so work that
    /// started under an earlier yes can tell. It's read from the settings each time, because the person may have
    /// changed their answer in another open copy of the app.
    private var agreement: String? {
        isOn && defaults.bool(forKey: Keys.isOn) ? defaults.string(forKey: Keys.anonymousID) : nil
    }

    /// macOS writes a crash down when it happens; Pasteds finds it the next time it opens.
    func sendNewCrashes() async {
        guard let agreement, let agreedAt = defaults.object(forKey: Keys.agreedAt) as? Date,
              let sentUntil = defaults.object(forKey: Keys.crashesSentUntil) as? Date else { return }
        let (bundleID, folder) = (bundleID, crashFolder)
        let crashes = await Task.detached(priority: .utility) {
            CrashReport.all(since: agreedAt, writtenAfter: sentUntil, bundleID: bundleID, in: folder)
        }.value
        // An app that crashes over and over shouldn't send every one of them.
        for crash in crashes.suffix(5) {
            let event = event("$exception", crash.report.properties, at: crash.report.date, from: agreement)
            guard agreement == self.agreement, await send(event), agreement == self.agreement else { return }
            defaults.set(crash.written, forKey: Keys.crashesSentUntil)
        }
    }

    private var lastSent: [String: String] {
        get { defaults.dictionary(forKey: Keys.lastSent) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: Keys.lastSent) }
    }

    /// Everything that is sent, in one place.
    private func event(_ name: String, _ properties: [String: Any], at date: Date, from agreement: String) -> [String: Any] {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        var all: [String: Any] = [
            "app": "pasteds", "source": "mac",
            "app_version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?",
            "macos_version": "\(system.majorVersion).\(system.minorVersion)",
            // No profile of a person, and no guess at where they are.
            "$process_person_profile": false, "$geoip_disable": true,
        ]
        all.merge(properties) { _, new in new }
        return ["api_key": Self.projectKey, "event": name, "distinct_id": agreement,
                "timestamp": date.formatted(.iso8601), "properties": all]
    }

    private static func post(_ event: [String: Any]) async -> Bool {
        guard let body = try? JSONSerialization.data(withJSONObject: event) else { return false }
        var request = URLRequest(url: address, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Ephemeral: no cookies and nothing left on disk.
        let answer = try? await URLSession(configuration: .ephemeral).data(for: request)
        return (answer?.1 as? HTTPURLResponse)?.statusCode == 200
    }
}
