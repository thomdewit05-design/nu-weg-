import Foundation

/// Sleutel voor het 10 minuten bewaren van antwoorden van MapKit en de routedienst.
public struct EstimateCacheKey: Hashable, Sendable {
    public var mode: TransportMode
    public var origin: GeoPoint
    public var destination: GeoPoint
    /// Vertrekmoment afgerond op een kwartier: verkeer verschilt per moment, niet per minuut.
    public var departureBucket: Int
    public var speedKmh: Int

    public static let lifetime: TimeInterval = 10 * 60

    public init(mode: TransportMode, origin: GeoPoint, destination: GeoPoint, departure: Date, speedKmh: Double?) {
        self.mode = mode
        // Ongeveer 11 meter nauwkeurig: dezelfde voordeur geeft dezelfde sleutel.
        self.origin = Self.rounded(origin)
        self.destination = Self.rounded(destination)
        departureBucket = Int(departure.timeIntervalSince1970 / 900)
        self.speedKmh = Int((speedKmh ?? 0).rounded())
    }

    static func rounded(_ point: GeoPoint) -> GeoPoint {
        GeoPoint(
            latitude: (point.latitude * 10_000).rounded() / 10_000,
            longitude: (point.longitude * 10_000).rounded() / 10_000
        )
    }
}
