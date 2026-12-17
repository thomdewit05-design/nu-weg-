import Foundation

/// Grenzen van de gratis versie uit het hoofdstuk Functies versie 1.
public enum FreeTier {
    public static let maxFavoritePlaces = 3
    public static let maxRecurringTrips = 1
    public static let defaultNavigatedTripsPerDay = 3

    public static func canAddFavorite(currentCount: Int, isPremium: Bool) -> Bool {
        isPremium || currentCount < maxFavoritePlaces
    }

    public static func canAddRecurringTrip(currentCount: Int, isPremium: Bool) -> Bool {
        isPremium || currentCount < maxRecurringTrips
    }
}

/// Instellingenbestand op internet: bepaalt de daglimiet en kan navigatie tijdelijk uitzetten,
/// zonder nieuwe app-versie.
public struct RemoteConfig: Equatable, Codable, Sendable {
    public var navigationEnabled: Bool
    public var freeNavigationsPerDay: Int
    /// Bovengrens voor premium, als rem bij misbruik. 0 betekent onbeperkt.
    public var premiumNavigationsPerDay: Int
    /// Maximaal aantal keren herberekenen binnen één rit.
    public var maxReroutesPerTrip: Int
    /// Kaarttegels langs de route vooraf laden. Standaard uit: eerst de voorwaarden van de kaartdienst nagaan.
    public var prefetchTiles: Bool
    /// Optioneel: ander routeprofiel voor de brommobiel (fase 7).
    public var microcarCosting: String?
    public var microcarOptions: [String: JSONValue]?
    /// Optioneel bericht dat de app toont als navigatie uit staat.
    public var messageNL: String?
    public var messageEN: String?

    public static let fallback = RemoteConfig(
        navigationEnabled: true,
        freeNavigationsPerDay: FreeTier.defaultNavigatedTripsPerDay,
        premiumNavigationsPerDay: 0,
        maxReroutesPerTrip: 8,
        prefetchTiles: false,
        microcarCosting: nil,
        microcarOptions: nil,
        messageNL: nil,
        messageEN: nil
    )

    public init(
        navigationEnabled: Bool,
        freeNavigationsPerDay: Int,
        premiumNavigationsPerDay: Int,
        maxReroutesPerTrip: Int,
        prefetchTiles: Bool = false,
        microcarCosting: String?,
        microcarOptions: [String: JSONValue]?,
        messageNL: String?,
        messageEN: String?
    ) {
        self.navigationEnabled = navigationEnabled
        self.freeNavigationsPerDay = freeNavigationsPerDay
        self.premiumNavigationsPerDay = premiumNavigationsPerDay
        self.maxReroutesPerTrip = maxReroutesPerTrip
        self.prefetchTiles = prefetchTiles
        self.microcarCosting = microcarCosting
        self.microcarOptions = microcarOptions
        self.messageNL = messageNL
        self.messageEN = messageEN
    }

    /// Ontbrekende velden vallen terug op de ingebouwde waarden, zodat een oud of half bestand niets breekt.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = RemoteConfig.fallback
        navigationEnabled = try container.decodeIfPresent(Bool.self, forKey: .navigationEnabled) ?? fallback.navigationEnabled
        freeNavigationsPerDay = try container.decodeIfPresent(Int.self, forKey: .freeNavigationsPerDay) ?? fallback.freeNavigationsPerDay
        premiumNavigationsPerDay = try container.decodeIfPresent(Int.self, forKey: .premiumNavigationsPerDay) ?? fallback.premiumNavigationsPerDay
        maxReroutesPerTrip = try container.decodeIfPresent(Int.self, forKey: .maxReroutesPerTrip) ?? fallback.maxReroutesPerTrip
        prefetchTiles = try container.decodeIfPresent(Bool.self, forKey: .prefetchTiles) ?? fallback.prefetchTiles
        microcarCosting = try container.decodeIfPresent(String.self, forKey: .microcarCosting)
        microcarOptions = try container.decodeIfPresent([String: JSONValue].self, forKey: .microcarOptions)
        messageNL = try container.decodeIfPresent(String.self, forKey: .messageNL)
        messageEN = try container.decodeIfPresent(String.self, forKey: .messageEN)
    }

    public var microcarProfile: RoutingProfile? {
        guard let microcarCosting else { return nil }
        return RoutingProfile(costing: microcarCosting, options: microcarOptions ?? [:])
    }
}

/// Telt genavigeerde ritten per kalenderdag.
public struct DailyNavigationCounter: Equatable, Codable, Sendable {
    public var dayKey: String
    public var count: Int

    public init(dayKey: String = "", count: Int = 0) {
        self.dayKey = dayKey
        self.count = count
    }

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    public func usedToday(now: Date, calendar: Calendar = .current) -> Int {
        dayKey == Self.dayKey(for: now, calendar: calendar) ? count : 0
    }

    public mutating func registerNavigation(now: Date, calendar: Calendar = .current) {
        let key = Self.dayKey(for: now, calendar: calendar)
        if dayKey == key {
            count += 1
        } else {
            dayKey = key
            count = 1
        }
    }
}

public enum NavigationAllowance: Equatable, Sendable {
    case allowed(remaining: Int?)
    case dailyLimitReached(limit: Int)
    case disabledRemotely

    public static func evaluate(
        config: RemoteConfig,
        counter: DailyNavigationCounter,
        isPremium: Bool,
        now: Date,
        calendar: Calendar = .current
    ) -> NavigationAllowance {
        guard config.navigationEnabled else { return .disabledRemotely }
        let limit = isPremium ? config.premiumNavigationsPerDay : config.freeNavigationsPerDay
        if isPremium, limit <= 0 { return .allowed(remaining: nil) }
        let used = counter.usedToday(now: now, calendar: calendar)
        return used >= limit ? .dailyLimitReached(limit: limit) : .allowed(remaining: limit - used)
    }
}
