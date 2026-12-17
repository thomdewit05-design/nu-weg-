import CoreLocation
import Foundation
import Observation

/// De huidige plek als vertrekpunt. Alleen "bij gebruik van de app"; geen locatie op de achtergrond
/// buiten een actieve navigatie.
@MainActor
@Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    static let shared = LocationService()

    private(set) var authorization: CLAuthorizationStatus
    private(set) var lastLocation: CLLocation?

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var waiters: [CheckedContinuation<CLLocation?, Never>] = []

    override private init() {
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    var isAuthorized: Bool {
        authorization == .authorizedWhenInUse || authorization == .authorizedAlways
    }

    var isDenied: Bool {
        authorization == .denied || authorization == .restricted
    }

    func requestPermission() {
        if authorization == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    /// Eén keer de huidige plek, of nil als die niet beschikbaar is.
    func currentLocation() async -> CLLocation? {
        if authorization == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        guard !isDenied else { return nil }
        if let lastLocation, lastLocation.timestamp.timeIntervalSinceNow > -30 {
            return lastLocation
        }
        return await withCheckedContinuation { continuation in
            waiters.append(continuation)
            manager.requestLocation()
        }
    }

    private func resume(with location: CLLocation?) {
        let pending = waiters
        waiters = []
        pending.forEach { $0.resume(returning: location) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            if status == .denied || status == .restricted {
                self.resume(with: nil)
            } else if status != .notDetermined, !self.waiters.isEmpty {
                self.manager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let latest = locations.last
        Task { @MainActor in
            if let latest { self.lastLocation = latest }
            self.resume(with: latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            // Toestemming nog in behandeling: wachten op de volgende update.
            if self.authorization != .notDetermined {
                self.resume(with: self.lastLocation)
            }
        }
    }
}
