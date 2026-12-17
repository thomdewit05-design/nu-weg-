import Foundation
import SwiftData

/// Een gelogde rit: voorspeld tegenover werkelijk, voor het lerende tempo.
@Model
final class TripLog {
    var trip: Trip?
    var modeRaw: String
    var predictedSeconds: Double
    var actualSeconds: Double
    var date: Date

    init(trip: Trip?, mode: TransportMode, predictedSeconds: Double, actualSeconds: Double, date: Date = .now) {
        self.trip = trip
        modeRaw = mode.rawValue
        self.predictedSeconds = predictedSeconds
        self.actualSeconds = actualSeconds
        self.date = date
    }

    var mode: TransportMode { TransportMode(rawValue: modeRaw) ?? .walking }
}
