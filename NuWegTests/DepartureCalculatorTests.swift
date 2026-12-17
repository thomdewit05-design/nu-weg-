import XCTest

#if canImport(NuWeg)
@testable import NuWeg
#else
@testable import NuWegCore
#endif

final class DepartureCalculatorTests: XCTestCase {
    /// Het rekenvoorbeeld uit het bouwplan: aankomst 09:00, speling 5 min, natransport 2 min,
    /// reistijd 18 min met 10% tegenwindtoeslag is 20 min, klaarmaaktijd 4 min.
    /// Deur uit om 08:33, klaarmaken om 08:29.
    func testWorkedBicycleExampleFromPlan() {
        let result = DepartureCalculator.calculate(DepartureInput(
            arrival: TestDates.date(9, 0),
            slackMinutes: 5,
            egressMinutes: 2,
            prepMinutes: 4,
            travelSeconds: 18 * 60,
            weatherFactor: 1.10
        ))
        XCTAssertEqual(result.adjustedTravelMinutes, 20)
        XCTAssertEqual(TestDates.clock(result.leave), "08:33")
        XCTAssertEqual(TestDates.clock(result.getReady), "08:29")
        XCTAssertEqual(result.weatherDelayMinutes, 2)
    }

    func testWithoutAnyExtrasLeaveIsArrivalMinusTravel() {
        let result = DepartureCalculator.calculate(DepartureInput(
            arrival: TestDates.date(9, 0), slackMinutes: 0, egressMinutes: 0, prepMinutes: 0, travelSeconds: 600
        ))
        XCTAssertEqual(TestDates.clock(result.leave), "08:50")
        XCTAssertEqual(result.getReady, result.leave)
        XCTAssertEqual(result.weatherDelayMinutes, 0)
    }

    func testSlackMovesDepartureEarlier() {
        func leave(slack: Int) -> Date {
            DepartureCalculator.calculate(DepartureInput(
                arrival: TestDates.date(9, 0), slackMinutes: slack, egressMinutes: 0, prepMinutes: 0, travelSeconds: 600
            )).leave
        }
        XCTAssertEqual(leave(slack: 0).timeIntervalSince(leave(slack: 5)), 300)
        XCTAssertEqual(leave(slack: 0).timeIntervalSince(leave(slack: 10)), 600)
    }

    func testEgressAndPrepAreSeparate() {
        let result = DepartureCalculator.calculate(DepartureInput(
            arrival: TestDates.date(9, 0), slackMinutes: 0, egressMinutes: 6, prepMinutes: 3, travelSeconds: 900
        ))
        // 15 min rijden + 6 min parkeren en lopen.
        XCTAssertEqual(TestDates.clock(result.leave), "08:39")
        XCTAssertEqual(TestDates.clock(result.getReady), "08:36")
    }

    func testTravelTimeRoundsUpToWholeMinutes() {
        XCTAssertEqual(DepartureCalculator.wholeMinutesRoundedUp(1080), 18)
        XCTAssertEqual(DepartureCalculator.wholeMinutesRoundedUp(1081), 19)
        XCTAssertEqual(DepartureCalculator.wholeMinutesRoundedUp(0), 0)
        // 18 min × 1,1 mag door afronding niet op 21 uitkomen.
        XCTAssertEqual(DepartureCalculator.wholeMinutesRoundedUp(18 * 60 * 1.1), 20)
    }

    func testPaceFactorScalesTravelTime() {
        func minutes(pace: Double) -> Int {
            DepartureCalculator.calculate(DepartureInput(
                arrival: TestDates.date(9, 0), slackMinutes: 0, egressMinutes: 0, prepMinutes: 0,
                travelSeconds: 1200, paceFactor: pace
            )).adjustedTravelMinutes
        }
        XCTAssertEqual(minutes(pace: 1.0), 20)
        XCTAssertEqual(minutes(pace: 1.2), 24)
        XCTAssertEqual(minutes(pace: 0.8), 16)
    }

