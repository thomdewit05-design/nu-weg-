import Foundation

/// Een stuk van de routelijn met één soort weg, om op de kaart in één kleur te tekenen.
public struct RouteLineSlice: Equatable, Sendable {
    public var surface: PathSurface
    public var points: [GeoPoint]
}

/// Knipt de routelijn in stukken per soort weg. Bevat geen netwerk- of kaartcode.
public enum RouteLineSlicer {
    /// - Parameters:
    ///   - points: de routelijn.
    ///   - segments: de wegvakken langs de route, in meters vanaf het begin.
    ///   - fromMeters: sla het al gereden deel over.
    public static func slices(
        points: [GeoPoint], segments: [RouteSegment], fromMeters: Double = 0
    ) -> [RouteLineSlice] {
        guard points.count >= 2, let segmentTotal = segments.last?.endMeters, segmentTotal > 0 else { return [] }

        // Afstand langs de lijn tot elk punt.
        var cumulative = [0.0]
        cumulative.reserveCapacity(points.count)
        for index in 1 ..< points.count {
            cumulative.append(cumulative[index - 1] + Geo.distanceMeters(from: points[index - 1], to: points[index]))
        }
        let lineTotal = cumulative[points.count - 1]
        guard lineTotal > 0 else { return [] }
        // De wegvakken en de lijn zijn apart gemeten; de schaal trekt ze gelijk.
        let scale = lineTotal / segmentTotal

        // Opeenvolgende wegvakken van dezelfde soort worden één stuk.
        var runs: [(surface: PathSurface, start: Double, end: Double)] = []
        for segment in segments where segment.endMeters > segment.startMeters {
            if let last = runs.last, last.surface == segment.surface {
                runs[runs.count - 1].end = segment.endMeters * scale
            } else {
                runs.append((segment.surface, segment.startMeters * scale, segment.endMeters * scale))
            }
        }
        guard !runs.isEmpty else { return [] }
        runs[0].start = 0
        runs[runs.count - 1].end = lineTotal

        let skip = min(max(0, fromMeters * scale), lineTotal)
        var result: [RouteLineSlice] = []
        var index = 1
        for run in runs {
            let start = max(run.start, skip)
            guard run.end > start else { continue }
            while index < points.count - 1, cumulative[index] <= start { index += 1 }
            var slice = [point(at: start, before: index, points: points, cumulative: cumulative)]
            var cursor = index
            while cursor < points.count, cumulative[cursor] < run.end {
                if cumulative[cursor] > start { slice.append(points[cursor]) }
                cursor += 1
            }
            let endIndex = min(cursor, points.count - 1)
            slice.append(point(at: run.end, before: endIndex, points: points, cumulative: cumulative))
            index = max(1, endIndex)
            result.append(RouteLineSlice(surface: run.surface, points: slice))
        }
        return result
    }

    /// Het punt op `meters` langs de lijn, op het stuk dat eindigt bij punt `index`.
    private static func point(at meters: Double, before index: Int, points: [GeoPoint], cumulative: [Double]) -> GeoPoint {
        let from = points[index - 1], to = points[index]
        let length = cumulative[index] - cumulative[index - 1]
        guard length > 0 else { return to }
        let fraction = min(1, max(0, (meters - cumulative[index - 1]) / length))
        return GeoPoint(
            latitude: from.latitude + (to.latitude - from.latitude) * fraction,
            longitude: from.longitude + (to.longitude - from.longitude) * fraction
        )
    }
}
