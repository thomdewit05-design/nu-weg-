import XCTest

#if canImport(NuWeg)
@testable import NuWeg
#else
@testable import NuWegCore
#endif

final class WeatherFactorTests: XCTestCase {
    private func conditions(wind: Double = 0, from: Double = 0, rain: Bool = false, temperature: Double = 12) -> WeatherConditions {
        WeatherConditions(windSpeedKmh: wind, windFromDegrees: from, isRaining: rain, temperatureCelsius: temperature)
    }

    // MARK: Tegenwind

    func testHeadwindIsFullWhenRidingStraightIntoTheWind() {
        // Je rijdt naar het noorden en de wind komt uit het noorden.
        XCTAssertEqual(WeatherFactor.headwindKmh(windSpeedKmh: 20, windFromDegrees: 0, bearingDegrees: 0), 20, accuracy: 0.001)
    }

    func testTailwindAndCrosswindGiveNoHeadwind() {
        XCTAssertEqual(WeatherFactor.headwindKmh(windSpeedKmh: 30, windFromDegrees: 180, bearingDegrees: 0), 0, accuracy: 0.001)
        XCTAssertEqual(WeatherFactor.headwindKmh(windSpeedKmh: 30, windFromDegrees: 90, bearingDegrees: 0), 0, accuracy: 0.001)
    }

    func testHeadwindIsTheComponentAgainstTheStraightLine() {
        // 60 graden schuin van voren: de helft.
        XCTAssertEqual(WeatherFactor.headwindKmh(windSpeedKmh: 30, windFromDegrees: 60, bearingDegrees: 0), 15, accuracy: 0.001)
        // Over de 0/360-grens heen.
        XCTAssertEqual(WeatherFactor.headwindKmh(windSpeedKmh: 30, windFromDegrees: 350, bearingDegrees: 10), 30 * cos(20 * Double.pi / 180), accuracy: 0.001)
    }

    func testBicycleGetsOnePercentPerKmhAboveTen() {
        let impact = WeatherFactor.impact(mode: .bicycle, conditions: conditions(wind: 20), bearingDegrees: 0, hasGarage: false)
        XCTAssertEqual(impact.factor, 1.10, accuracy: 0.0001)
        XCTAssertTrue(impact.hasHeadwind)
    }

    func testNoSurchargeUpToTenKmhHeadwind() {
        let impact = WeatherFactor.impact(mode: .bicycle, conditions: conditions(wind: 10), bearingDegrees: 0, hasGarage: false)
        XCTAssertEqual(impact.factor, 1.0, accuracy: 0.0001)
        XCTAssertFalse(impact.hasHeadwind)
        XCTAssertTrue(impact.isNeutral)
    }

    func testHeadwindSurchargeIsCappedAtTwentyFivePercent() {
        let impact = WeatherFactor.impact(mode: .bicycle, conditions: conditions(wind: 80), bearingDegrees: 0, hasGarage: false)
        XCTAssertEqual(impact.factor, 1.25, accuracy: 0.0001)
    }

    func testEBikeCountsHalf() {
        let moderate = WeatherFactor.impact(mode: .eBike, conditions: conditions(wind: 20), bearingDegrees: 0, hasGarage: false)
        XCTAssertEqual(moderate.factor, 1.05, accuracy: 0.0001)
        let storm = WeatherFactor.impact(mode: .eBike, conditions: conditions(wind: 80), bearingDegrees: 0, hasGarage: false)
        XCTAssertEqual(storm.factor, 1.125, accuracy: 0.0001)
    }

    func testWindDoesNotAffectOtherModes() {
        for mode in [TransportMode.walking, .speedPedelec, .mofa, .moped, .microcar, .car] {
            let impact = WeatherFactor.impact(mode: mode, conditions: conditions(wind: 60), bearingDegrees: 0, hasGarage: false)
            XCTAssertEqual(impact.factor, 1.0, accuracy: 0.0001, "\(mode)")
            XCTAssertFalse(impact.hasHeadwind, "\(mode)")
        }
    }

    // MARK: Regen