    func testPaceFactorIsClampedBetween07And14() {
        func minutes(pace: Double) -> Int {
            DepartureCalculator.calculate(DepartureInput(
                arrival: TestDates.date(9, 0), slackMinutes: 0, egressMinutes: 0, prepMinutes: 0,
                travelSeconds: 1200, paceFactor: pace
            )).adjustedTravelMinutes
        }
        XCTAssertEqual(minutes(pace: 0.2), 14)
        XCTAssertEqual(minutes(pace: 3.0), 28)
    }

    func testWeatherAndPaceMultiply() {
        let result = DepartureCalculator.calculate(DepartureInput(
            arrival: TestDates.date(9, 0), slackMinutes: 0, egressMinutes: 0, prepMinutes: 0,
            travelSeconds: 1200, weatherFactor: 1.25, paceFactor: 1.2
        ))
        // 20 × 1,25 × 1,2 = 30 min; zonder weer 24 min.
        XCTAssertEqual(result.adjustedTravelMinutes, 30)
        XCTAssertEqual(result.weatherDelayMinutes, 6)
    }

    func testFrostAddsPrepTimeButNotTravelTime() {
        let base = DepartureInput(
            arrival: TestDates.date(9, 0), slackMinutes: 0, egressMinutes: 6, prepMinutes: 3, travelSeconds: 900
        )
        var frost = base
        frost.extraPrepMinutes = 4
        let normal = DepartureCalculator.calculate(base)
        let cold = DepartureCalculator.calculate(frost)
        XCTAssertEqual(cold.leave, normal.leave)
        XCTAssertEqual(normal.getReady.timeIntervalSince(cold.getReady), 240)
    }

    func testCarGetsTenPercentMarginWhenEstimateIsOlderThanTwoHours() {
        XCTAssertEqual(DepartureCalculator.trafficMargin(mode: .car, estimateAge: 2 * 3600 + 1), 1.10)
        XCTAssertEqual(DepartureCalculator.trafficMargin(mode: .car, estimateAge: 2 * 3600), 1.0)
        XCTAssertEqual(DepartureCalculator.trafficMargin(mode: .car, estimateAge: 60), 1.0)
        XCTAssertEqual(DepartureCalculator.trafficMargin(mode: .bicycle, estimateAge: 10 * 3600), 1.0)

        let stale = DepartureCalculator.calculate(DepartureInput(
            arrival: TestDates.date(9, 0), slackMinutes: 0, egressMinutes: 0, prepMinutes: 0,
            travelSeconds: 1200, trafficMargin: 1.10
        ))
        XCTAssertEqual(stale.adjustedTravelMinutes, 22)
        XCTAssertEqual(stale.weatherDelayMinutes, 0)
    }

    func testNegativeInputsAreTreatedAsZero() {
        let result = DepartureCalculator.calculate(DepartureInput(
            arrival: TestDates.date(9, 0), slackMinutes: -5, egressMinutes: -2, prepMinutes: -4,
            travelSeconds: -100, weatherFactor: 0.5
        ))
        XCTAssertEqual(result.leave, TestDates.date(9, 0))
        XCTAssertEqual(result.getReady, TestDates.date(9, 0))
    }

    func testDefaultMinutesPerModeMatchPlan() {
        // Natransport: lopen 0, tweewielers 2, brommobiel 4, auto 6.
        XCTAssertEqual(TransportMode.walking.defaultEgressMinutes, 0)
        XCTAssertEqual(TransportMode.car.defaultEgressMinutes, 6)
        XCTAssertEqual(TransportMode.microcar.defaultEgressMinutes, 4)
        // Klaarmaaktijd: lopen 2, tweewielers 4, brommobiel 3, auto 3.
        XCTAssertEqual(TransportMode.walking.defaultPrepMinutes, 2)
        XCTAssertEqual(TransportMode.car.defaultPrepMinutes, 3)
        XCTAssertEqual(TransportMode.microcar.defaultPrepMinutes, 3)
        for mode in TransportMode.allCases where mode.isTwoWheeler {
            XCTAssertEqual(mode.defaultEgressMinutes, 2, "\(mode)")
            XCTAssertEqual(mode.defaultPrepMinutes, 4, "\(mode)")
        }
        XCTAssertEqual(Set(TransportMode.displayOrder), Set(TransportMode.allCases))
    }
}
