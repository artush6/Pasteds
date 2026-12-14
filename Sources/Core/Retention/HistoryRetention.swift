import Combine
import Foundation

/// Keeps history inside the limits chosen in Settings: at launch, whenever a limit
/// changes, and every hour so old clips expire while Pasteds stays open.
@MainActor
final class HistoryRetention {
    private let store: ClipStore
    private let settings: AppSettings
    private var observer: AnyCancellable?
    private var timer: Timer?

    init(store: ClipStore, settings: AppSettings) {
        self.store = store
        self.settings = settings
    }

    func start() {
        // @Published publishes before the property changes, so use the values it sends.
        observer = settings.$historyLimit.combineLatest(settings.$historyLifetime)
            .sink { [weak self] limit, lifetime in
                self?.store.applyRetention(maxItems: limit.rawValue, maxAge: lifetime.duration)
            }
        let timer = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyNow() }
        }
        timer.tolerance = 300
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func applyNow() {
        store.applyRetention(maxItems: settings.historyLimit.rawValue, maxAge: settings.historyLifetime.duration)
    }
}
