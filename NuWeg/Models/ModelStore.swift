import Foundation
import SwiftData

/// De vijf SwiftData-modellen, alleen op het toestel.
enum ModelStore {
    static let schema = Schema([Place.self, TransportProfile.self, Trip.self, Estimate.self, TripLog.self])

    static func makeContainer(inMemory: Bool = false) -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Kan de opslag niet openen: \(error)")
        }
    }

    /// Zorgt dat elk vervoermiddel een profiel heeft.
    @MainActor
    static func ensureProfiles(in context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<TransportProfile>())) ?? []
        let known = Set(existing.map(\.modeRaw))
        for mode in TransportMode.allCases where !known.contains(mode.rawValue) {
            context.insert(TransportProfile(mode: mode))
        }
        try? context.save()
    }
}

extension ModelContext {
    func homePlace() -> Place? {
        var descriptor = FetchDescriptor<Place>(predicate: #Predicate { $0.isHome })
        descriptor.fetchLimit = 1
        return try? fetch(descriptor).first
    }

    func profiles() -> [TransportProfile] {
        let all = (try? fetch(FetchDescriptor<TransportProfile>())) ?? []
        return TransportMode.displayOrder.compactMap { mode in all.first { $0.modeRaw == mode.rawValue } }
    }

    func profile(for mode: TransportMode) -> TransportProfile? {
        profiles().first { $0.modeRaw == mode.rawValue }
    }

    func allTrips() -> [Trip] {
        (try? fetch(FetchDescriptor<Trip>())) ?? []
    }

    func trip(id: UUID) -> Trip? {
        var descriptor = FetchDescriptor<Trip>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? fetch(descriptor).first
    }
}
