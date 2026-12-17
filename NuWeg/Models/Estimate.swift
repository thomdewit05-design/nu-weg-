import Foundation
import SwiftData

/// De laatst berekende vertrektijd van één vervoermiddel voor één afspraak.
@Model
final class Estimate {
    var trip: Trip?
    var modeRaw: String
    /// Aankomstmoment waarvoor gerekend is (bij herhalen: de eerstvolgende keer).
    var arrival: Date
    var travelSeconds: Double
    var distanceMeters: Double
    var weatherFactor: Double
    var paceFactor: Double
    var headwindKmh: Double
    var hasHeadwind: Bool
    var hasRain: Bool
    var hasFrost: Bool
    var weatherDelayMinutes: Int
    var extraPrepMinutes: Int
    var adjustedTravelMinutes: Int
    var leave: Date
    var getReady: Date
    var calculatedAt: Date
    /// Reistijd ophalen mislukte; de vorige waarden blijven staan.
    var failed: Bool
    /// Geen route mogelijk voor dit voertuig.
    var unavailable: Bool

    init(trip: Trip, mode: TransportMode, arrival: Date) {
        self.trip = trip
        modeRaw = mode.rawValue
        self.arrival = arrival
        travelSeconds = 0
        distanceMeters = 0
        weatherFactor = 1
        paceFactor = 1
        headwindKmh = 0
        hasHeadwind = false
        hasRain = false
        hasFrost = false
        weatherDelayMinutes = 0
        extraPrepMinutes = 0
        adjustedTravelMinutes = 0
        leave = arrival
        getReady = arrival
        calculatedAt = .distantPast
        failed = true
        unavailable = false
    }

    var mode: TransportMode { TransportMode(rawValue: modeRaw) ?? .walking }

    var hasWeatherEffect: Bool { hasHeadwind || hasRain || hasFrost }
}
