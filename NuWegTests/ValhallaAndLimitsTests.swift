import XCTest

#if canImport(NuWeg)
@testable import NuWeg
#else
@testable import NuWegCore
#endif

final class ValhallaTests: XCTestCase {
    private let home = GeoPoint(latitude: 52.0907, longitude: 5.1214)
    private let work = GeoPoint(latitude: 52.1561, longitude: 5.3878)

    private func object(_ value: JSONValue) -> [String: JSONValue] {
        if case let .object(dictionary) = value { return dictionary }
        XCTFail("geen object")
        return [:]
    }

    func testRouteRequestBody() throws {
        let profile = try XCTUnwrap(VehicleRules.routingProfile(for: .moped, speedKmh: 45))
        let body = object(ValhallaAPI.routeRequestBody(from: home, to: work, profile: profile, language: "nl-NL"))

        XCTAssertEqual(body["costing"], "motor_scooter")
        XCTAssertEqual(body["format"], "osrm")
        XCTAssertEqual(body["language"], "nl-NL")
        XCTAssertEqual(body["banner_instructions"], true)
        XCTAssertEqual(body["voice_instructions"], true)
        XCTAssertNil(body["exclude_locations"])

        guard case let .array(locations)? = body["locations"] else { return XCTFail("geen locaties") }
        XCTAssertEqual(locations.count, 2)
        XCTAssertEqual(object(locations[0])["lat"], .number(52.0907))
        XCTAssertEqual(object(locations[1])["lon"], .number(5.3878))
        XCTAssertNil(object(locations[0])["heading"])

        let options = object(object(body["costing_options"] ?? .null)["motor_scooter"] ?? .null)
        XCTAssertEqual(options["top_speed"], .number(45))
    }

    func testAvoidedPlacesAndHeadingAreIncluded() {
        let profile = RoutingProfile(costing: "bicycle")
        let avoid = GeoPoint(latitude: 52.1, longitude: 5.2)
        let body = object(ValhallaAPI.routeRequestBody(
            from: home, to: work, profile: profile, language: "en-US", avoid: [avoid], headingDegrees: 270
        ))
        guard case let .array(excluded)? = body["exclude_locations"] else { return XCTFail("geen uitsluitingen") }
        XCTAssertEqual(excluded, [["lat": 52.1, "lon": 5.2]])
        guard case let .array(locations)? = body["locations"] else { return XCTFail("geen locaties") }
        XCTAssertEqual(object(locations[0])["heading"], .number(270))
        // Zonder opties geen lege costing_options.
        XCTAssertNil(body["costing_options"])
    }

    func testRequestBodyEncodesToValidJSON() throws {
        let profile = try XCTUnwrap(VehicleRules.routingProfile(for: .microcar, speedKmh: nil))
        let data = try JSONEncoder().encode(ValhallaAPI.routeRequestBody(from: home, to: work, profile: profile, language: "nl-NL"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["costing"] as? String, "auto")
        let options = (json["costing_options"] as? [String: Any])?["auto"] as? [String: Any]
        XCTAssertEqual(options?["exclude_highways"] as? Bool, true)
        XCTAssertEqual(options?["top_speed"] as? Int, 45)
        // Hele getallen gaan als integer over de lijn.
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("45.0"))
        // En het komt er ongewijzigd weer uit.
        XCTAssertEqual(
            try JSONDecoder().decode(JSONValue.self, from: data),
            ValhallaAPI.routeRequestBody(from: home, to: work, profile: profile, language: "nl-NL")
        )
    }

    func testParseRouteSummary() throws {
        let json = #"{"code":"Ok","routes":[{"distance":6123.4,"duration":1080.0,"geometry":"abc","legs":[]}],"waypoints":[]}"#
        let summary = try ValhallaAPI.parseRouteSummary(Data(json.utf8))
        XCTAssertEqual(summary.durationSeconds, 1080)
        XCTAssertEqual(summary.distanceMeters, 6123.4)
        XCTAssertEqual(summary.geometry, "abc")
    }

