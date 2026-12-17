import Foundation
import SwiftData

/// Logt ritten ("Ik ben weg" en "Aangekomen") en past daarmee de tempofactor aan.
@MainActor
enum PaceLearner {
    /// De gebruiker gaat de deur uit.
    static func markDeparted(_ trip: Trip, in context: ModelContext) async {
        guard trip.departedAt == nil, let estimate = trip.leadingEstimate else { return }
        trip.chosenMode = estimate.mode
        trip.departedAt = Date()
        // Reistijd × weerfactor, zonder de tempofactor: de verhouding met de echte tijd is dan het tempo.
        trip.predictedSecondsAtDeparture = estimate.travelSeconds * estimate.weatherFactor
        try? context.save()
        await TripPlanner.shared.syncOutputs(in: context)
    }

    /// De gebruiker is er.
    /// - Parameter measuredTravelSeconds: gemeten door de navigatie (tot de bestemming, zonder natransport).
    ///   Zonder meting telt de tijd sinds "Ik ben weg" min het natransport.
    static func markArrived(_ trip: Trip, in context: ModelContext, measuredTravelSeconds: Double? = nil) async {
        let now = Date()
        let estimate = trip.leadingEstimate
        if let departedAt = trip.departedAt, let estimate,
           let predicted = trip.predictedSecondsAtDeparture, predicted > 0 {
            let profile = context.profile(for: estimate.mode)
            let egress = Double(profile?.egressMinutes ?? 0) * 60
            let actual = measuredTravelSeconds ?? max(0, now.timeIntervalSince(departedAt) - egress)
            context.insert(TripLog(trip: trip, mode: estimate.mode, predictedSeconds: predicted, actualSeconds: actual))
            if let profile {
                profile.paceFactor = PaceMath.updatedFactor(
                    current: profile.paceFactor, predictedSeconds: predicted, actualSeconds: actual
                )
            }
        }
        trip.lastCompletedArrival = estimate?.arrival ?? trip.arrival
        trip.departedAt = nil
        trip.predictedSecondsAtDeparture = nil
        // De volgende keer (bij herhalen) opnieuw laten kiezen en rekenen.
        for old in trip.estimates {
            old.calculatedAt = .distantPast
        }
        try? context.save()
        LiveActivityManager.shared.end(tripID: trip.id)
        await TripPlanner.shared.syncOutputs(in: context)
    }

    /// Ritten per vervoermiddel, voor de uitleg bij het lerende tempo.
    static func logCount(for mode: TransportMode, in context: ModelContext) -> Int {
        let raw = mode.rawValue
        return (try? context.fetchCount(FetchDescriptor<TripLog>(predicate: #Predicate { $0.modeRaw == raw }))) ?? 0
    }
}
