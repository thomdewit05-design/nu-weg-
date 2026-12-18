import Foundation

enum RouteServiceError: Error, Equatable {
    /// De kaartgegevens staan nog niet op het toestel.
    case notConfigured
    /// Het tegoed bij de routedienst is op, of het tussenstation remt af.
    case creditExhausted
    case noRoute
    case offline
    case server(Int)
}

/// Rekent routes uit op het toestel zelf (zie `LocalRouter`), met de gedownloade kaartgegevens.
/// Antwoorden blijven 10 minuten bewaard, zodat vergelijken en navigeren dezelfde route delen.
actor RouteService {
    static let shared = RouteService()

    struct CachedRoute {
        var summary: ValhallaAPI.RouteSummary
        /// Het ruwe antwoord, zodat de navigatie het zonder nieuw verzoek kan gebruiken.
        var data: Data
        var fetchedAt: Date
    }

    private var cache: [EstimateCacheKey: CachedRoute] = [:]

    /// Route en reistijd voor een voertuig met een eigen routeprofiel.
    func route(
        mode: TransportMode,
        from origin: GeoPoint,
        to destination: GeoPoint,
        profile: RoutingProfile,
        speedKmh: Double?,
        avoid: [GeoPoint],
        headingDegrees: Int? = nil,
        useCache: Bool = true
    ) async throws -> CachedRoute {
        let key = EstimateCacheKey(mode: mode, origin: origin, destination: destination, departure: .distantPast, speedKmh: speedKmh)
        if useCache, let cached = cache[key], Date().timeIntervalSince(cached.fetchedAt) < EstimateCacheKey.lifetime {
            return cached
        }
        let body = ValhallaAPI.routeRequestBody(
            from: origin,
            to: destination,
            profile: profile,
            language: AppConfig.routingLanguage,
            avoid: avoid,
            headingDegrees: headingDegrees
        )
        let data = try await calculate(body) { try await LocalRouter.shared.route($0) }
        let summary: ValhallaAPI.RouteSummary
        do {
            summary = try ValhallaAPI.parseRouteSummary(data)
        } catch {
            throw RouteServiceError.noRoute
        }
        let cached = CachedRoute(summary: summary, data: data, fetchedAt: Date())
        if headingDegrees == nil {
            cache[key] = cached
        }
        return cached
    }

    /// De wegvakken onder een route: soort weg en maximumsnelheid.
    func surfaceSummary(mode: TransportMode, geometry: String, costing: String) async throws -> RouteSurfaceSummary {
        let body = ValhallaAPI.traceAttributesBody(encodedPolyline: geometry, costing: costing)
        let data = try await calculate(body) { try await LocalRouter.shared.traceAttributes($0) }
        let edges = try ValhallaAPI.parseEdges(data)
        return RouteSurfaceSummary.build(mode: mode, edges: edges)
    }

    private func calculate(_ body: JSONValue, with action: (String) async throws -> Data) async throws -> Data {
        guard MapDataFiles.isInstalled else { throw RouteServiceError.notConfigured }
        let json = String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
        do {
            return try await action(json)
        } catch LocalRouterError.noData {
            throw RouteServiceError.notConfigured
        } catch LocalRouterError.rejected {
            // De rekenmotor meldt een fout als er geen route is voor dit voertuig.
            throw RouteServiceError.noRoute
        } catch {
            throw RouteServiceError.server(0)
        }
    }
}
