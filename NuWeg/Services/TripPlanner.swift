import Foundation
import Observation
import SwiftData
import WidgetKit

/// Rekent afspraken door: haalt reistijd en weer op, laat de `DepartureCalculator` rekenen,
/// bewaart de schattingen en werkt daarna meldingen, widget en aftelklok bij.
@MainActor
@Observable
final class TripPlanner {
    static let shared = TripPlanner()

    /// Afspraken waarvoor nu gerekend wordt (voor de voortgangsindicator).
    private(set) var calculating: Set<UUID> = []
    /// Waarom een vervoermiddel geen vertrektijd heeft, per afspraak.
    private(set) var problems: [UUID: [TransportMode: TravelTimeError]] = [:]

    /// Niet vaker opnieuw ophalen dan dit bij het openen van de app.
    private static let minimumRefreshInterval: TimeInterval = 10 * 60

    private struct ModeInput {
        var mode: TransportMode
        var prepMinutes: Int
        var egressMinutes: Int
        var speedKmh: Double?
        var paceFactor: Double
    }

    // MARK: Eén afspraak

    func recalculate(_ trip: Trip, in context: ModelContext, isPremium: Bool, notifyShift: Bool = true) async {
        // Voorbeeldgegevens voor schermafbeeldingen blijven zoals ze zijn.
        guard !DemoMode.isActive else { return }
        // Onderweg verandert er niets meer aan de vertrektijd.
        guard trip.departedAt == nil else { return }
        guard let arrival = trip.nextArrival(),
              let destination = trip.destination,
              let origin = trip.origin ?? context.homePlace()
        else { return }

        let tripID = trip.id
        guard !calculating.contains(tripID) else { return }
        calculating.insert(tripID)
        defer { calculating.remove(tripID) }

        let previousLeading = trip.leadingEstimate
        let previousLeave = previousLeading?.arrival == arrival ? previousLeading?.leave : nil
        let previousMode = previousLeading?.mode

        let inputs = context.profiles().filter(\.isActive).map { profile in
            ModeInput(
                mode: profile.mode,
                prepMinutes: profile.prepMinutes,
                egressMinutes: profile.egressMinutes,
                speedKmh: profile.mode.hasAdjustableSpeed ? profile.speedKmh : nil,
                // Lerend tempo is een premium-functie; zonder premium rekent de app met 1,0.
                paceFactor: isPremium ? profile.paceFactor : 1.0
            )
        }
        let originPoint = origin.point
        let destinationPoint = destination.point
        let microcarProfile = RemoteConfigService.shared.config.microcarProfile
        let hasGarage = Preferences.hasGarage
        let slack = trip.slackMinutes

        // Reistijden tegelijk ophalen.
        let travel = await withTaskGroup(of: (TransportMode, Result<TravelEstimate, TravelTimeError>).self) { group in
            for input in inputs {
                let request = TravelTimeService.Request(
                    mode: input.mode,
                    origin: originPoint,
                    destination: destinationPoint,
                    arrival: arrival,
                    speedKmh: input.speedKmh,
                    avoid: AvoidedPlacesStore.points(for: input.mode, near: originPoint, and: destinationPoint),
                    microcarProfile: microcarProfile
                )
                group.addTask {
                    do {
                        return (request.mode, .success(try await TravelTimeService.shared.estimate(request)))
                    } catch let error as TravelTimeError {
                        return (request.mode, .failure(error))
                    } catch {
                        return (request.mode, .failure(.other))
                    }
                }
            }
            var results: [TransportMode: Result<TravelEstimate, TravelTimeError>] = [:]
            for await (mode, result) in group {
                results[mode] = result
            }
            return results
        }

        // De afspraak kan intussen verwijderd zijn.
        guard !trip.isDeleted, trip.modelContext != nil else { return }

        let bearing = Geo.bearingDegrees(from: originPoint, to: destinationPoint)
        var tripProblems: [TransportMode: TravelTimeError] = [:]
        let now = Date()

        for input in inputs {
            let estimate = trip.estimate(for: input.mode) ?? {
                let created = Estimate(trip: trip, mode: input.mode, arrival: arrival)
                context.insert(created)
                return created
            }()

            var travelSeconds = estimate.travelSeconds
            var fetchedAt = estimate.calculatedAt
            switch travel[input.mode] {
            case let .success(fresh):
                travelSeconds = fresh.seconds
                estimate.distanceMeters = fresh.meters
                fetchedAt = fresh.fetchedAt
                estimate.failed = false
                estimate.unavailable = false
            case let .failure(error):
                tripProblems[input.mode] = error
                if case .noRoute = error {
                    estimate.unavailable = true
                    estimate.failed = true
                } else if estimate.calculatedAt == .distantPast {
                    estimate.failed = true
                }
                // Anders: de laatste schatting blijft leidend; meldingen blijven daarop ingepland.
            case nil:
                break
            }
            guard !estimate.failed else {
                estimate.arrival = arrival
                continue
            }

            // Weer op het geschatte vertrekmoment.
            let roughLeave = arrival.addingTimeInterval(-travelSeconds - Double(slack + input.egressMinutes) * 60)
            let conditions = await WeatherService.shared.conditions(at: originPoint, date: roughLeave)
            let impact = WeatherFactor.impact(
                mode: input.mode, conditions: conditions, bearingDegrees: bearing, hasGarage: hasGarage
            )
            let result = DepartureCalculator.calculate(DepartureInput(
                arrival: arrival,
                slackMinutes: slack,
                egressMinutes: input.egressMinutes,
                prepMinutes: input.prepMinutes,
                travelSeconds: travelSeconds,
                weatherFactor: impact.factor,
                paceFactor: input.paceFactor,
                extraPrepMinutes: impact.extraPrepMinutes,
                // Auto: 10% verkeersmarge als de schatting ouder is dan 2 uur.
                trafficMargin: DepartureCalculator.trafficMargin(
                    mode: input.mode, estimateAge: now.timeIntervalSince(fetchedAt)
                )
            ))

            guard !trip.isDeleted, trip.modelContext != nil else { return }
            estimate.arrival = arrival
            estimate.travelSeconds = travelSeconds
            estimate.weatherFactor = impact.factor
            estimate.paceFactor = input.paceFactor
            estimate.headwindKmh = impact.headwindKmh
            estimate.hasHeadwind = impact.hasHeadwind
            estimate.hasRain = impact.hasRain
            estimate.hasFrost = impact.hasFrost
            estimate.extraPrepMinutes = impact.extraPrepMinutes
            estimate.weatherDelayMinutes = result.weatherDelayMinutes
            estimate.adjustedTravelMinutes = result.adjustedTravelMinutes
            estimate.leave = result.leave
            estimate.getReady = result.getReady
            estimate.calculatedAt = fetchedAt
        }

        // Schattingen van uitgezette vervoermiddelen opruimen.
        let activeModes = Set(inputs.map(\.mode.rawValue))
        for stale in trip.estimates where !activeModes.contains(stale.modeRaw) {
            context.delete(stale)
        }
        if let chosen = trip.chosenMode, !activeModes.contains(chosen.rawValue) {
            trip.chosenMode = nil
        }
        problems[tripID] = tripProblems
        try? context.save()

        // Verschuift de vertrektijd meer dan 3 minuten, dan krijgt de gebruiker bericht.
        if notifyShift, let leading = trip.leadingEstimate, leading.mode == previousMode,
           Calendar.current.isDateInToday(leading.leave),
           let shift = NotificationPlanner.significantShiftMinutes(oldLeave: previousLeave, newLeave: leading.leave) {
            await NotificationScheduler.shared.notifyShift(
                tripID: tripID,
                title: trip.title,
                minutesEarlier: shift,
                reason: shift > 0 ? Self.reason(for: leading) : nil,
                newLeave: leading.leave
            )
        }
    }

