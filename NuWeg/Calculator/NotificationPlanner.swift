import Foundation

public enum DepartureAlertKind: String, Codable, CaseIterable, Sendable {
    /// "Over 10 minuten klaarmaken"
    case getReadySoon
    /// "Klaarmaken"
    case getReady
    /// "Nu weg"
    case leaveNow
}

public struct PlannedAlert: Equatable, Hashable, Sendable {
    public var tripID: UUID
    public var kind: DepartureAlertKind
    public var fireDate: Date
    /// Het aankomstmoment waar deze melding bij hoort (onderscheidt herhalingen).
    public var arrival: Date

    public var identifier: String {
        "trip.\(tripID.uuidString).\(Int(arrival.timeIntervalSince1970)).\(kind.rawValue)"
    }
}

public struct PlannedDeparture: Equatable, Sendable {
    public var tripID: UUID
    public var arrival: Date
    public var getReady: Date
    public var leave: Date

    public init(tripID: UUID, arrival: Date, getReady: Date, leave: Date) {
        self.tripID = tripID
        self.arrival = arrival
        self.getReady = getReady
        self.leave = leave
    }
}

/// Bepaalt welke meldingen worden ingepland. iOS bewaart er maximaal 64 per app,
/// dus alleen de komende 48 uur, de vroegste eerst.
public enum NotificationPlanner {
    public static let horizon: TimeInterval = 48 * 3600
    /// Onder de 64 blijven, zodat er ruimte is voor de melding "vandaag eerder weg".
    public static let maximumPending = 60
    public static let earlyWarningMinutes = 10
    /// Verschuift de vertrektijd meer dan dit, dan worden meldingen verplaatst en krijgt de gebruiker bericht.
    public static let shiftThreshold: TimeInterval = 3 * 60

    public static func plan(departures: [PlannedDeparture], now: Date) -> [PlannedAlert] {
        let limit = now.addingTimeInterval(horizon)
        var alerts: [PlannedAlert] = []
        for departure in departures {
            let moments: [(DepartureAlertKind, Date)] = [
                (.getReadySoon, departure.getReady.addingTimeInterval(-Double(earlyWarningMinutes) * 60)),
                (.getReady, departure.getReady),
                (.leaveNow, departure.leave),
            ]
            for (kind, date) in moments where date > now && date <= limit {
                // Zonder klaarmaaktijd vallen "Klaarmaken" en "Nu weg" samen: dan alleen "Nu weg".
                if kind == .getReady, departure.getReady >= departure.leave { continue }
                alerts.append(PlannedAlert(tripID: departure.tripID, kind: kind, fireDate: date, arrival: departure.arrival))
            }
        }
        alerts.sort { ($0.fireDate, $0.identifier) < ($1.fireDate, $1.identifier) }
        return Array(alerts.prefix(maximumPending))
    }

    /// Aantal minuten dat de vertrektijd verschoof, of nil als het onder de drempel blijft.
    /// Positief betekent eerder weg.
    public static func significantShiftMinutes(oldLeave: Date?, newLeave: Date) -> Int? {
        guard let oldLeave else { return nil }
        let shift = oldLeave.timeIntervalSince(newLeave)
        guard abs(shift) > shiftThreshold else { return nil }
        return Int((shift / 60).rounded())
    }

    /// Momenten waarop opnieuw gerekend wordt: 2 uur en 45 minuten voor vertrek.
    public static func refreshMoments(leave: Date) -> [Date] {
        [leave.addingTimeInterval(-2 * 3600), leave.addingTimeInterval(-45 * 60)]
    }
}
