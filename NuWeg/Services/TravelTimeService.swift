import CoreLocation
import Foundation
import MapKit

struct TravelEstimate: Equatable {
    var seconds: Double
    var meters: Double
    var fetchedAt: Date
}

enum TravelTimeError: Error, Equatable {
    case noRoute
    case notConfigured
    case creditExhausted
    case offline
    case other
}

/// Vraagt reistijd en afstand op per vervoermiddel: auto en lopen via MapKit (gratis, rekent verkeer mee),
/// de andere voertuigen via de routedienst. Bewaart het antwoord 10 minuten.
actor TravelTimeService {
    static let shared = TravelTimeService()

    private var cache: [EstimateCacheKey: TravelEstimate] = [:]

    struct Request {
        var mode: TransportMode
        var origin: GeoPoint
        var destination: GeoPoint
        var arrival: Date
        var speedKmh: Double?
        var avoid: [GeoPoint]
        var microcarProfile: RoutingProfile?
    }

    func estimate(_ request: Request) async throws -> TravelEstimate {
        let key = EstimateCacheKey(
            mode: request.mode,
            origin: request.origin,
            destination: request.destination,
            // Verkeer hangt af van het moment; de routedienst niet.
            departure: request.mode == .car ? request.arrival : .distantPast,
            speedKmh: request.speedKmh
        )
        if let cached = cache[key], Date().timeIntervalSince(cached.fetchedAt) < EstimateCacheKey.lifetime {
            return cached
        }

        let result: TravelEstimate
        if request.mode.usesRouteService {
            result = try await routeServiceEstimate(request)
        } else {
            result = try await mapKitEstimate(request)
        }
        cache[key] = result
        return result
    }

    private func routeServiceEstimate(_ request: Request) async throws -> TravelEstimate {
        guard let profile = VehicleRules.routingProfile(
            for: request.mode, speedKmh: request.speedKmh, microcarOverride: request.microcarProfile
        ) else { throw TravelTimeError.other }
        do {
            let route = try await RouteService.shared.route(
                mode: request.mode,
                from: request.origin,
                to: request.destination,
                profile: profile,
                speedKmh: request.speedKmh,
                avoid: request.avoid
            )
            return TravelEstimate(
                seconds: route.summary.durationSeconds, meters: route.summary.distanceMeters, fetchedAt: route.fetchedAt
            )
        } catch let error as RouteServiceError {
            switch error {
            case .notConfigured: throw TravelTimeError.notConfigured
            case .creditExhausted: throw TravelTimeError.creditExhausted
            case .noRoute: throw TravelTimeError.noRoute
            case .offline: throw TravelTimeError.offline
            case .server: throw TravelTimeError.other
            }
        }
    }

    private func mapKitEstimate(_ request: Request) async throws -> TravelEstimate {
        let directions = MKDirections.Request()
        directions.source = MKMapItem(placemark: MKPlacemark(coordinate: request.origin.coordinate))
        directions.destination = MKMapItem(placemark: MKPlacemark(coordinate: request.destination.coordinate))
        directions.transportType = request.mode == .walking ? .walking : .automobile
        // Aankomsttijd meegeven: MapKit rekent dan met het verkeer rond dat moment.
        if request.arrival > Date() {
            directions.arrivalDate = request.arrival
        }
        do {
            let response = try await MKDirections(request: directions).calculateETA()
            return TravelEstimate(seconds: response.expectedTravelTime, meters: response.distance, fetchedAt: Date())
        } catch let error as MKError where error.code == .directionsNotFound || error.code == .placemarkNotFound {
            throw TravelTimeError.noRoute
        } catch let error as URLError where error.code == .notConnectedToInternet {
            throw TravelTimeError.offline
        } catch {
            throw TravelTimeError.other
        }
    }
}

extension GeoPoint {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    init(_ coordinate: CLLocationCoordinate2D) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}