    func testParseRouteSummaryErrors() {
        XCTAssertThrowsError(try ValhallaAPI.parseRouteSummary(Data(#"{"code":"NoRoute","routes":[]}"#.utf8))) { error in
            XCTAssertEqual(error as? ValhallaAPI.ParseError, .noRoute)
        }
        XCTAssertThrowsError(try ValhallaAPI.parseRouteSummary(Data(#"{"code":"NoRoute","message":"No path could be found"}"#.utf8))) { error in
            XCTAssertEqual(error as? ValhallaAPI.ParseError, .service("No path could be found"))
        }
        XCTAssertThrowsError(try ValhallaAPI.parseRouteSummary(Data("geen json".utf8)))
    }

    func testParseEdgesConvertsKilometersToMeters() throws {
        let json = #"{"edges":[{"use":"cycleway","length":0.25},{"use":"road","length":1.5,"speed_limit":50},{"length":0.1,"speed_limit":0}]}"#
        let edges = try ValhallaAPI.parseEdges(Data(json.utf8))
        XCTAssertEqual(edges, [
            RouteEdge(use: "cycleway", lengthMeters: 250, postedLimitKmh: nil),
            RouteEdge(use: "road", lengthMeters: 1500, postedLimitKmh: 50),
            RouteEdge(use: "road", lengthMeters: 100, postedLimitKmh: nil),
        ])
        XCTAssertThrowsError(try ValhallaAPI.parseEdges(Data(#"{"edges":[]}"#.utf8)))
    }

    func testPolylineRoundTrip() {
        let points = [home, work, GeoPoint(latitude: -33.865143, longitude: 151.2099)]
        let decoded = Polyline.decode(Polyline.encode(points))
        XCTAssertEqual(decoded.count, 3)
        for (expected, actual) in zip(points, decoded) {
            XCTAssertEqual(actual.latitude, expected.latitude, accuracy: 0.000001)
            XCTAssertEqual(actual.longitude, expected.longitude, accuracy: 0.000001)
        }
    }

    func testPolylineDecodesKnownExample() {
        // Het voorbeeld uit de documentatie van het formaat (precisie 5).
        let points = Polyline.decode("_p~iF~ps|U_ulLnnqC_mqNvxq`@", precision: 5)
        XCTAssertEqual(points.count, 3)
        XCTAssertEqual(points[0].latitude, 38.5, accuracy: 0.00001)
        XCTAssertEqual(points[0].longitude, -120.2, accuracy: 0.00001)
        XCTAssertEqual(points[2].latitude, 43.252, accuracy: 0.00001)
        XCTAssertEqual(points[2].longitude, -126.453, accuracy: 0.00001)
        XCTAssertEqual(Polyline.encode(points, precision: 5), "_p~iF~ps|U_ulLnnqC_mqNvxq`@")
    }
}

final class LimitsTests: XCTestCase {
    private let calendar = TestDates.calendar

    func testFreeTierLimits() {
        XCTAssertTrue(FreeTier.canAddFavorite(currentCount: 2, isPremium: false))
        XCTAssertFalse(FreeTier.canAddFavorite(currentCount: 3, isPremium: false))
        XCTAssertTrue(FreeTier.canAddFavorite(currentCount: 30, isPremium: true))
        XCTAssertTrue(FreeTier.canAddRecurringTrip(currentCount: 0, isPremium: false))
        XCTAssertFalse(FreeTier.canAddRecurringTrip(currentCount: 1, isPremium: false))
        XCTAssertTrue(FreeTier.canAddRecurringTrip(currentCount: 9, isPremium: true))
    }

    func testFreeUsersGetThreeNavigatedTripsPerDay() {
        var counter = DailyNavigationCounter()
        let now = TestDates.date(8, 0)
        let config = RemoteConfig.fallback
        XCTAssertEqual(NavigationAllowance.evaluate(config: config, counter: counter, isPremium: false, now: now, calendar: calendar), .allowed(remaining: 3))
        for _ in 0..<3 {
            counter.registerNavigation(now: now, calendar: calendar)
        }
        XCTAssertEqual(NavigationAllowance.evaluate(config: config, counter: counter, isPremium: false, now: now, calendar: calendar), .dailyLimitReached(limit: 3))
        // Premium navigeert onbeperkt.
        XCTAssertEqual(NavigationAllowance.evaluate(config: config, counter: counter, isPremium: true, now: now, calendar: calendar), .allowed(remaining: nil))
    }

    func testCounterResetsTheNextDay() {
        var counter = DailyNavigationCounter()
        let monday = TestDates.date(23, 50)
        for _ in 0..<3 {
            counter.registerNavigation(now: monday, calendar: calendar)
        }
        let tuesday = TestDates.date(2026, 12, 15, 0, 5)
        XCTAssertEqual(counter.usedToday(now: tuesday, calendar: calendar), 0)
        XCTAssertEqual(
            NavigationAllowance.evaluate(config: .fallback, counter: counter, isPremium: false, now: tuesday, calendar: calendar),
            .allowed(remaining: 3)
        )
        counter.registerNavigation(now: tuesday, calendar: calendar)
        XCTAssertEqual(counter.usedToday(now: tuesday, calendar: calendar), 1)
    }

    func testRemoteConfigCanChangeLimitAndDisableNavigation() throws {
        let json = #"{"navigationEnabled":false,"freeNavigationsPerDay":1,"messageNL":"Even niet"}"#
        let config = try JSONDecoder().decode(RemoteConfig.self, from: Data(json.utf8))
        XCTAssertFalse(config.navigationEnabled)
        XCTAssertEqual(config.freeNavigationsPerDay, 1)
        XCTAssertEqual(config.messageNL, "Even niet")
        // Ontbrekende velden vallen terug op de ingebouwde waarden.
        XCTAssertEqual(config.maxReroutesPerTrip, RemoteConfig.fallback.maxReroutesPerTrip)
        XCTAssertFalse(config.prefetchTiles)
        XCTAssertEqual(
            NavigationAllowance.evaluate(config: config, counter: DailyNavigationCounter(), isPremium: true, now: TestDates.date(8, 0), calendar: calendar),
            .disabledRemotely
        )
    }

    func testEmptyRemoteConfigEqualsFallback() throws {
        XCTAssertEqual(try JSONDecoder().decode(RemoteConfig.self, from: Data("{}".utf8)), .fallback)
    }

    func testPremiumCapActsAsABrakeWhenSet() throws {
        let config = try JSONDecoder().decode(RemoteConfig.self, from: Data(#"{"premiumNavigationsPerDay":2}"#.utf8))
        var counter = DailyNavigationCounter()
        let now = TestDates.date(8, 0)
        counter.registerNavigation(now: now, calendar: calendar)
        counter.registerNavigation(now: now, calendar: calendar)
        XCTAssertEqual(NavigationAllowance.evaluate(config: config, counter: counter, isPremium: true, now: now, calendar: calendar), .dailyLimitReached(limit: 2))
    }

    func testMicrocarProfileFromRemoteConfig() throws {
        let json = #"{"microcarCosting":"auto","microcarOptions":{"use_highways":0,"top_speed":45}}"#
        let config = try JSONDecoder().decode(RemoteConfig.self, from: Data(json.utf8))
        XCTAssertEqual(config.microcarProfile, RoutingProfile(costing: "auto", options: ["use_highways": 0, "top_speed": 45]))
        XCTAssertNil(RemoteConfig.fallback.microcarProfile)
    }

    func testEstimateCacheKeyGroupsNearbyPointsAndQuarterHours() {
        let origin = GeoPoint(latitude: 52.09071, longitude: 5.12141)
        let nearby = GeoPoint(latitude: 52.09073, longitude: 5.12143)
        let destination = GeoPoint(latitude: 52.1561, longitude: 5.3878)
        let first = EstimateCacheKey(mode: .car, origin: origin, destination: destination, departure: TestDates.date(8, 31), speedKmh: nil)
        let same = EstimateCacheKey(mode: .car, origin: nearby, destination: destination, departure: TestDates.date(8, 44), speedKmh: nil)
        let later = EstimateCacheKey(mode: .car, origin: origin, destination: destination, departure: TestDates.date(8, 46), speedKmh: nil)
        let otherMode = EstimateCacheKey(mode: .bicycle, origin: origin, destination: destination, departure: TestDates.date(8, 31), speedKmh: nil)
        XCTAssertEqual(first, same)
        XCTAssertNotEqual(first, later)
        XCTAssertNotEqual(first, otherMode)
        XCTAssertEqual(EstimateCacheKey.lifetime, 600)
    }
}