    func testRainAddsFivePercentForAllTwoWheelers() {
        for mode in TransportMode.allCases {
            let impact = WeatherFactor.impact(mode: mode, conditions: conditions(rain: true), bearingDegrees: 0, hasGarage: false)
            if mode.isTwoWheeler {
                XCTAssertEqual(impact.factor, 1.05, accuracy: 0.0001, "\(mode)")
                XCTAssertTrue(impact.hasRain, "\(mode)")
            } else {
                XCTAssertEqual(impact.factor, 1.0, accuracy: 0.0001, "\(mode)")
                XCTAssertFalse(impact.hasRain, "\(mode)")
            }
        }
    }

    func testWindAndRainAddUp() {
        let impact = WeatherFactor.impact(mode: .bicycle, conditions: conditions(wind: 20, rain: true), bearingDegrees: 0, hasGarage: false)
        XCTAssertEqual(impact.factor, 1.15, accuracy: 0.0001)
    }

    // MARK: Vorst

    func testFrostAddsFourPrepMinutesForCarWithoutGarage() {
        let atZero = WeatherFactor.impact(mode: .car, conditions: conditions(temperature: 0), bearingDegrees: 0, hasGarage: false)
        XCTAssertEqual(atZero.extraPrepMinutes, 4)
        XCTAssertTrue(atZero.hasFrost)
        XCTAssertEqual(atZero.factor, 1.0, accuracy: 0.0001)

        let freezing = WeatherFactor.impact(mode: .car, conditions: conditions(temperature: -6), bearingDegrees: 0, hasGarage: false)
        XCTAssertEqual(freezing.extraPrepMinutes, 4)
    }

    func testNoFrostMinutesWithGarageOrAboveZero() {
        let garage = WeatherFactor.impact(mode: .car, conditions: conditions(temperature: -5), bearingDegrees: 0, hasGarage: true)
        XCTAssertEqual(garage.extraPrepMinutes, 0)
        XCTAssertFalse(garage.hasFrost)

        let mild = WeatherFactor.impact(mode: .car, conditions: conditions(temperature: 0.5), bearingDegrees: 0, hasGarage: false)
        XCTAssertEqual(mild.extraPrepMinutes, 0)
    }

    func testFrostOnlyAppliesToTheCar() {
        for mode in TransportMode.allCases where mode != .car {
            let impact = WeatherFactor.impact(mode: mode, conditions: conditions(temperature: -5), bearingDegrees: 0, hasGarage: false)
            XCTAssertEqual(impact.extraPrepMinutes, 0, "\(mode)")
        }
    }

    func testWithoutWeatherDataNothingChanges() {
        for mode in TransportMode.allCases {
            XCTAssertEqual(WeatherFactor.impact(mode: mode, conditions: nil, bearingDegrees: 0, hasGarage: false), .none)
        }
    }

    // MARK: Koers

    func testBearingBetweenDutchCities() {
        let utrecht = GeoPoint(latitude: 52.0907, longitude: 5.1214)
        let amsterdam = GeoPoint(latitude: 52.3676, longitude: 4.9041)
        // Amsterdam ligt ten noordnoordwesten van Utrecht.
        let bearing = Geo.bearingDegrees(from: utrecht, to: amsterdam)
        XCTAssertEqual(bearing, 334, accuracy: 3)
        XCTAssertEqual(Geo.distanceMeters(from: utrecht, to: amsterdam), 34_200, accuracy: 800)
    }

    func testBearingCardinalDirections() {
        let origin = GeoPoint(latitude: 52, longitude: 5)
        XCTAssertEqual(Geo.bearingDegrees(from: origin, to: GeoPoint(latitude: 53, longitude: 5)), 0, accuracy: 0.01)
        XCTAssertEqual(Geo.bearingDegrees(from: origin, to: GeoPoint(latitude: 51, longitude: 5)), 180, accuracy: 0.01)
        XCTAssertEqual(Geo.bearingDegrees(from: origin, to: GeoPoint(latitude: 52, longitude: 6)), 90, accuracy: 1)
        XCTAssertEqual(Geo.bearingDegrees(from: origin, to: GeoPoint(latitude: 52, longitude: 4)), 270, accuracy: 1)
    }
}
