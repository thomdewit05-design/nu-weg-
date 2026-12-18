import Foundation

/// Bouwt verzoeken voor de routedienst en leest de antwoorden. Geen netwerk: dat doet `RouteService`.
public enum ValhallaAPI {
    /// Verzoek voor een route in het formaat dat ook de navigatie gebruikt (OSRM met aanwijzingen),
    /// zodat vertrektijd en navigatie op dezelfde route zijn gebaseerd.
    public static func routeRequestBody(
        from origin: GeoPoint,
        to destination: GeoPoint,
        profile: RoutingProfile,
        language: String,
        avoid: [GeoPoint] = [],
        headingDegrees: Int? = nil
    ) -> JSONValue {
        var start: [String: JSONValue] = [
            "lat": .number(origin.latitude),
            "lon": .number(origin.longitude),
            "type": "break",
        ]
        if let headingDegrees {
            start["heading"] = .number(Double(headingDegrees))
        }
        var body: [String: JSONValue] = [
            "format": "osrm",
            "costing": .string(profile.costing),
            "locations": [
                .object(start),
                ["lat": .number(destination.latitude), "lon": .number(destination.longitude), "type": "break"],
            ],
            "banner_instructions": true,
            "voice_instructions": true,
            "units": "kilometers",
            "language": .string(language),
            "filters": [
                "action": "include",
                "attributes": [
                    "shape_attributes.speed",
                    "shape_attributes.speed_limit",
                    "shape_attributes.time",
                    "shape_attributes.length",
                ],
            ],
        ]
        if !profile.options.isEmpty {
            body["costing_options"] = [profile.costing: .object(profile.options)]
        }
        if !avoid.isEmpty {
            // "Hier mag ik niet rijden": het wegvak bij deze plek wordt overgeslagen.
            body["exclude_locations"] = .array(avoid.map {
                ["lat": .number($0.latitude), "lon": .number($0.longitude)]
            })
        }
        return .object(body)
    }

    /// Verzoek om de wegvakken onder een route (soort weg en limiet), voor het overzicht vooraf.
    public static func traceAttributesBody(encodedPolyline: String, costing: String) -> JSONValue {
        [
            "encoded_polyline": .string(encodedPolyline),
            "shape_match": "map_snap",
            "costing": .string(costing),
            "units": "kilometers",
            "filters": [
                "action": "include",
                "attributes": ["edge.use", "edge.length", "edge.speed_limit"],
            ],
        ]
    }

    public struct RouteSummary: Equatable, Sendable {
        public var durationSeconds: Double
        public var distanceMeters: Double
        /// Routelijn als encoded polyline met precisie 6.
        public var geometry: String
    }

    public enum ParseError: Error, Equatable {
        case noRoute
        case service(String)
    }

    private struct OSRMResponse: Decodable {
        struct Route: Decodable {
            var duration: Double
            var distance: Double
            var geometry: String
        }
        var code: String?
        var message: String?
        var routes: [Route]?
    }

    private struct ErrorResponse: Decodable {
        var error: String?
        var message: String?
    }

    public static func parseRouteSummary(_ data: Data) throws -> RouteSummary {
        guard let response = try? JSONDecoder().decode(OSRMResponse.self, from: data) else {
            if let error = try? JSONDecoder().decode(ErrorResponse.self, from: data),
               let text = error.error ?? error.message {
                throw ParseError.service(text)
            }
            throw ParseError.noRoute
        }
        guard let route = response.routes?.first else {
            if let message = response.message { throw ParseError.service(message) }
            throw ParseError.noRoute
        }
        return RouteSummary(durationSeconds: route.duration, distanceMeters: route.distance, geometry: route.geometry)
    }

    private struct TraceResponse: Decodable {
        struct Edge: Decodable {
            var use: String?
            var length: Double?
            var speedLimit: Double?

            enum CodingKeys: String, CodingKey {
                case use, length
                case speedLimit = "speed_limit"
            }
        }
        var edges: [Edge]?
    }

    /// Leest de wegvakken; lengtes komen in kilometers binnen.
    public static func parseEdges(_ data: Data) throws -> [RouteEdge] {
        let response = try JSONDecoder().decode(TraceResponse.self, from: data)
        guard let edges = response.edges, !edges.isEmpty else { throw ParseError.noRoute }
        return edges.map { edge in
            RouteEdge(
                use: edge.use ?? "road",
                lengthMeters: (edge.length ?? 0) * 1000,
                postedLimitKmh: edge.speedLimit.flatMap { $0 > 0 && $0 < 200 ? Int($0) : nil }
            )
        }
    }
}
