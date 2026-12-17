import Foundation

/// Een coördinaat zonder CoreLocation, zodat de rekenkern overal compileert.
public struct GeoPoint: Equatable, Hashable, Codable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

public enum Geo {
    static let earthRadiusMeters = 6_371_000.0

    /// Beginkoers van de rechte lijn (grootcirkel) van `from` naar `to`, 0..<360 graden.
    public static func bearingDegrees(from: GeoPoint, to: GeoPoint) -> Double {
        let lat1 = from.latitude * .pi / 180
        let lat2 = to.latitude * .pi / 180
        let deltaLon = (to.longitude - from.longitude) * .pi / 180
        let y = sin(deltaLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(deltaLon)
        let degrees = atan2(y, x) * 180 / .pi
        return (degrees + 360).truncatingRemainder(dividingBy: 360)
    }

    public static func distanceMeters(from: GeoPoint, to: GeoPoint) -> Double {
        let lat1 = from.latitude * .pi / 180
        let lat2 = to.latitude * .pi / 180
        let deltaLat = lat2 - lat1
        let deltaLon = (to.longitude - from.longitude) * .pi / 180
        let a = sin(deltaLat / 2) * sin(deltaLat / 2)
            + cos(lat1) * cos(lat2) * sin(deltaLon / 2) * sin(deltaLon / 2)
        return earthRadiusMeters * 2 * atan2(sqrt(a), sqrt(1 - a))
    }
}

/// Google "encoded polyline", het formaat waarin Valhalla routes teruggeeft (precisie 6).
public enum Polyline {
    public static func decode(_ encoded: String, precision: Int = 6) -> [GeoPoint] {
        let factor = pow(10.0, Double(precision))
        let bytes = Array(encoded.utf8)
        var index = 0
        var latitude = 0
        var longitude = 0
        var points: [GeoPoint] = []

        func nextValue() -> Int? {
            var result = 0
            var shift = 0
            while index < bytes.count {
                let byte = Int(bytes[index]) - 63
                index += 1
                result |= (byte & 0x1F) << shift
                shift += 5
                if byte < 0x20 {
                    return (result & 1) != 0 ? ~(result >> 1) : (result >> 1)
                }
            }
            return nil
        }

        while index < bytes.count {
            guard let deltaLat = nextValue(), let deltaLon = nextValue() else { break }
            latitude += deltaLat
            longitude += deltaLon
            points.append(GeoPoint(latitude: Double(latitude) / factor, longitude: Double(longitude) / factor))
        }
        return points
    }

    public static func encode(_ points: [GeoPoint], precision: Int = 6) -> String {
        let factor = pow(10.0, Double(precision))
        var output = ""
        var previousLat = 0
        var previousLon = 0

        func append(_ value: Int) {
            var shifted = value < 0 ? ~(value << 1) : (value << 1)
            while shifted >= 0x20 {
                output.unicodeScalars.append(UnicodeScalar(UInt8((0x20 | (shifted & 0x1F)) + 63)))
                shifted >>= 5
            }
            output.unicodeScalars.append(UnicodeScalar(UInt8(shifted + 63)))
        }

        for point in points {
            let lat = Int((point.latitude * factor).rounded())
            let lon = Int((point.longitude * factor).rounded())
            append(lat - previousLat)
            append(lon - previousLon)
            previousLat = lat
            previousLon = lon
        }
        return output
    }
}
