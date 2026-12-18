import Foundation

/// Routeprofiel bij de routemotor (Valhalla) voor één voertuig.
public struct RoutingProfile: Equatable, Sendable {
    public var costing: String
    public var options: [String: JSONValue]

    public init(costing: String, options: [String: JSONValue] = [:]) {
        self.costing = costing
        self.options = options
    }
}

/// Soort weg onder de wielen, voor het overzicht vooraf en de maximumsnelheid.
public enum PathSurface: String, Codable, CaseIterable, Sendable {
    /// Fietspad (G11 of G13).
    case cyclePath
    /// Fiets/bromfietspad (G12a).
    case sharedMopedPath
    /// Rijbaan.
    case carriageway
    /// Voetpad, pad of ander stuk waar je mogelijk moet afstappen.
    case other
}

/// Voertuigregels uit het hoofdstuk Navigatie per voertuig.
///
/// Let op: de kaartdata kan afwijken van de borden op straat. De borden gaan altijd voor.
public enum VehicleRules {
    public static let mopedCarriagewayKmh = 45
    public static let mopedSharedPathOutsideBuiltUpKmh = 40
    public static let mopedSharedPathBuiltUpKmh = 30
    public static let mofaKmh = 25
    public static let microcarKmh = 45
    /// Tot en met deze limiet op de rijbaan ernaast rekenen we een pad als "binnen de bebouwde kom".
    public static let builtUpSpeedLimitKmh = 50

    /// Het routeprofiel per voertuig. `nil` voor auto en lopen: die gaan via MapKit.
    ///
    /// - Parameter speedKmh: de ingestelde snelheid (alleen e-bike en scooters).
    /// - Parameter microcarOverride: instelling op afstand om het brommobielprofiel te wisselen
    ///   zonder nieuwe app-versie (fase 7: vergelijken met `auto` zonder snelwegen).
    public static func routingProfile(
        for mode: TransportMode,
        speedKmh: Double?,
        microcarOverride: RoutingProfile? = nil
    ) -> RoutingProfile? {
        switch mode {
        case .walking, .car:
            return nil
        case .bicycle:
            return RoutingProfile(costing: "bicycle", options: ["bicycle_type": "hybrid"])
        case .eBike:
            return RoutingProfile(costing: "bicycle", options: [
                "bicycle_type": "hybrid",
                "cycling_speed": .number(speedKmh ?? TransportMode.eBike.defaultSpeedKmh ?? 22),
                // Met ondersteuning tellen hellingen nauwelijks.
                "use_hills": 0.9,
            ])
        case .mofa:
            // Geen eigen snorfietsprofiel in Valhalla: fietsprofiel met vaste snelheid (bèta).
            return RoutingProfile(costing: "bicycle", options: [
                "bicycle_type": "hybrid",
                "cycling_speed": .number(min(speedKmh ?? 25, Double(mofaKmh))),
                "use_hills": 1.0,
            ])
        case .moped, .speedPedelec:
            // Speed-pedelec volgt dezelfde regels als de bromfiets.
            let top = mode == .moped ? min(speedKmh ?? 45, 45) : 45
            return RoutingProfile(costing: "motor_scooter", options: [
                "top_speed": .number(max(20, top)),
                "use_primary": 0.5,
            ])
        case .microcar:
            if let microcarOverride { return microcarOverride }
            // Rijbaan; geen fietspaden en geen autosnelwegen. De rekenmotor op het toestel heeft geen
            // eigen brommobielprofiel: autoprofiel met topsnelheid 45 en zonder snelwegen.
            return RoutingProfile(costing: "auto", options: [
                "top_speed": .number(Double(microcarKmh)),
                "exclude_highways": true,
            ])
        }
    }

    /// Vertaalt het soort wegvak uit de kaartdata naar wat het voor dit voertuig is.
    /// - Parameter edgeUse: `edge.use` van Valhalla, zoals "road", "cycleway", "footway".
    public static func surface(for mode: TransportMode, edgeUse: String) -> PathSurface {
        switch edgeUse {
        case "cycleway":
            switch mode {
            case .moped, .speedPedelec:
                // Het bromfietsprofiel rijdt alleen over fietspaden waar bromfietsen mogen: G12a.
                return .sharedMopedPath
            case .microcar, .car:
                return .carriageway
            default:
                return .cyclePath
            }
        case "footway", "pedestrian", "pedestrian_crossing", "sidewalk", "steps", "path",
             "mountain_bike", "bridleway", "elevator", "escalator", "platform":
            return .other
        default:
            return .carriageway
        }
    }

