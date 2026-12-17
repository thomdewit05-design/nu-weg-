import Foundation

/// De acht vervoermiddelen die Nu Weg naast elkaar zet.
/// Pure waarden, zonder UI of netwerk, zodat de rekenkern en de widget ze kunnen delen.
public enum TransportMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case walking
    case bicycle
    case eBike
    case speedPedelec
    case mofa        // snorfiets, blauw kenteken, 25 km/u
    case moped       // bromfiets, geel kenteken, 45 km/u
    case microcar    // brommobiel, 45 km/u
    case car

    public var id: String { rawValue }

    /// Volgorde op het vergelijkingsscherm.
    public static let displayOrder: [TransportMode] = [
        .walking, .bicycle, .eBike, .speedPedelec, .mofa, .moped, .microcar, .car,
    ]

    public var isTwoWheeler: Bool {
        switch self {
        case .bicycle, .eBike, .speedPedelec, .mofa, .moped: true
        case .walking, .microcar, .car: false
        }
    }

    /// Auto en lopen krijgen reistijd van MapKit; de rest van de routedienst.
    public var usesRouteService: Bool {
        switch self {
        case .walking, .car: false
        default: true
        }
    }

    /// Voor deze voertuigen navigeert de app zelf. Auto en lopen openen een kaarten-app.
    public var hasOwnNavigation: Bool { usesRouteService }

    /// Alleen e-bike en scooters hebben een instelbare snelheid.
    public var hasAdjustableSpeed: Bool {
        switch self {
        case .eBike, .mofa, .moped: true
        default: false
        }
    }

    /// Snorfiets is in versie 1 bèta: de routemotor kent de snorfietsverboden niet.
    public var isBeta: Bool { self == .mofa }

    public var defaultPrepMinutes: Int {
        switch self {
        case .walking: 2
        case .bicycle, .eBike, .speedPedelec, .mofa, .moped: 4
        case .microcar: 3
        case .car: 3
        }
    }

    /// Natransport: stallen of parkeren plus lopen naar de ingang.
    public var defaultEgressMinutes: Int {
        switch self {
        case .walking: 0
        case .bicycle, .eBike, .speedPedelec, .mofa, .moped: 2
        case .microcar: 4
        case .car: 6
        }
    }

    public var defaultSpeedKmh: Double? {
        switch self {
        case .eBike: 22
        case .mofa: 25
        case .moped: 45
        default: nil
        }
    }

    public var speedRangeKmh: ClosedRange<Double>? {
        switch self {
        case .eBike: 15...25
        case .mofa: 15...25
        case .moped: 25...45
        default: nil
        }
    }

    public var symbolName: String {
        switch self {
        case .walking: "figure.walk"
        case .bicycle: "bicycle"
        case .eBike: "bolt.circle"
        case .speedPedelec: "bolt.horizontal.circle"
        case .mofa: "scooter"
        case .moped: "moped"
        case .microcar: "car.side"
        case .car: "car"
        }
    }
}

/// Kleur van het kenteken: voorkomt dat een snorfiets als bromfiets wordt gekozen of omgekeerd.
public enum PlateColor: String, Codable, CaseIterable, Sendable {
    case blue    // snorfiets
    case yellow  // bromfiets

    public var mode: TransportMode { self == .blue ? .mofa : .moped }
}

/// Aandrijving van de snorfiets: bepaalt of het onverplichte fietspad (G13) is toegestaan.
public enum Propulsion: String, Codable, CaseIterable, Sendable {
    case electric
    case petrol
}
