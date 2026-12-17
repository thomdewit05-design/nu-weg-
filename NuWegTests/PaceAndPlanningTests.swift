import XCTest

#if canImport(NuWeg)
@testable import NuWeg
#else
@testable import NuWegCore
#endif

final class PaceMathTests: XCTestCase {
    func testNewFactorIsEightyPercentOldPlusTwentyPercentMeasured() {
        // Voorspeld 20 min, gereden 24 min: verhouding 1,2. 0,8 × 1,0 + 0,2 × 1,2 = 1,04.
        XCTAssertEqual(PaceMath.updatedFactor(current: 1.0, predictedSeconds: 1200, actualSeconds: 1440), 1.04, accuracy: 0.0001)
        // Sneller dan voorspeld: 0,8 × 1,04 + 0,2 × 0,9 = 1,012.
        XCTAssertEqual(PaceMath.updatedFactor(current: 1.04, predictedSeconds: 1200, actualSeconds: 1080), 1.012, accuracy: 0.0001)
    }

    func testFactorStaysBetween07And14() {
        var factor = 1.0
        for _ in 0..<40 {
            factor = PaceMath.updatedFactor(current: factor, predictedSeconds: 600, actualSeconds: 1700)
        }
        XCTAssertEqual(factor, 1.4, accuracy: 0.0001)
        for _ in 0..<60 {
            factor = PaceMath.updatedFactor(current: factor, predictedSeconds: 1200, actualSeconds: 300)
        }
        XCTAssertEqual(factor, 0.7, accuracy: 0.0001)
    }

    func testUnusableMeasurementsAreIgnored() {
        // Te kort (per ongeluk getikt), geen voorspelling, of een tussenstop van uren.
        XCTAssertEqual(PaceMath.updatedFactor(current: 1.1, predictedSeconds: 1200, actualSeconds: 30), 1.1)
        XCTAssertEqual(PaceMath.updatedFactor(current: 1.1, predictedSeconds: 0, actualSeconds: 900), 1.1)
        XCTAssertEqual(PaceMath.updatedFactor(current: 1.1, predictedSeconds: 600, actualSeconds: 4000), 1.1)
    }
}

final class RecurrenceTests: XCTestCase {
    private let calendar = TestDates.calendar

    func testOneTimeTripInTheFuture() {
        let arrival = TestDates.date(9, 0)
        XCTAssertEqual(Recurrence.nextArrival(anchor: arrival, weekdays: [], after: TestDates.date(8, 0), calendar: calendar), arrival)
        XCTAssertNil(Recurrence.nextArrival(anchor: arrival, weekdays: [], after: TestDates.date(9, 1), calendar: calendar))
    }

    func testWeeklyTripPicksNextMatchingWeekday() {
        // Maandag (2) en woensdag (4) om 09:00. 14 december 2026 is een maandag.
        let anchor = TestDates.date(2026, 12, 1, 9, 0)
        let mondayMorning = Recurrence.nextArrival(anchor: anchor, weekdays: [2, 4], after: TestDates.date(7, 0), calendar: calendar)
        XCTAssertEqual(mondayMorning, TestDates.date(2026, 12, 14, 9, 0))

        let afterMonday = Recurrence.nextArrival(anchor: anchor, weekdays: [2, 4], after: TestDates.date(9, 30), calendar: calendar)
        XCTAssertEqual(afterMonday, TestDates.date(2026, 12, 16, 9, 0))

        let afterWednesday = Recurrence.nextArrival(
            anchor: anchor, weekdays: [2, 4], after: TestDates.date(2026, 12, 16, 12, 0), calendar: calendar
        )
        XCTAssertEqual(afterWednesday, TestDates.date(2026, 12, 21, 9, 0))
    }

    func testSameWeekdayLaterTodayWrapsToNextWeek() {
        let anchor = TestDates.date(2026, 12, 1, 9, 0)
        let next = Recurrence.nextArrival(anchor: anchor, weekdays: [2], after: TestDates.date(10, 0), calendar: calendar)
        XCTAssertEqual(next, TestDates.date(2026, 12, 21, 9, 0))
    }

    func testArrivalsWithinWindow() {
        let anchor = TestDates.date(2026, 12, 1, 9, 0)
        let weekdaysMondayToFriday: Set<Int> = [2, 3, 4, 5, 6]
        let arrivals = Recurrence.arrivals(
            anchor: anchor, weekdays: weekdaysMondayToFriday,
            from: TestDates.date(7, 0), until: TestDates.date(2026, 12, 16, 7, 0), calendar: calendar
        )
        XCTAssertEqual(arrivals, [TestDates.date(2026, 12, 14, 9, 0), TestDates.date(2026, 12, 15, 9, 0)])
    }

