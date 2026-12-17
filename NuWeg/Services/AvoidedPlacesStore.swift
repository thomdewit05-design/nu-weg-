import Foundation

/// Plekken die de gebruiker meldde met "Hier mag ik niet rijden". Volgende routes vermijden ze.
/// Bewaard op het toestel, per vervoermiddel.
enum AvoidedPlacesStore {
    struct Entry: Codable, Equatable {
        var modeRaw: String
        var latitude: Double
        var longitude: Double
        var date: Date
    }

    private static let key = "avoided.places"
    /// De routedienst accepteert een beperkt aantal uitsluitingen per verzoek.
    private static let maximumPerRequest = 40

    static func all() -> [Entry] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let entries = try? JSONDecoder().decode([Entry].self, from: data)
        else { return [] }
        return entries
    }

    static func add(_ point: GeoPoint, mode: TransportMode) {
        var entries = all()
        entries.append(Entry(modeRaw: mode.rawValue, latitude: point.latitude, longitude: point.longitude, date: Date()))
        save(entries)
    }

    static func removeAll() {
        UserDefaults.standard.removeObject(forKey: key)
    }

    static var count: Int { all().count }

    /// De plekken om te vermijden voor dit vervoermiddel, dicht bij de rit, de nieuwste eerst.
    static func points(for mode: TransportMode, near origin: GeoPoint, and destination: GeoPoint) -> [GeoPoint] {
        let span = Geo.distanceMeters(from: origin, to: destination) + 5000
        return all()
            .filter { $0.modeRaw == mode.rawValue || sameRules($0.modeRaw, mode) }
            .sorted { $0.date > $1.date }
            .map { GeoPoint(latitude: $0.latitude, longitude: $0.longitude) }
            .filter { Geo.distanceMeters(from: origin, to: $0) < span && Geo.distanceMeters(from: destination, to: $0) < span }
            .prefix(maximumPerRequest)
            .map { $0 }
    }

    /// Bromfiets en speed-pedelec volgen dezelfde regels.
    private static func sameRules(_ raw: String, _ mode: TransportMode) -> Bool {
        let pair: Set<String> = [TransportMode.moped.rawValue, TransportMode.speedPedelec.rawValue]
        return pair.contains(raw) && pair.contains(mode.rawValue)
    }

    private static func save(_ entries: [Entry]) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
