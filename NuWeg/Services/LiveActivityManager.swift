import ActivityKit
import Foundation

/// Start, werkt bij en beëindigt de aftelklok op het vergrendelscherm en in de Dynamic Island.
///
/// Zonder server kan een Live Activity alleen starten terwijl de app open is. Daarom opent de
/// melding "Over 10 minuten klaarmaken" de app, en start die de klok.
@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    /// Een Live Activity start op zijn vroegst 60 minuten voor vertrek.
    static let earliestStart: TimeInterval = 60 * 60

    private var activities: [Activity<DepartureActivityAttributes>] {
        Activity<DepartureActivityAttributes>.activities
    }

    var isAvailable: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    func isRunning(tripID: UUID) -> Bool {
        activities.contains { $0.attributes.tripID == tripID && $0.activityState == .active }
    }

    /// Start de klok als het vertrek binnen 60 minuten ligt, of werkt een lopende klok bij.
    func startOrUpdate(
        tripID: UUID,
        title: String,
        destinationName: String,
        mode: TransportMode,
        getReady: Date,
        leave: Date,
        arrival: Date,
        departedAt: Date?
    ) {
        let state = DepartureActivityAttributes.ContentState(
            getReady: getReady, leave: leave, arrival: arrival, departedAt: departedAt
        )
        // Na de aankomsttijd is de klok verouderd; het systeem dimt hem dan.
        let content = ActivityContent(state: state, staleDate: arrival.addingTimeInterval(30 * 60))

        if let running = activities.first(where: { $0.attributes.tripID == tripID }) {
            if running.attributes.modeRaw == mode.rawValue {
                Task { await running.update(content) }
                return
            }
            // Ander vervoermiddel gekozen: de vaste gegevens kloppen niet meer, dus opnieuw starten.
            Task { await running.end(nil, dismissalPolicy: .immediate) }
        }

        guard isAvailable, arrival > Date(), leave.timeIntervalSinceNow <= Self.earliestStart || departedAt != nil
        else { return }

        // Eén klok tegelijk: de eerstvolgende afspraak.
        for other in activities where other.attributes.tripID != tripID {
            Task { await other.end(nil, dismissalPolicy: .immediate) }
        }
        let attributes = DepartureActivityAttributes(
            tripID: tripID, title: title, destinationName: destinationName, modeRaw: mode.rawValue
        )
        _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
    }

    func end(tripID: UUID) {
        for activity in activities where activity.attributes.tripID == tripID {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func endAll() {
        for activity in activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