    private static func reason(for estimate: Estimate) -> String? {
        if estimate.hasHeadwind { return String(localized: "wind tegen") }
        if estimate.hasRain { return String(localized: "regen") }
        if estimate.hasFrost { return String(localized: "ruiten krabben") }
        if estimate.mode == .car { return String(localized: "drukte op de weg") }
        return nil
    }

    // MARK: Alle afspraken

    /// Rekent opnieuw voor alles wat binnen 48 uur vertrekt en werkt meldingen, widget en klok bij.
    /// Wordt aangeroepen bij het openen van de app en op de achtergrond.
    func refreshAll(in context: ModelContext, isPremium: Bool, force: Bool = false) async {
        // Voorbeeldgegevens voor schermafbeeldingen blijven zoals ze zijn.
        guard !DemoMode.isActive else { return }
        let now = Date()
        let horizon = now.addingTimeInterval(NotificationPlanner.horizon)
        for trip in context.allTrips() {
            guard let arrival = trip.nextArrival(after: now), arrival <= horizon else { continue }
            let newest = trip.estimates.filter { $0.arrival == arrival }.map(\.calculatedAt).max() ?? .distantPast
            if force || now.timeIntervalSince(newest) > Self.minimumRefreshInterval {
                await recalculate(trip, in: context, isPremium: isPremium)
            }
        }
        await syncOutputs(in: context)
    }

