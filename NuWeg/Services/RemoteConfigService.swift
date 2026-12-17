import Foundation
import Observation

/// Leest het instellingenbestand op internet: daglimiet en de noodknop voor navigatie.
@MainActor
@Observable
final class RemoteConfigService {
    static let shared = RemoteConfigService()

    private(set) var config: RemoteConfig
    private var lastFetch: Date?

    private static let cacheKey = "remote.config"
    private static let counterKey = "navigation.counter"
    private static let refreshInterval: TimeInterval = 15 * 60

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.cacheKey),
           let cached = try? JSONDecoder().decode(RemoteConfig.self, from: data) {
            config = cached
        } else {
            config = .fallback
        }
    }

    func refreshIfNeeded(force: Bool = false) async {
        if !force, let lastFetch, Date().timeIntervalSince(lastFetch) < Self.refreshInterval { return }
        guard let url = AppConfig.remoteConfigURL else { return }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.setValue(AppConfig.proxyClientID, forHTTPHeaderField: "X-NuWeg-Client")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let fresh = try? JSONDecoder().decode(RemoteConfig.self, from: data)
        else { return }
        config = fresh
        lastFetch = Date()
        UserDefaults.standard.set(data, forKey: Self.cacheKey)
    }

    // MARK: Daglimiet

    private var counter: DailyNavigationCounter {
        get {
            guard let data = UserDefaults.standard.data(forKey: Self.counterKey),
                  let value = try? JSONDecoder().decode(DailyNavigationCounter.self, from: data)
            else { return DailyNavigationCounter() }
            return value
        }
        set {
            UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Self.counterKey)
        }
    }

    func allowance(isPremium: Bool) -> NavigationAllowance {
        NavigationAllowance.evaluate(config: config, counter: counter, isPremium: isPremium, now: Date())
    }

    func registerNavigation() {
        var value = counter
        value.registerNavigation(now: Date())
        counter = value
    }

    var remoteMessage: String? {
        Locale.current.language.languageCode?.identifier == "nl" ? config.messageNL : (config.messageEN ?? config.messageNL)
    }
}
