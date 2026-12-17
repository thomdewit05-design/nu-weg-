import CoreLocation
import Foundation
import WeatherKit

/// Haalt wind, neerslag en temperatuur op voor het vertrekmoment (WeatherKit).
actor WeatherService {
    static let shared = WeatherService()

    struct Attribution {
        var markLightURL: URL
        var markDarkURL: URL
        var legalURL: URL
    }

    private struct CacheKey: Hashable {
        var latitude: Int
        var longitude: Int
        var hour: Int
    }

    private var cache: [CacheKey: (conditions: WeatherConditions, fetchedAt: Date)] = [:]
    private var cachedAttribution: Attribution?
    private static let lifetime: TimeInterval = 30 * 60

    /// Het weer op `date` bij `point`, of nil als het niet op te halen is: dan rekent de app zonder weer.
    func conditions(at point: GeoPoint, date: Date) async -> WeatherConditions? {
        // WeatherKit geeft uurverwachtingen tot ongeveer 10 dagen vooruit.
        let now = Date()
        guard date < now.addingTimeInterval(9 * 24 * 3600) else { return nil }
        let moment = max(date, now)
        let key = CacheKey(
            latitude: Int((point.latitude * 20).rounded()),
            longitude: Int((point.longitude * 20).rounded()),
            hour: Int(moment.timeIntervalSince1970 / 3600)
        )
        if let cached = cache[key], now.timeIntervalSince(cached.fetchedAt) < Self.lifetime {
            return cached.conditions
        }
        do {
            let hourStart = Date(timeIntervalSince1970: Double(key.hour) * 3600)
            let forecast = try await WeatherKit.WeatherService.shared.weather(
                for: CLLocation(latitude: point.latitude, longitude: point.longitude),
                including: .hourly(startDate: hourStart, endDate: hourStart.addingTimeInterval(2 * 3600))
            )
            guard let hour = forecast.forecast.min(by: {
                abs($0.date.timeIntervalSince(moment)) < abs($1.date.timeIntervalSince(moment))
            }) else { return nil }
            let conditions = WeatherConditions(
                windSpeedKmh: hour.wind.speed.converted(to: .kilometersPerHour).value,
                windFromDegrees: hour.wind.direction.converted(to: .degrees).value,
                isRaining: hour.precipitationChance >= 0.5
                    || hour.precipitationAmount.converted(to: .millimeters).value >= 0.2,
                temperatureCelsius: hour.temperature.converted(to: .celsius).value
            )
            cache[key] = (conditions, now)
            return conditions
        } catch {
            return nil
        }
    }

    /// Verplichte bronvermelding: het Apple Weather-logo en de link naar de juridische pagina.
    func attribution() async -> Attribution? {
        if let cachedAttribution { return cachedAttribution }
        guard let attribution = try? await WeatherKit.WeatherService.shared.attribution else { return nil }
        let result = Attribution(
            markLightURL: attribution.combinedMarkLightURL,
            markDarkURL: attribution.combinedMarkDarkURL,
            legalURL: attribution.legalPageURL
        )
        cachedAttribution = result
        return result
    }
}
