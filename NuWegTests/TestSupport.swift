import Foundation
import XCTest

#if canImport(NuWeg)
@testable import NuWeg
#else
@testable import NuWegCore
#endif

enum TestDates {
    static var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        calendar.locale = Locale(identifier: "nl_NL")
        return calendar
    }()

    /// Een moment in Amsterdamse tijd. 14 december 2026 is een maandag.
    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static func date(_ hour: Int, _ minute: Int = 0) -> Date {
        date(2026, 12, 14, hour, minute)
    }

    static func clock(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour!, parts.minute!)
    }
}