    /// De maximumsnelheid voor het voertuig op dit stuk, of nil als de app er geen toont.
    /// - Parameters:
    ///   - postedLimitKmh: de limiet van het wegvak uit de kaartdata, als die bekend is.
    ///   - isBuiltUpArea: binnen de bebouwde kom; nil als onbekend (dan de laagste waarde).
    public static func speedLimitKmh(
        for mode: TransportMode,
        surface: PathSurface,
        postedLimitKmh: Int?,
        isBuiltUpArea: Bool?
    ) -> Int? {
        let posted = postedLimitKmh.flatMap { $0 > 0 ? $0 : nil }
        switch mode {
        case .moped, .speedPedelec:
            switch surface {
            case .carriageway:
                return min(mopedCarriagewayKmh, posted ?? mopedCarriagewayKmh)
            case .sharedMopedPath, .cyclePath:
                return (isBuiltUpArea ?? true) ? mopedSharedPathBuiltUpKmh : mopedSharedPathOutsideBuiltUpKmh
            case .other:
                return nil
            }
        case .mofa:
            return min(mofaKmh, posted ?? mofaKmh)
        case .microcar:
            return min(microcarKmh, posted ?? microcarKmh)
        default:
            return nil
        }
    }
}

/// Een aaneengesloten stuk route met één soort weg en één maximumsnelheid.
public struct RouteSegment: Equatable, Codable, Sendable {
    public var startMeters: Double
    public var endMeters: Double
    public var surface: PathSurface
    public var speedLimitKmh: Int?

    public var lengthMeters: Double { endMeters - startMeters }
}

/// Eén wegvak zoals de routedienst het teruggeeft.
public struct RouteEdge: Equatable, Sendable {
    public var use: String
    public var lengthMeters: Double
    public var postedLimitKmh: Int?

    public init(use: String, lengthMeters: Double, postedLimitKmh: Int?) {
        self.use = use
        self.lengthMeters = lengthMeters
        self.postedLimitKmh = postedLimitKmh
    }
}

/// Overzicht vooraf: welk deel over fietspad, fiets/bromfietspad en rijbaan loopt.
public struct RouteSurfaceSummary: Equatable, Codable, Sendable {
    public var segments: [RouteSegment]

    public init(segments: [RouteSegment]) {
        self.segments = segments
    }

    public var totalMeters: Double { segments.last?.endMeters ?? 0 }

    public func meters(on surface: PathSurface) -> Double {
        segments.filter { $0.surface == surface }.reduce(0) { $0 + $1.lengthMeters }
    }

    /// Aandeel 0...1 per soort weg, alleen de soorten die voorkomen.
    public var shares: [(surface: PathSurface, share: Double)] {
        let total = totalMeters
        guard total > 0 else { return [] }
        return PathSurface.allCases.compactMap { surface in
            let length = meters(on: surface)
            return length > 0 ? (surface, length / total) : nil
        }
    }

    public func segment(atMeters distance: Double) -> RouteSegment? {
        guard let last = segments.last else { return nil }
        if distance >= last.endMeters { return last }
        return segments.first { distance < $0.endMeters }
    }

    /// Bouwt het overzicht uit de wegvakken van de route.
    public static func build(mode: TransportMode, edges: [RouteEdge]) -> RouteSurfaceSummary {
        var segments: [RouteSegment] = []
        var cursor = 0.0
        // Laatst geziene limiet op een rijbaan: bepaalt of een pad ernaast binnen de bebouwde kom ligt.
        var lastCarriagewayLimit: Int? = edges.lazy.compactMap { edge -> Int? in
            guard VehicleRules.surface(for: mode, edgeUse: edge.use) == .carriageway else { return nil }
            return edge.postedLimitKmh.flatMap { $0 > 0 ? $0 : nil }
        }.first

        for edge in edges where edge.lengthMeters > 0 {
            let surface = VehicleRules.surface(for: mode, edgeUse: edge.use)
            if surface == .carriageway, let limit = edge.postedLimitKmh, limit > 0 {
                lastCarriagewayLimit = limit
            }
            let builtUp = lastCarriagewayLimit.map { $0 <= VehicleRules.builtUpSpeedLimitKmh }
            let limit = VehicleRules.speedLimitKmh(
                for: mode, surface: surface, postedLimitKmh: edge.postedLimitKmh, isBuiltUpArea: builtUp
            )
            let end = cursor + edge.lengthMeters
            if var previous = segments.last, previous.surface == surface, previous.speedLimitKmh == limit {
                previous.endMeters = end
                segments[segments.count - 1] = previous
            } else {
                segments.append(RouteSegment(startMeters: cursor, endMeters: end, surface: surface, speedLimitKmh: limit))
            }
            cursor = end
        }
        return RouteSurfaceSummary(segments: segments)
    }
}
