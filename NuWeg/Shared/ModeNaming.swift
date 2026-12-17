import Foundation

extension TransportMode {
    var localizedName: String {
        switch self {
        case .walking: String(localized: "Lopen")
        case .bicycle: String(localized: "Fiets")
        case .eBike: String(localized: "E-bike")
        case .speedPedelec: String(localized: "Speed-pedelec")
        case .mofa: String(localized: "Snorfiets")
        case .moped: String(localized: "Bromfiets")
        case .microcar: String(localized: "Brommobiel")
        case .car: String(localized: "Auto")
        }
    }

    /// Korte uitleg bij de voertuigkeuze, zodat niemand het verkeerde voertuig kiest.
    var localizedHint: String {
        switch self {
        case .walking: String(localized: "Te voet")
        case .bicycle: String(localized: "Gewone fiets")
        case .eBike: String(localized: "Trapondersteuning tot 25 km/u")
        case .speedPedelec: String(localized: "Geel kenteken, tot 45 km/u, helm verplicht")
        case .mofa: String(localized: "Blauw kenteken, 25 km/u")
        case .moped: String(localized: "Geel kenteken, 45 km/u")
        case .microcar: String(localized: "45 km/u, niet op de autoweg of snelweg")
        case .car: String(localized: "Personenauto")
        }
    }
}

enum TimeText {
    /// "08:33"
    static func clock(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// "ma 08:33" als het niet vandaag is, anders "08:33".
    static func dayAndClock(_ date: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(date) { return clock(date) }
        if calendar.isDateInTomorrow(date) {
            return String(localized: "morgen \(clock(date))")
        }
        return date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    static func minutes(_ minutes: Int) -> String {
        if minutes >= 60 {
            let hours = String(minutes / 60)
            let rest = String(minutes % 60)
            return minutes % 60 == 0
                ? String(localized: "\(hours) u")
                : String(localized: "\(hours) u \(rest) min")
        }
        return String(localized: "\(String(minutes)) min")
    }

    static func distance(_ meters: Double) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }
}
