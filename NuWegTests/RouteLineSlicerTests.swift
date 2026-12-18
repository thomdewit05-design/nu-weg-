import XCTest

#if canImport(NuWeg)
@testable import NuWeg
#else
@testable import NuWegCore
#endif

final class RouteLineSlicerTests: XCTestCase {
    /// Rechte lijn naar het noorden, vier punten op gelijke afstand.
    private let line = (0 ... 3).map { GeoPoint(latitude: 52.0 + Double($0) * 0.01, longitude: 5.0) }
    private var total: Double { Geo.distanceMeters(from: line[0], to: line[3]) }

    private func segment(_ start: Double, _ end: Double, _ surface: PathSurface) -> RouteSegment {
        RouteSegment(startMeters: start, endMeters: end, surface: surface, speedLimitKmh: nil)
    }

    func testSplitsLinePerSurfaceAndStaysConnected() {
        let half = total / 2
        let slices = RouteLineSlicer.slices(points: line, segments: [
            segment(0, half, .cyclePath), segment(half, total, .carriageway),
        ])
        XCTAssertEqual(slices.map(\.surface), [.cyclePath, .carriageway])
        XCTAssertEqual(slices[0].points.first, line[0])
        XCTAssertEqual(slices[1].points.last, line[3])
        // Het knippunt ligt halverwege en beide stukken sluiten op elkaar aan.
        XCTAssertEqual(slices[0].points.last!.latitude, 52.015, accuracy: 0.0001)
        XCTAssertEqual(slices[0].points.last, slices[1].points.first)
        XCTAssertEqual(slices[0].points.count, 3)
    }

    func testMergesNeighbouringSegmentsOfSameSurface() {
        let slices = RouteLineSlicer.slices(points: line, segments: [
            segment(0, 100, .cyclePath), segment(100, 300, .cyclePath), segment(300, total, .sharedMopedPath),
        ])
        XCTAssertEqual(slices.map(\.surface), [.cyclePath, .sharedMopedPath])
    }

    func testScalesWhenSegmentsAndLineDifferInLength() {
        // De wegvakken tellen samen maar 1000 m; de verhouding blijft de helft.
        let slices = RouteLineSlicer.slices(points: line, segments: [
            segment(0, 500, .cyclePath), segment(500, 1000, .carriageway),
        ])
        XCTAssertEqual(slices[0].points.last!.latitude, 52.015, accuracy: 0.0001)
        XCTAssertEqual(slices[1].points.last, line[3])
    }

    func testSkipsTravelledPart() {
        let half = total / 2
        let segments = [segment(0, half, .cyclePath), segment(half, total, .carriageway)]
        let partly = RouteLineSlicer.slices(points: line, segments: segments, fromMeters: total / 6)
        XCTAssertEqual(partly.map(\.surface), [.cyclePath, .carriageway])
        XCTAssertEqual(partly[0].points.first!.latitude, 52.005, accuracy: 0.0001)

        let later = RouteLineSlicer.slices(points: line, segments: segments, fromMeters: total * 0.75)
        XCTAssertEqual(later.map(\.surface), [.carriageway])
        XCTAssertEqual(later[0].points.first!.latitude, 52.0225, accuracy: 0.0001)
        XCTAssertEqual(later[0].points.last, line[3])

        XCTAssertTrue(RouteLineSlicer.slices(points: line, segments: segments, fromMeters: total + 50).isEmpty)
    }

    func testEmptyInput() {
        XCTAssertTrue(RouteLineSlicer.slices(points: line, segments: []).isEmpty)
        XCTAssertTrue(RouteLineSlicer.slices(points: [line[0]], segments: [segment(0, 10, .cyclePath)]).isEmpty)
    }
}
