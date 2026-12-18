import Foundation
import SwiftData

/// Voorbeeldgegevens voor schermafbeeldingen. Werkt alleen in een testbuild, gestart met
/// `-NWDemo <scherm>`; in de versie voor de App Store doet dit niets.
enum DemoMode {
    #if DEBUG
    static let screen: String? = UserDefaults.standard.string(forKey: "NWDemo")
    #else
    static let screen: String? = nil
    #endif

    static var isActive: Bool { screen != nil }

    static var showsWelcome: Bool { screen?.hasPrefix("welcome") == true }

    /// Welke stap van het welkomscherm getoond wordt: `welcome`, `welcome-1`, `welcome-2` of `welcome-3`.
    static var welcomeStep: Int {
        guard let screen, showsWelcome, let last = screen.split(separator: "-").last, let step = Int(last) else { return 0 }
        return step
    }

    #if DEBUG
    /// Vult een lege opslag met een paar afspraken en opent het gevraagde scherm.
    @MainActor
    static func prepare(_ container: ModelContainer) {
        guard let screen else { return }
        let context = container.mainContext
        ModelStore.ensureProfiles(in: context)
        let active: Set<TransportMode> = [.walking, .bicycle, .eBike, .moped, .car]
        for profile in context.profiles() { profile.isActive = active.contains(profile.mode) }

        context.insert(Place(name: "Thuis", address: "Oudegracht 120, Utrecht", latitude: 52.0907, longitude: 5.1214, isHome: true))
        let work = Place(name: "Werk", address: "Stationsplein 14, Amersfoort", latitude: 52.1538, longitude: 5.3731, isFavorite: true)
        let station = Place(name: "Station", address: "Utrecht Centraal", latitude: 52.0894, longitude: 5.1101, isFavorite: true)
        let gym = Place(name: "Sportschool", address: "Europalaan 28, Utrecht", latitude: 52.0706, longitude: 5.1032, isFavorite: true)
        let dentist = Place(name: "Tandarts", address: "Maliebaan 45, Utrecht", latitude: 52.0893, longitude: 5.1342)
        [work, station, gym, dentist].forEach(context.insert)

        let now = Date()
        // Hoeveel minuten tot "deur uit" bij de eerste afspraak; bepaalt de kleur van de aftelklok.
        let minutesToLeave: Double = switch screen {
        case "home-ready", "countdown-ready": 3
        case "home-go", "countdown-go": -1
        default: 16
        }
        let chosen: TransportMode? = screen == "comparison" ? nil : .bicycle
        let first = Trip(title: "Werk", destination: work, arrival: now.addingTimeInterval((minutesToLeave + 31) * 60), slackMinutes: 5, chosenMode: chosen)
        context.insert(first)
        add(.walking, minutes: 78, km: 6.1, to: first, in: context)
        add(.bicycle, minutes: 24, km: 6.4, to: first, in: context, headwind: 2)
        add(.eBike, minutes: 19, km: 6.4, to: first, in: context)
        add(.moped, minutes: 16, km: 7.2, to: first, in: context)
        add(.car, minutes: 21, km: 9.8, to: first, in: context)
        // De fiets bepaalt het moment van vertrek in de voorbeelden.
        if let bicycle = first.estimates.first(where: { $0.mode == .bicycle }) {
            let shift = now.addingTimeInterval(minutesToLeave * 60).timeIntervalSince(bicycle.leave)
            first.arrival = first.arrival.addingTimeInterval(shift)
            for estimate in first.estimates {
                estimate.arrival = first.arrival
                estimate.leave = estimate.leave.addingTimeInterval(shift)
                estimate.getReady = estimate.getReady.addingTimeInterval(shift)
            }
        }
        if screen.hasSuffix("enroute") {
            first.departedAt = now.addingTimeInterval(-9 * 60)
            for estimate in first.estimates {
                estimate.arrival = now.addingTimeInterval(17 * 60)
                estimate.leave = now.addingTimeInterval(-9 * 60)
                estimate.getReady = now.addingTimeInterval(-13 * 60)
            }
            first.arrival = now.addingTimeInterval(17 * 60)
        }

        let second = Trip(title: "Tandarts", destination: dentist, arrival: now.addingTimeInterval(5.5 * 3600), slackMinutes: 10, chosenMode: .eBike)
        context.insert(second)
        add(.eBike, minutes: 9, km: 2.3, to: second, in: context)
        let third = Trip(
            title: "Sportschool", destination: gym, arrival: now.addingTimeInterval(26 * 3600),
            repeatWeekdays: [2, 4, 6], slackMinutes: 0, chosenMode: .moped
        )
        context.insert(third)
        add(.moped, minutes: 11, km: 4.0, to: third, in: context)
        try? context.save()

        let router = AppRouter.shared
        switch screen {
        case "comparison": router.path = [.comparison(first.id)]
        case "countdown", "countdown-ready", "countdown-go", "countdown-enroute": router.path = [.countdown(first.id)]
        case "settings": router.path = [.settings]
        case "premium": router.showPremium = true
        case "newtrip":
            router.newTripDestinationID = work.id
            router.showNewTrip = true
        case "newtrip-empty": router.showNewTrip = true
        case "navigation":
            router.navigation = NavigationRequest(
                tripID: nil, mode: .moped,
                destination: GeoPoint(latitude: 52.1538, longitude: 5.3731), destinationName: "Werk"
            )
        default: break
        }
    }

    @MainActor
    private static func add(
        _ mode: TransportMode, minutes: Int, km: Double, to trip: Trip, in context: ModelContext, headwind: Int = 0
    ) {
        let arrival = trip.nextArrival() ?? trip.arrival
        let estimate = Estimate(trip: trip, mode: mode, arrival: arrival)
        estimate.travelSeconds = Double(minutes - headwind) * 60
        estimate.distanceMeters = km * 1000
        estimate.adjustedTravelMinutes = minutes
        estimate.hasHeadwind = headwind > 0
        estimate.weatherDelayMinutes = headwind
        let egress = mode == .car ? 5 : 2
        let prep = mode == .car ? 3 : 4
        estimate.leave = arrival.addingTimeInterval(-Double(trip.slackMinutes + egress + minutes) * 60)
        estimate.getReady = estimate.leave.addingTimeInterval(-Double(prep) * 60)
        estimate.calculatedAt = .now
        estimate.failed = false
        context.insert(estimate)
    }
    #endif
}
