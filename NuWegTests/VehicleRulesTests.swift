import XCTest

#if canImport(NuWeg)
@testable import NuWeg
#else
@testable import NuWegCore
#endif

final class VehicleRulesTests: XCTestCase {
    // MARK: Routeprofielen

    func testRoutingProfilesPerVehicle() {
        XCTAssertNil(VehicleRules.routingProfile(for: .walking, speedKmh: nil))
        XCTAssertNil(VehicleRules.routingProfile(for: .car, speedKmh: nil))
        XCTAssertEqual(VehicleRules.routingProfile(for: .bicycle, speedKmh: nil)?.costing, "bicycle")
        XCTAssertEqual(VehicleRules.routingProfile(for: .eBike, speedKmh: 20)?.costing, "bicycle")
        XCTAssertEqual(VehicleRules.routingProfile(for: .mofa, speedKmh: nil)?.costing, "bicycle")
        XCTAssertEqual(VehicleRules.routingProfile(for: .moped, speedKmh: nil)?.costing, "motor_scooter")
        XCTAssertEqual(VehicleRules.routingProfile(for: .speedPedelec, speedKmh: nil)?.costing, "motor_scooter")
        XCTAssertEqual(VehicleRules.routingProfile(for: .microcar, speedKmh: nil)?.costing, "low_speed_vehicle")
    }

    func testEveryNavigableModeHasARoutingProfile() {
        for mode in TransportMode.allCases {
            XCTAssertEqual(VehicleRules.routingProfile(for: mode, speedKmh: nil) != nil, mode.usesRouteService, "\(mode)")
            XCTAssertEqual(mode.hasOwnNavigation, mode.usesRouteService, "\(mode)")
        }
    }

    func testSpeedSettingsAreApplied() {
        XCTAssertEqual(VehicleRules.routingProfile(for: .eBike, speedKmh: 19)?.options["cycling_speed"], .number(19))
        // De snorfiets gaat nooit harder dan 25 km/u, de bromfiets nooit harder dan 45.
        XCTAssertEqual(VehicleRules.routingProfile(for: .mofa, speedKmh: 40)?.options["cycling_speed"], .number(25))
        XCTAssertEqual(VehicleRules.routingProfile(for: .moped, speedKmh: 60)?.options["top_speed"], .number(45))
        XCTAssertEqual(VehicleRules.routingProfile(for: .moped, speedKmh: 35)?.options["top_speed"], .number(35))
        XCTAssertEqual(VehicleRules.routingProfile(for: .speedPedelec, speedKmh: 30)?.options["top_speed"], .number(45))
    }

    func testMicrocarProfileCanBeOverriddenRemotely() {
        let override = RoutingProfile(costing: "auto", options: ["use_highways": 0])
        XCTAssertEqual(VehicleRules.routingProfile(for: .microcar, speedKmh: nil, microcarOverride: override), override)
        XCTAssertEqual(VehicleRules.routingProfile(for: .moped, speedKmh: nil, microcarOverride: override)?.costing, "motor_scooter")
    }

    // MARK: Soort weg

    func testCyclewayMeaningDependsOnVehicle() {
        XCTAssertEqual(VehicleRules.surface(for: .bicycle, edgeUse: "cycleway"), .cyclePath)
        XCTAssertEqual(VehicleRules.surface(for: .mofa, edgeUse: "cycleway"), .cyclePath)
        XCTAssertEqual(VehicleRules.surface(for: .moped, edgeUse: "cycleway"), .sharedMopedPath)
        XCTAssertEqual(VehicleRules.surface(for: .speedPedelec, edgeUse: "cycleway"), .sharedMopedPath)
        XCTAssertEqual(VehicleRules.surface(for: .moped, edgeUse: "road"), .carriageway)
        XCTAssertEqual(VehicleRules.surface(for: .bicycle, edgeUse: "footway"), .other)
        XCTAssertEqual(VehicleRules.surface(for: .microcar, edgeUse: "living_street"), .carriageway)
    }

    // MARK: Maximumsnelheid

    func testMopedSpeedLimits() {
        // 45 op de rijbaan, 40 op het fiets/bromfietspad buiten de bebouwde kom en 30 erbinnen.
        XCTAssertEqual(VehicleRules.speedLimitKmh(for: .moped, surface: .carriageway, postedLimitKmh: 80, isBuiltUpArea: false), 45)
        XCTAssertEqual(VehicleRules.speedLimitKmh(for: .moped, surface: .sharedMopedPath, postedLimitKmh: nil, isBuiltUpArea: false), 40)
        XCTAssertEqual(VehicleRules.speedLimitKmh(for: .moped, surface: .sharedMopedPath, postedLimitKmh: nil, isBuiltUpArea: true), 30)
        // Onbekend of het binnen de kom is: de laagste waarde.
        XCTAssertEqual(VehicleRules.speedLimitKmh(for: .moped, surface: .sharedMopedPath, postedLimitKmh: nil, isBuiltUpArea: nil), 30)
        // Een 30-zone geldt ook voor de bromfiets.
        XCTAssertEqual(VehicleRules.speedLimitKmh(for: .moped, surface: .carriageway, postedLimitKmh: 30, isBuiltUpArea: true), 30)
    }