    func testRecurringTimeSurvivesDaylightSavingChange() {
        // Zomertijd begint op 28 maart 2027; 09:00 blijft 09:00 op de klok.
        let anchor = TestDates.date(2027, 3, 1, 9, 0)
        let next = Recurrence.nextArrival(
            anchor: anchor, weekdays: [2], after: TestDates.date(2027, 3, 28, 12, 0), calendar: calendar
        )
        XCTAssertEqual(next.map(TestDates.clock), "09:00")
        XCTAssertEqual(next, TestDates.date(2027, 3, 29, 9, 0))
    }
}

final class NotificationPlannerTests: XCTestCase {
    private func departure(leaveAt leave: Date, prepMinutes: Int = 4, id: UUID = UUID()) -> PlannedDeparture {
        PlannedDeparture(
            tripID: id,
            arrival: leave.addingTimeInterval(1500),
            getReady: leave.addingTimeInterval(-Double(prepMinutes) * 60),
            leave: leave
        )
    }

    func testThreeAlertsPerTrip() {
        let now = TestDates.date(7, 0)
        let alerts = NotificationPlanner.plan(departures: [departure(leaveAt: TestDates.date(8, 33))], now: now)
        XCTAssertEqual(alerts.map(\.kind), [.getReadySoon, .getReady, .leaveNow])
        XCTAssertEqual(alerts.map { TestDates.clock($0.fireDate) }, ["08:19", "08:29", "08:33"])
    }

    func testPastAlertsAreSkipped() {
        // Het is 08:25: "over 10 minuten klaarmaken" (08:19) is al voorbij.
        let alerts = NotificationPlanner.plan(departures: [departure(leaveAt: TestDates.date(8, 33))], now: TestDates.date(8, 25))
        XCTAssertEqual(alerts.map(\.kind), [.getReady, .leaveNow])
    }

    func testWithoutPrepTimeGetReadyAlertIsSkipped() {
        let alerts = NotificationPlanner.plan(
            departures: [departure(leaveAt: TestDates.date(8, 33), prepMinutes: 0)], now: TestDates.date(7, 0)
        )
        XCTAssertEqual(alerts.map(\.kind), [.getReadySoon, .leaveNow])
    }

    func testOnlyNextFortyEightHours() {
        let now = TestDates.date(7, 0)
        let alerts = NotificationPlanner.plan(departures: [
            departure(leaveAt: now.addingTimeInterval(47 * 3600)),
            departure(leaveAt: now.addingTimeInterval(49 * 3600)),
        ], now: now)
        XCTAssertEqual(alerts.count, 3)
        XCTAssertTrue(alerts.allSatisfy { $0.fireDate <= now.addingTimeInterval(48 * 3600) })
    }

    func testStaysUnderTheSixtyFourNotificationLimit() {
        let now = TestDates.date(7, 0)
        let many = (1...40).map { departure(leaveAt: now.addingTimeInterval(Double($0) * 3600)) }
        let alerts = NotificationPlanner.plan(departures: many, now: now)
        XCTAssertEqual(alerts.count, NotificationPlanner.maximumPending)
        XCTAssertLessThan(alerts.count, 64)
        // De vroegste meldingen blijven over.
        XCTAssertEqual(alerts.map(\.fireDate), alerts.map(\.fireDate).sorted())
        XCTAssertEqual(alerts.first?.fireDate, now.addingTimeInterval(3600 - 14 * 60))
    }

    func testIdentifiersAreUniquePerOccurrence() {
        let id = UUID()
        let now = TestDates.date(7, 0)
        let alerts = NotificationPlanner.plan(departures: [
            departure(leaveAt: now.addingTimeInterval(2 * 3600), id: id),
            departure(leaveAt: now.addingTimeInterval(26 * 3600), id: id),
        ], now: now)
        XCTAssertEqual(Set(alerts.map(\.identifier)).count, 6)
    }

    func testShiftOfMoreThanThreeMinutesIsReported() {
        let old = TestDates.date(8, 33)
        XCTAssertEqual(NotificationPlanner.significantShiftMinutes(oldLeave: old, newLeave: TestDates.date(8, 28)), 5)
        XCTAssertEqual(NotificationPlanner.significantShiftMinutes(oldLeave: old, newLeave: TestDates.date(8, 38)), -5)
        XCTAssertNil(NotificationPlanner.significantShiftMinutes(oldLeave: old, newLeave: TestDates.date(8, 30)))
        XCTAssertNil(NotificationPlanner.significantShiftMinutes(oldLeave: old, newLeave: old))
        XCTAssertNil(NotificationPlanner.significantShiftMinutes(oldLeave: nil, newLeave: old))
    }

    func testRefreshMomentsAreTwoHoursAndFortyFiveMinutesBeforeDeparture() {
        let moments = NotificationPlanner.refreshMoments(leave: TestDates.date(8, 33))
        XCTAssertEqual(moments.map(TestDates.clock), ["06:33", "07:48"])
    }
}
