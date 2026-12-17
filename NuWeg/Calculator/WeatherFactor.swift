import Foundation

/// Het weer op het vertrekmoment, voor zover het rekenmodel het gebruikt.
public struct WeatherConditions: Equatable, Codable, Sendable {
    public var windSpeedKmh: Double
    /// Richting waar de wind vandaan komt, in graden (0 = noord, 90 = oost).
    public var windFromDegrees: Double
    public var isRaining: Bool
    public var temperatureCelsius: Double

    public init(windSpeedKmh: Double, windFromDegrees: Double, isRaining: Bool, temperatureCelsius: Double) {
        self.windSpeedKmh = windSpeedKmh
        self.windFromDegrees = windFromDegrees
        self.isRaining = isRaining
        self.temperatureCelsius = temperatureCelsius
    }
}

/// Wat het weer met één vervoermiddel doet. De view maakt er de weerregel van,
/// zoals "wind tegen, +2 min".
public struct WeatherImpact: Equatable, Sendable {
    public var factor: Double
    public var headwindKmh: Double
    public var hasHeadwind: Bool
    public var hasRain: Bool
    public var hasFrost: Bool
    public var extraPrepMinutes: Int

    public static let none = WeatherImpact(
        factor: 1, headwindKmh: 0, hasHeadwind: false, hasRain: false, hasFrost: false, extraPrepMinutes: 0
    )

    public var isNeutral: Bool { !hasHeadwind && !hasRain && !hasFrost }
}

public enum WeatherFactor {
    public static let headwindThresholdKmh = 10.0
    public static let headwindPercentPerKmh = 0.01
    public static let maxHeadwindSurcharge = 0.25
    public static let rainSurcharge = 0.05
    public static let frostPrepMinutes = 4

    /// Tegenwind: het deel van de wind dat tegen de rechte lijn van start naar bestemming in staat.
    /// - Parameter bearingDegrees: koers van start naar bestemming.
    public static func headwindKmh(windSpeedKmh: Double, windFromDegrees: Double, bearingDegrees: Double) -> Double {
        let difference = (windFromDegrees - bearingDegrees) * .pi / 180
        return max(0, windSpeedKmh * cos(difference))
    }

    public static func impact(
        mode: TransportMode,
        conditions: WeatherConditions?,
        bearingDegrees: Double,
        hasGarage: Bool
    ) -> WeatherImpact {
        guard let conditions else { return .none }
        var impact = WeatherImpact.none

        // Fiets en e-bike: per km/u tegenwind boven 10 km/u 1% erbij, maximaal 25%. E-bike de helft.
        if mode == .bicycle || mode == .eBike {
            let headwind = headwindKmh(
                windSpeedKmh: conditions.windSpeedKmh,
                windFromDegrees: conditions.windFromDegrees,
                bearingDegrees: bearingDegrees
            )
            impact.headwindKmh = headwind
            var surcharge = min(
                max(0, headwind - headwindThresholdKmh) * headwindPercentPerKmh,
                maxHeadwindSurcharge
            )
            if mode == .eBike { surcharge /= 2 }
            if surcharge > 0 {
                impact.hasHeadwind = true
                impact.factor += surcharge
            }
        }

        // Alle tweewielers: 5% erbij bij regen.
        if mode.isTwoWheeler, conditions.isRaining {
            impact.hasRain = true
            impact.factor += rainSurcharge
        }

        // Auto: bij 0 °C of kouder 4 minuten klaarmaaktijd erbij, behalve met een garage.
        if mode == .car, conditions.temperatureCelsius <= 0, !hasGarage {
            impact.hasFrost = true
            impact.extraPrepMinutes = frostPrepMinutes
        }
        return impact
    }
}
