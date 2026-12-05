import Foundation

struct WeekStripDay: Identifiable, Equatable {
    enum Level: Equatable {
        case empty
        case few
        case many
    }

    /// The start of the day.
    let date: Date
    let stayCount: Int
    let isToday: Bool
    let isFuture: Bool

    var id: Date { date }

    var level: Level {
        if isFuture { return .empty }
        switch stayCount {
        case ...0: return .empty
        case 1...2: return .few
        default: return .many
        }
    }
}

/// The calendar week around a day, with how many stays arrived on each of
/// its days.
enum WeekStrip {
    static func days(around reference: Date, arrivals: [Date], calendar: Calendar = .current) -> [WeekStripDay] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: reference) else { return [] }
        let today = calendar.startOfDay(for: reference)

        var counts: [Date: Int] = [:]
        for arrival in arrivals {
            counts[calendar.startOfDay(for: arrival), default: 0] += 1
        }

        // By calendar days, not by 24 hours: a week with a clock change has a
        // day of 23 or 25 hours.
        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: week.start) else { return nil }
            let start = calendar.startOfDay(for: day)
            return WeekStripDay(
                date: start,
                stayCount: counts[start] ?? 0,
                isToday: start == today,
                isFuture: start > today
            )
        }
    }

    static func spokenLabel(
        for day: WeekStripDay,
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        bundle: Bundle = .main
    ) -> String {
        let date = DateText.spokenDay(day.date, locale: locale, timeZone: timeZone)
        return day.isToday ? String(localized: "Today, \(date)", bundle: bundle) : date
    }
}
