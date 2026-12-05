import Foundation

/// The stays of one place, as its screen lists them.
enum PlaceVisits {
    struct Year: Identifiable {
        let id: String
        let title: String
        var visits: [Visit]
    }

    /// Live ones only: this can be drawn between a delete and its save.
    static func newestFirst(of place: Place) -> [Visit] {
        place.visits.filter(\.isLive).sorted { $0.arrivalDate > $1.arrivalDate }
    }

    /// When a stay was: its day, then its two times. A stay of another year
    /// names the year, one that ends on another day names both days, and
    /// one still open says since when.
    static func whenText(
        for visit: Visit,
        now: Date = Date(),
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        bundle: Bundle = .main
    ) -> String {
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        let arrival = visit.arrivalDate
        let isThisYear = calendar.isDate(arrival, equalTo: now, toGranularity: .year)
        let day = isThisYear
            ? DateText.shortWeekdayAndDay(arrival, locale: locale, timeZone: timeZone)
            : DateText.dayMonthYear(arrival, locale: locale, timeZone: timeZone)

        guard let departure = visit.departureDate, departure > arrival else {
            let time = DateText.time(arrival, locale: locale, timeZone: timeZone)
            // One the tracker lost is not "since" days ago.
            let isStillOpen = visit.departureDate == nil
                && now.timeIntervalSince(arrival) < Visit.openStayMaximumAge
            return day + " · " + (isStillOpen ? String(localized: "since \(time)", bundle: bundle) : time)
        }
        guard calendar.isDate(arrival, inSameDayAs: departure) else {
            return DateText.dayAndTimeRange(arrival, departure, withYear: !isThisYear, locale: locale, timeZone: timeZone)
        }
        return day + " · " + DateText.timeRange(arrival, departure, locale: locale, timeZone: timeZone)
    }

    /// In the order given. An era is part of what a year is: in some
    /// calendars the numbers start again.
    static func byYear(_ visits: [Visit], calendar: Calendar = .current, locale: Locale = .current) -> [Year] {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).year()
        var years: [Year] = []
        var indexOfYear: [String: Int] = [:]
        for visit in visits {
            let parts = calendar.dateComponents([.era, .year], from: visit.arrivalDate)
            let id = "\(parts.era ?? 0)-\(parts.year ?? 0)"
            if let index = indexOfYear[id] {
                years[index].visits.append(visit)
            } else {
                indexOfYear[id] = years.count
                years.append(Year(id: id, title: visit.arrivalDate.formatted(style), visits: [visit]))
            }
        }
        return years
    }
}
