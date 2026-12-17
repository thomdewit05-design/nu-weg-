import Foundation
import MapKit
import UIKit

/// Navigatie voor auto en lopen: daarvoor opent de app Apple Kaarten of Google Maps.
/// Ook de noodoplossing als het tegoed bij de routedienst op is.
@MainActor
enum ExternalMaps {
    static var isGoogleMapsInstalled: Bool {
        guard let url = URL(string: "comgooglemaps://") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    static func open(destination: GeoPoint, name: String, mode: TransportMode, preferGoogle: Bool = Preferences.useGoogleMaps) {
        if preferGoogle, isGoogleMapsInstalled, let url = googleURL(destination: destination, mode: mode) {
            UIApplication.shared.open(url)
            return
        }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate))
        item.name = name
        let direction: String
        switch mode {
        case .walking: direction = MKLaunchOptionsDirectionsModeWalking
        case .bicycle, .eBike, .mofa: direction = MKLaunchOptionsDirectionsModeCycling
        default: direction = MKLaunchOptionsDirectionsModeDriving
        }
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: direction])
    }

    private static func googleURL(destination: GeoPoint, mode: TransportMode) -> URL? {
        let direction: String
        switch mode {
        case .walking: direction = "walking"
        case .bicycle, .eBike, .mofa: direction = "bicycling"
        default: direction = "driving"
        }
        return URL(string: "comgooglemaps://?daddr=\(destination.latitude),\(destination.longitude)&directionsmode=\(direction)")
    }
}