    /// Meldingen, widget, aftelklok en de volgende achtergrondtaak.
    func syncOutputs(in context: ModelContext) async {
        // Voorbeeldgegevens voor schermafbeeldingen blijven zoals ze zijn.
        guard !DemoMode.isActive else { return }
        let now = Date()
        let horizon = now.addingTimeInterval(NotificationPlanner.horizon)
        var infos: [NotificationScheduler.DepartureInfo] = []
        var snapshots: [WidgetSnapshot] = []
        var refreshMoments: [Date] = []

        for trip in context.allTrips() {
            guard let arrival = trip.nextArrival(after: now), let leading = trip.leadingEstimate,
                  leading.arrival == arrival
            else { continue }

            snapshots.append(WidgetSnapshot(
                tripID: trip.id,
                title: trip.title,
                destinationName: trip.destination?.name ?? "",
                arrival: arrival,
                chosenModeRaw: trip.chosenModeRaw,
                entries: trip.estimates
                    .filter { !$0.failed }
                    .sorted { $0.leave > $1.leave }
                    .map { WidgetSnapshot.Entry(
                        modeRaw: $0.modeRaw, leave: $0.leave, getReady: $0.getReady, travelMinutes: $0.adjustedTravelMinutes
                    ) },
                updatedAt: now
            ))
            refreshMoments.append(contentsOf: NotificationPlanner.refreshMoments(leave: leading.leave))

            guard trip.departedAt == nil else { continue }
            // Herhalingen binnen 48 uur krijgen dezelfde tijden, verschoven naar hun eigen dag.
            let leaveOffset = arrival.timeIntervalSince(leading.leave)
            let readyOffset = arrival.timeIntervalSince(leading.getReady)
            let occurrences = trip.isRecurring
                ? Recurrence.arrivals(anchor: trip.arrival, weekdays: trip.repeatWeekdays, from: arrival, until: horizon)
                : [arrival]
            for occurrence in occurrences where occurrence <= horizon.addingTimeInterval(3600) {
                infos.append(NotificationScheduler.DepartureInfo(
                    departure: PlannedDeparture(
                        tripID: trip.id,
                        arrival: occurrence,
                        getReady: occurrence.addingTimeInterval(-readyOffset),
                        leave: occurrence.addingTimeInterval(-leaveOffset)
                    ),
                    title: trip.title,
                    mode: leading.mode
                ))
            }
        }

        await NotificationScheduler.shared.sync(infos)

        snapshots.sort { ($0.leading?.leave ?? $0.arrival) < ($1.leading?.leave ?? $1.arrival) }
        WidgetSnapshot.save(Array(snapshots.prefix(6)))
        WidgetCenter.shared.reloadAllTimelines()

        updateLiveActivity(in: context)
        BackgroundRefresh.schedule(after: refreshMoments.filter { $0 > now }.min())
    }

    /// De aftelklok hoort bij de eerstvolgende afspraak.
    func updateLiveActivity(in context: ModelContext) {
        let now = Date()
        let candidates = context.allTrips().compactMap { trip -> (Trip, Estimate)? in
            guard let arrival = trip.nextArrival(after: now), let leading = trip.leadingEstimate,
                  leading.arrival == arrival
            else { return nil }
            return (trip, leading)
        }
        // Een rit die onderweg is gaat voor; anders de vroegste vertrektijd.
        let next = candidates.first { $0.0.departedAt != nil } ?? candidates.min { $0.1.leave < $1.1.leave }
        guard let (trip, estimate) = next else {
            LiveActivityManager.shared.endAll()
            return
        }
        LiveActivityManager.shared.startOrUpdate(
            tripID: trip.id,
            title: trip.title,
            destinationName: trip.destination?.name ?? "",
            mode: estimate.mode,
            getReady: estimate.getReady,
            leave: estimate.leave,
            arrival: estimate.arrival,
            departedAt: trip.departedAt
        )
    }

    func clearProblems(for tripID: UUID) {
        problems[tripID] = nil
    }
}
