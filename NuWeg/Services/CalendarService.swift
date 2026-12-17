import EventKit
import Foundation
import SwiftData

/// Agenda-koppeling (premium): afspraken met een adres krijgen vanzelf een vertrektijd.
/// De app leest alleen en schrijft niets in de agenda.
@MainActor
final class CalendarService {
    static let shared = CalendarService()

    private let store = EKEventStore()
    /// Zo ver vooruit kijkt de koppeling.
    private static let lookahead: TimeInterval = 7 * 24 * 3600

    var hasAccess: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    var isDenied: Bool {
        let status = EKEventStore.authorizationStatus(for: .event)
        return status == .denied || status == .restricted || status == .writeOnly
    }

    /// Vraagt volledige agendatoegang; pas wanneer de gebruiker de koppeling aanzet.
    func requestAccess() async -> Bool {
        (try? await store.requestFullAccessToEvents()) ?? false
    }

    /// Zet agenda-afspraken met een locatie om in afspraken in de app, en ruimt verdwenen afspraken op.
    /// - Returns: de afspraken die nieuw of gewijzigd zijn en opnieuw doorgerekend moeten worden.
    @discardableResult
    func sync(in context: ModelContext) async -> [Trip] {
        guard Preferences.calendarSyncEnabled, hasAccess else { return [] }
        let now = Date()
        let predicate = store.predicateForEvents(
            withStart: now, end: now.addingTimeInterval(Self.lookahead), calendars: nil
        )
        let events = store.events(matching: predicate).filter { event in
            !event.isAllDay && event.status != .canceled && Self.hasLocation(event)
        }

        let existing = context.allTrips().filter { $0.source == .calendar }
        var byEventID: [String: Trip] = [:]
        for trip in existing {
            if let id = trip.calendarEventID { byEventID[id] = trip }
        }
        var seen: Set<String> = []
        var changed: [Trip] = []

        for event in events {
            // Bij herhalende agenda-afspraken delen alle keren één id; het moment maakt hem uniek.
            guard let baseID = event.eventIdentifier else { continue }
            let eventID = "\(baseID)|\(Int(event.startDate.timeIntervalSince1970))"
            seen.insert(eventID)
            let title = event.title?.isEmpty == false ? event.title! : String(localized: "Agenda-afspraak")

            if let trip = byEventID[eventID] {
                // Titel en tijd volgen de agenda; de bestemming alleen als de locatie veranderde.
                var didChange = false
                if trip.title != title {
                    trip.title = title
                    didChange = true
                }
                if trip.arrival != event.startDate {
                    trip.arrival = event.startDate
                    didChange = true
                }
                if let location = event.location, trip.destination?.address != location,
                   let place = await place(for: event, in: context) {
                    trip.destination = place
                    didChange = true
                }
                if didChange { changed.append(trip) }
                continue
            }

            guard let place = await place(for: event, in: context) else { continue }
            let trip = Trip(
                title: title,
                destination: place,
                arrival: event.startDate,
                slackMinutes: 5,
                source: .calendar,
                calendarEventID: eventID
            )
            context.insert(trip)
            changed.append(trip)
        }

        // Afspraken die uit de agenda verdwenen zijn (of voorbij zijn) verwijderen.
        for trip in existing {
            guard let id = trip.calendarEventID, !seen.contains(id), trip.departedAt == nil else { continue }
            context.delete(trip)
        }
        try? context.save()
        return changed
    }

    /// Verwijdert alle afspraken die uit de agenda kwamen (koppeling uitgezet of premium verlopen).
    func removeAll(in context: ModelContext) {
        for trip in context.allTrips() where trip.source == .calendar {
            context.delete(trip)
        }
        try? context.save()
    }

    private static func hasLocation(_ event: EKEvent) -> Bool {
        if event.structuredLocation?.geoLocation != nil { return true }
        guard let text = event.location?.trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        // Links naar videogesprekken zijn geen adres.
        return text.count >= 4 && !text.lowercased().contains("http") && !text.lowercased().contains("teams")
    }

    private func place(for event: EKEvent, in context: ModelContext) async -> Place? {
        let label = event.location?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let location = event.structuredLocation?.geoLocation {
            let name = event.structuredLocation?.title ?? label
            let place = Place(
                name: name.components(separatedBy: "\n").first ?? name,
                address: label.replacingOccurrences(of: "\n", with: ", "),
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
            )
            context.insert(place)
            return place
        }
        guard let resolved = await PlaceSearchService.geocode(label) else { return nil }
        let place = Place(
            name: resolved.name, address: label, latitude: resolved.point.latitude, longitude: resolved.point.longitude
        )
        context.insert(place)
        return place
    }
}
