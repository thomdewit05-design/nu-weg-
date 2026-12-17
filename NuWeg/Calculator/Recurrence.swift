import Foundation

/// Herhalende afspraken: weekdagen volgens `Calendar` (1 = zondag ... 7 = zaterdag).
public enum Recurrence {
    /// Het eerstvolgende aankomstmoment op of na `reference`.
    /// - Parameters:
    ///   - anchor: de oorspronkelijke aankomsttijd; bij herhalen telt alleen uur en minuut.
    ///   - weekdays: leeg betekent een eenmalige afspraak.
    public static func nextArrival(
        anchor: Date,
        weekdays: Set<Int>,
        after reference: Date,
        calendar: Calendar = .current
    ) -> Date? {
        guard !weekdays.isEmpty else {
            return anchor >= reference ? anchor : nil
        }
        let time = calendar.dateComponents([.hour, .minute], from: anchor)
        let startOfDay = calendar.startOfDay(for: reference)
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: startOfDay),
                  weekdays.contains(calendar.component(.weekday, from: day)),
                  let candidate = calendar.date(
                      bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day
                  )
            else { continue }
            if candidate >= reference { return candidate }
        }
        return nil
    }

    /// Alle aankomstmomenten in het venster, voor het plannen van meldingen.
    public static func arrivals(
        anchor: Date,
        weekdays: Set<Int>,
        from start: Date,
        until end: Date,
        calendar: Calendar = .current
    ) -> [Date] {
        var result: [Date] = []
        var cursor = start
        while let next = nextArrival(anchor: anchor, weekdays: weekdays, after: cursor, calendar: calendar),
              next <= end {
            result.append(next)
            if weekdays.isEmpty { break }
            cursor = next.addingTimeInterval(60)
        }
        return result
    }
}
