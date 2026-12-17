import Foundation
import SwiftData

enum TripSource: String, Codable {
    case manual
    case calendar
}

/// Een afspraak: ergens op een gekozen tijd zijn.
@Model
final class Trip {
    @Attribute(.unique) var id: UUID
    var title: String
    /// Vertrekpunt; leeg betekent het thuisadres.
    var origin: Place?
    var destination: Place?
    /// Aankomsttijd. Bij een herhalende afspraak tellen alleen uur en minuut.
    var arrival: Date
    /// Herhaaldagen als bitmasker: bit 1 = zondag ... bit 7 = zaterdag (zoals `Calendar.weekday`).
    var repeatMask: Int
    /// Speling: 0, 5 of 10 minuten te vroeg.
    var slackMinutes: Int
    var chosenModeRaw: String?
    var sourceRaw: String
    var calendarEventID: String?
    var createdAt: Date

    /// Gezet met "Ik ben weg"; gewist met "Aangekomen".
    var departedAt: Date?
    /// Reistijd × weerfactor op het moment van vertrek, voor het lerende tempo.
    var predictedSecondsAtDeparture: Double?
    /// Aankomstmoment van de laatst afgeronde keer, zodat die niet opnieuw bovenaan komt.
    var lastCompletedArrival: Date?

    @Relationship(deleteRule: .cascade, inverse: \Estimate.trip) var estimates: [Estimate] = []
    @Relationship(deleteRule: .cascade, inverse: \TripLog.trip) var logs: [TripLog] = []

    init(
        id: UUID = UUID(),
        title: String,
        origin: Place? = nil,
        destination: Place?,
        arrival: Date,
        repeatWeekdays: Set<Int> = [],
        slackMinutes: Int = 5,
        chosenMode: TransportMode? = nil,
        source: TripSource = .manual,
        calendarEventID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.origin = origin
        self.destination = destination
        self.arrival = arrival
        repeatMask = Trip.mask(for: repeatWeekdays)
        self.slackMinutes = slackMinutes
        chosenModeRaw = chosenMode?.rawValue
        sourceRaw = source.rawValue
        self.calendarEventID = calendarEventID
        createdAt = .now
    }

    var chosenMode: TransportMode? {
        get { chosenModeRaw.flatMap(TransportMode.init(rawValue:)) }
        set { chosenModeRaw = newValue?.rawValue }
    }

    var source: TripSource { TripSource(rawValue: sourceRaw) ?? .manual }

    var repeatWeekdays: Set<Int> {
        get { Set((1...7).filter { repeatMask & (1 << $0) != 0 }) }
        set { repeatMask = Trip.mask(for: newValue) }
    }

    var isRecurring: Bool { repeatMask != 0 }

    static func mask(for weekdays: Set<Int>) -> Int {
        weekdays.reduce(0) { $0 | (1 << $1) }
    }

    /// Het eerstvolgende aankomstmoment. Een rit die onderweg is blijft staan tot "Aangekomen".
    func nextArrival(after reference: Date = .now, calendar: Calendar = .current) -> Date? {
        if departedAt != nil, let active = estimates.map(\.arrival).max() {
            return active
        }
        // Een afspraak blijft tot een uur na de aankomsttijd zichtbaar, voor wie te laat is.
        var from = reference.addingTimeInterval(-3600)
        if let lastCompletedArrival, lastCompletedArrival >= from {
            from = lastCompletedArrival.addingTimeInterval(60)
        }
        return Recurrence.nextArrival(anchor: arrival, weekdays: repeatWeekdays, after: from, calendar: calendar)
    }

    func estimate(for mode: TransportMode) -> Estimate? {
        estimates.first { $0.modeRaw == mode.rawValue }
    }

    /// De schatting van het gekozen vervoermiddel, of anders die waarmee je het laatst weg kunt.
    var leadingEstimate: Estimate? {
        if let chosenMode, let estimate = estimate(for: chosenMode), !estimate.failed {
            return estimate
        }
        return estimates.filter { !$0.failed }.max { $0.leave < $1.leave }
    }
}