    func testSpeedPedelecFollowsMopedRules() {
        for surface in PathSurface.allCases {
            for builtUp in [true, false] {
                XCTAssertEqual(
                    VehicleRules.speedLimitKmh(for: .speedPedelec, surface: surface, postedLimitKmh: 50, isBuiltUpArea: builtUp),
                    VehicleRules.speedLimitKmh(for: .moped, surface: surface, postedLimitKmh: 50, isBuiltUpArea: builtUp)
                )
            }
        }
    }

    func testOtherVehicleLimits() {
        XCTAssertEqual(VehicleRules.speedLimitKmh(for: .mofa, surface: .cyclePath, postedLimitKmh: nil, isBuiltUpArea: true), 25)
        XCTAssertEqual(VehicleRules.speedLimitKmh(for: .mofa, surface: .carriageway, postedLimitKmh: 15, isBuiltUpArea: true), 15)
        XCTAssertEqual(VehicleRules.speedLimitKmh(for: .microcar, surface: .carriageway, postedLimitKmh: 80, isBuiltUpArea: false), 45)
        XCTAssertEqual(VehicleRules.speedLimitKmh(for: .microcar, surface: .carriageway, postedLimitKmh: 30, isBuiltUpArea: true), 30)
        XCTAssertNil(VehicleRules.speedLimitKmh(for: .bicycle, surface: .cyclePath, postedLimitKmh: 30, isBuiltUpArea: true))
        XCTAssertNil(VehicleRules.speedLimitKmh(for: .car, surface: .carriageway, postedLimitKmh: 50, isBuiltUpArea: true))
    }

    // MARK: Overzicht van padsoorten

    func testSurfaceSummaryForMoped() {
        let summary = RouteSurfaceSummary.build(mode: .moped, edges: [
            RouteEdge(use: "road", lengthMeters: 400, postedLimitKmh: 30),
            RouteEdge(use: "road", lengthMeters: 100, postedLimitKmh: 30),
            RouteEdge(use: "cycleway", lengthMeters: 500, postedLimitKmh: nil),   // nog binnen de kom
            RouteEdge(use: "road", lengthMeters: 1000, postedLimitKmh: 80),
            RouteEdge(use: "cycleway", lengthMeters: 2000, postedLimitKmh: nil),  // buiten de kom
        ])
        XCTAssertEqual(summary.totalMeters, 4000, accuracy: 0.001)
        XCTAssertEqual(summary.segments.count, 4)
        XCTAssertEqual(summary.segments.map(\.surface), [.carriageway, .sharedMopedPath, .carriageway, .sharedMopedPath])
        XCTAssertEqual(summary.segments.map(\.speedLimitKmh), [30, 30, 45, 40])
        XCTAssertEqual(summary.meters(on: .sharedMopedPath), 2500, accuracy: 0.001)
        XCTAssertEqual(summary.meters(on: .carriageway), 1500, accuracy: 0.001)

        let shares = Dictionary(uniqueKeysWithValues: summary.shares.map { ($0.surface, $0.share) })
        XCTAssertEqual(shares[.sharedMopedPath] ?? 0, 0.625, accuracy: 0.0001)
        XCTAssertEqual(shares[.carriageway] ?? 0, 0.375, accuracy: 0.0001)
        XCTAssertNil(shares[.cyclePath])
    }

    func testSegmentLookupByDistance() {
        let summary = RouteSurfaceSummary.build(mode: .moped, edges: [
            RouteEdge(use: "road", lengthMeters: 500, postedLimitKmh: 50),
            RouteEdge(use: "cycleway", lengthMeters: 500, postedLimitKmh: nil),
        ])
        XCTAssertEqual(summary.segment(atMeters: 0)?.surface, .carriageway)
        XCTAssertEqual(summary.segment(atMeters: 499)?.surface, .carriageway)
        XCTAssertEqual(summary.segment(atMeters: 500)?.surface, .sharedMopedPath)
        XCTAssertEqual(summary.segment(atMeters: 5000)?.surface, .sharedMopedPath)
        XCTAssertNil(RouteSurfaceSummary(segments: []).segment(atMeters: 10))
    }

    func testPathBeforeFirstKnownRoadUsesTheFirstLimitAhead() {
        // De rit begint op een pad; de eerste rijbaan verderop is 80: dus buiten de kom.
        let summary = RouteSurfaceSummary.build(mode: .moped, edges: [
            RouteEdge(use: "cycleway", lengthMeters: 300, postedLimitKmh: nil),
            RouteEdge(use: "road", lengthMeters: 300, postedLimitKmh: 80),
        ])
        XCTAssertEqual(summary.segments.first?.speedLimitKmh, 40)
    }

    func testBicycleRouteHasNoSpeedLimits() {
        let summary = RouteSurfaceSummary.build(mode: .bicycle, edges: [
            RouteEdge(use: "cycleway", lengthMeters: 700, postedLimitKmh: nil),
            RouteEdge(use: "road", lengthMeters: 300, postedLimitKmh: 30),
            RouteEdge(use: "path", lengthMeters: 0, postedLimitKmh: nil),
        ])
        XCTAssertEqual(summary.segments.map(\.surface), [.cyclePath, .carriageway])
        XCTAssertTrue(summary.segments.allSatisfy { $0.speedLimitKmh == nil })
    }
}
