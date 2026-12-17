import CoreLocation
import Foundation
import SwiftData

/// Een bestemming of het thuisadres.
@Model
final class Place {
    @Attribute(.unique) var id: UUID
    var name: String
    var address: String
    var latitude: Double
    var longitude: Double
    var isHome: Bool
    var isFavorite: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        address: String,
        latitude: Double,
        longitude: Double,
        isHome: Bool = false,
        isFavorite: Bool = false
    ) {
        self.id = id
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.isHome = isHome
        self.isFavorite = isFavorite
        createdAt = .now
    }

    var point: GeoPoint { GeoPoint(latitude: latitude, longitude: longitude) }
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}
