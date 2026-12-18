#if canImport(NuWeg) && canImport(FerrostarCoreFFI)
import FerrostarCoreFFI
import XCTest
@testable import NuWeg

/// Rekent echte routes uit met de rekenmotor op het toestel en de kaartgegevens van Nederland.
/// Draait alleen als de omgevingsvariabele NUWEG_TILES naar `nederland.tar` wijst (zie de
/// workflow Build); anders worden de tests overgeslagen.
final class LocalRouterIntegrationTests: XCTestCase {
    private static let amsterdam = GeoPoint(latitude: 52.3791, longitude: 4.9003)
    private static let utrecht = GeoPoint(latitude: 52.0907, longitude: 5.1214)

    private func makeRouter() throws -> LocalRouter {
        guard let path = ProcessInfo.processInfo.environment["NUWEG_TILES"], !path.isEmpty,
              FileManager.default.fileExists(atPath: path) else {
            throw XCTSkip("Geen kaartgegevens: NUWEG_TILES is niet gezet.")
        }
        return LocalRouter(tarOverride: URL(fileURLWithPath: path))
    }

    private func route(_ mode: TransportMode, with router: LocalRouter) async throws -> (ValhallaAPI.RouteSummary, Data) {
        let profile = try XCTUnwrap(VehicleRules.routingProfile(for: mode, speedKmh: mode.defaultSpeedKmh))
        let body = ValhallaAPI.routeRequestBody(
            from: Self.amsterdam, to: Self.utrecht, profile: profile, language: "nl-NL"
        )
        let json = String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
        let data = try await router.route(json)
        return (try ValhallaAPI.parseRouteSummary(data), data)
    }

    func testEveryVehicleGetsARouteFromAmsterdamToUtrecht() async throws {
        let router = try makeRouter()
        for mode in TransportMode.allCases where mode.usesRouteService {
            let (summary, data) = try await route(mode, with: router)
            print("ROUTE \(mode.rawValue): \(Int(summary.distanceMeters / 100) / 10) km, \(Int(summary.durationSeconds / 60)) min")
            XCTAssertGreaterThan(summary.distanceMeters, 30000, "\(mode)")
            XCTAssertLessThan(summary.distanceMeters, 90000, "\(mode)")
            XCTAssertGreaterThan(summary.durationSeconds, 20 * 60, "\(mode)")
            XCTAssertFalse(summary.geometry.isEmpty, "\(mode)")

            // De navigatie moet hetzelfde antwoord kunnen lezen, met aanwijzingen per stap.
            let routes = try createOsrmResponseParser(polylinePrecision: 6).parseResponse(response: data)
            let first = try XCTUnwrap(routes.first, "\(mode)")
            XCTAssertGreaterThan(first.steps.count, 3, "\(mode)")
            XCTAssertTrue(first.steps.contains { !$0.visualInstructions.isEmpty }, "\(mode): geen aanwijzingen op het scherm")
            XCTAssertTrue(first.steps.contains { !$0.spokenInstructions.isEmpty }, "\(mode): geen gesproken aanwijzingen")
        }
    }

    func testSlowerVehiclesTakeLonger() async throws {
        let router = try makeRouter()
        let bicycle = try await route(.bicycle, with: router).0
        let moped = try await route(.moped, with: router).0
        XCTAssertGreaterThan(bicycle.durationSeconds, moped.durationSeconds)
    }

    func testSurfaceSummaryAlongMopedRoute() async throws {
        let router = try makeRouter()
        let (summary, _) = try await route(.moped, with: router)
        let profile = try XCTUnwrap(VehicleRules.routingProfile(for: .moped, speedKmh: 45))
        let body = ValhallaAPI.traceAttributesBody(encodedPolyline: summary.geometry, costing: profile.costing)
        let data = try await router.traceAttributes(String(decoding: try JSONEncoder().encode(body), as: UTF8.self))
        let edges = try ValhallaAPI.parseEdges(data)
        let surfaces = RouteSurfaceSummary.build(mode: .moped, edges: edges)
        XCTAssertFalse(surfaces.segments.isEmpty)
        XCTAssertEqual(surfaces.totalMeters, summary.distanceMeters, accuracy: summary.distanceMeters * 0.1)
    }

    func testUnreachableDestinationIsReportedAsRejected() async throws {
        let router = try makeRouter()
        let profile = try XCTUnwrap(VehicleRules.routingProfile(for: .bicycle, speedKmh: nil))
        // Midden op de Noordzee: geen weg in de buurt.
        let body = ValhallaAPI.routeRequestBody(
            from: Self.amsterdam, to: GeoPoint(latitude: 54.5, longitude: 3.0), profile: profile, language: "nl-NL"
        )
        do {
            _ = try await router.route(String(decoding: try JSONEncoder().encode(body), as: UTF8.self))
            XCTFail("Verwachtte een fout")
        } catch LocalRouterError.rejected {
            // goed
        }
    }
}
#endif
