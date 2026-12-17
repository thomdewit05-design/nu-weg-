import Foundation

/// Gedeelde opslag tussen de app en de widget-extensie.
enum AppGroup {
    /// De app-groep staat in Info.plist (`NWAppGroup`), zodat hij met de bundle-id meeverandert.
    static var identifier: String {
        (Bundle.main.object(forInfoDictionaryKey: "NWAppGroup") as? String) ?? "group.nl.nuweg.app"
    }

    static var defaults: UserDefaults {
        UserDefaults(suiteName: identifier) ?? .standard
    }
}

/// Wat de widget laat zien: de eerstvolgende afspraak met de vertrektijden per vervoermiddel.
struct WidgetSnapshot: Codable, Equatable {
    struct Entry: Codable, Equatable, Identifiable {
        var modeRaw: String
        var leave: Date
        var getReady: Date
        var travelMinutes: Int

        var id: String { modeRaw }
        var mode: TransportMode { TransportMode(rawValue: modeRaw) ?? .walking }
    }

    var tripID: UUID
    var title: String
    var destinationName: String
    var arrival: Date
    var chosenModeRaw: String?
    /// Gesorteerd op vertrektijd, de laatste eerst (waarmee je het laatst weg kunt).
    var entries: [Entry]
    var updatedAt: Date

    /// Het gekozen vervoermiddel, of anders dat waarmee je het laatst weg kunt.
    var leading: Entry? {
        if let chosenModeRaw, let chosen = entries.first(where: { $0.modeRaw == chosenModeRaw }) {
            return chosen
        }
        return entries.first
    }

    private static let key = "widget.snapshots"

    /// Meerdere afspraken, zodat de widget kan doorschuiven als de eerste voorbij is.
    static func load() -> [WidgetSnapshot] {
        guard let data = AppGroup.defaults.data(forKey: key),
              let snapshots = try? JSONDecoder().decode([WidgetSnapshot].self, from: data)
        else { return [] }
        return snapshots
    }

    static func save(_ snapshots: [WidgetSnapshot]) {
        guard let data = try? JSONEncoder().encode(snapshots) else { return }
        AppGroup.defaults.set(data, forKey: key)
    }
}

enum WidgetKind {
    static let nextDeparture = "NuWegNextDeparture"
}
