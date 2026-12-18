import Foundation

/// Instellingen die per build verschillen. Ze komen uit `Config/*.xcconfig` via Info.plist,
/// zodat er geen sleutels of adressen in de code staan.
enum AppConfig {
    private static func string(_ key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.hasPrefix("$(") ? nil : trimmed
    }

    /// Het tussenstation (Cloudflare Worker) dat de sleutel van de routedienst bewaart.
    /// De app kent de sleutel zelf niet.
    static var proxyBaseURL: URL? {
        string("NWRouteProxyHost").flatMap { URL(string: "https://\($0)") }
    }

    static var remoteConfigURL: URL? { proxyBaseURL?.appendingPathComponent("config.json") }

    /// Waar de kaartgegevens voor routes op het toestel te downloaden zijn (zie
    /// `.github/workflows/build-map-data.yml`). Een gewoon bestand, geen dienst met een sleutel.
    static func mapDataURL(file: String) -> URL? {
        string("NWMapDataPath").flatMap { URL(string: "https://\($0)/\(file)") }
    }

    /// Het kaartbeeld tijdens het navigeren. Standaard de gratis kaart van OpenFreeMap
    /// (OpenStreetMap-gegevens, geen sleutel nodig); met een eigen tussenstation die kaart.
    static func mapStyleURL(dark: Bool) -> URL? {
        if let proxyBaseURL {
            return proxyBaseURL.appendingPathComponent(dark ? "style-dark.json" : "style.json")
        }
        return URL(string: "https://tiles.openfreemap.org/styles/\(dark ? "dark" : "liberty")")
    }

    /// Publiek kenmerk van de app voor het tussenstation. Geen geheim: het remt alleen toevallig misbruik af.
    static var proxyClientID: String { string("NWProxyClientID") ?? "nuweg-ios" }

    static var privacyURL: URL? { string("NWPrivacyHost").flatMap { URL(string: "https://\($0)/privacy.html") } }
    static var termsURL: URL? { string("NWPrivacyHost").flatMap { URL(string: "https://\($0)/voorwaarden.html") } }

    static var bannerAdUnitID: String? { string("NWAdMobBannerID") }
    static var interstitialAdUnitID: String? { string("NWAdMobInterstitialID") }

    static var refreshTaskID: String {
        (Bundle.main.bundleIdentifier ?? "nl.nuweg.app") + ".refresh"
    }

    enum Product {
        static let monthly = "nuweg.premium.monthly"
        static let yearly = "nuweg.premium.yearly"
        static let lifetime = "nuweg.premium.lifetime"
        static let all = [monthly, yearly, lifetime]
    }

    /// Taal voor gesproken aanwijzingen en de routedienst.
    static var routingLanguage: String {
        Locale.current.language.languageCode?.identifier == "nl" ? "nl-NL" : "en-US"
    }
}

/// Kleine voorkeuren die niet in SwiftData hoeven.
enum Preferences {
    private static var defaults: UserDefaults { .standard }

    private enum Key {
        static let onboarded = "pref.onboarded"
        static let hasGarage = "pref.hasGarage"
        static let acceptedTerms = "pref.acceptedTermsVersion"
        static let seenHolderTip = "pref.seenHolderTip"
        static let useGoogleMaps = "pref.useGoogleMaps"
        static let calendarSync = "pref.calendarSync"
        static let lastInterstitialDay = "pref.lastInterstitialDay"
    }

    static let termsVersion = 1

    static var isOnboarded: Bool {
        get { defaults.bool(forKey: Key.onboarded) }
        set { defaults.set(newValue, forKey: Key.onboarded) }
    }

    static var hasGarage: Bool {
        get { defaults.bool(forKey: Key.hasGarage) }
        set { defaults.set(newValue, forKey: Key.hasGarage) }
    }

    static var hasAcceptedTerms: Bool {
        get { defaults.integer(forKey: Key.acceptedTerms) >= termsVersion }
        set { defaults.set(newValue ? termsVersion : 0, forKey: Key.acceptedTerms) }
    }

    static var hasSeenHolderTip: Bool {
        get { defaults.bool(forKey: Key.seenHolderTip) }
        set { defaults.set(newValue, forKey: Key.seenHolderTip) }
    }

    static var useGoogleMaps: Bool {
        get { defaults.bool(forKey: Key.useGoogleMaps) }
        set { defaults.set(newValue, forKey: Key.useGoogleMaps) }
    }

    static var calendarSyncEnabled: Bool {
        get { defaults.bool(forKey: Key.calendarSync) }
        set { defaults.set(newValue, forKey: Key.calendarSync) }
    }

    static var lastInterstitialDay: String {
        get { defaults.string(forKey: Key.lastInterstitialDay) ?? "" }
        set { defaults.set(newValue, forKey: Key.lastInterstitialDay) }
    }
}
