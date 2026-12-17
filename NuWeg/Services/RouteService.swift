import Foundation

enum RouteServiceError: Error, Equatable {
    /// Het tussenstation is nog niet ingesteld (zie Config/Secrets.xcconfig).
    case notConfigured
    /// Het tegoed bij de routedienst is op, of het tussenstation remt af.
    case creditExhausted
    case noRoute
    case offline
    case server(Int)
}

/// Praat met de routedienst (Valhalla bij Stadia Maps) via het tussenstation dat de sleutel bewaart.
/// Antwoorden blijven 10 minuten bewaard, zodat vergelijken en navigeren dezelfde route delen
/// en elke route maar één keer tegoed kost.
actor RouteService {
    static let shared = RouteService()

    struct CachedRoute {
        var summary: Valhalla.RouteSummary
        /// Het ruwe antwoord, zodat de navigatie het zonder nieuw verzoek kan gebruiken.
        var data: Data
        var fetchedAt: Date
    }

    private var cache: [EstimateCacheKey: CachedRoute] = [:]
    private let session: URLSession

    init(session: URLSession = RouteService.makeSession()) {
        self.session = session
    }

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }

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
        guard let url = AppConfig.routeURL else { throw RouteServiceError.notConfigured }
        let body = Valhalla.routeRequestBody(
            from: origin,
            to: destination,
            profile: profile,
            language: AppConfig.routingLanguage,
            avoid: avoid,
            headingDegrees: headingDegrees
        )
        let data = try await post(body, to: url)
        let summary: Valhalla.RouteSummary
        do {
            summary = try Valhalla.parseRouteSummary(data)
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
        guard let url = AppConfig.traceAttributesURL else { throw RouteServiceError.notConfigured }
        let data = try await post(Valhalla.traceAttributesBody(encodedPolyline: geometry, costing: costing), to: url)
        let edges = try Valhalla.parseEdges(data)
        return RouteSurfaceSummary.build(mode: mode, edges: edges)
    }

    private func post(_ body: JSONValue, to url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(AppConfig.proxyClientID, forHTTPHeaderField: "X-NuWeg-Client")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .timedOut, .cannotFindHost,
                 .cannotConnectToHost, .internationalRoamingOff:
                throw RouteServiceError.offline
            default:
                throw error
            }
        }
        guard let http = response as? HTTPURLResponse else { throw RouteServiceError.server(0) }
        switch http.statusCode {
        case 200..<300:
            return data
        case 402, 429:
            throw RouteServiceError.creditExhausted
        case 400, 404:
            // Valhalla antwoordt met 400 als er geen route is voor dit voertuig.
            throw RouteServiceError.noRoute
        default:
            throw RouteServiceError.server(http.statusCode)
        }
    }
}
