import Foundation

/// One row of a place's history, read from the stay in one place: the row
/// is handed values, and reads nothing of a stay that may be gone.
struct PlaceVisitLine: Equatable {
    let when: String
    /// The same in whole words. A voice reads the dot, and "Wed" and "Dec"
    /// as it pleases.
    let spokenWhen: String
    /// None for a stay the tracker lost: it would read "0m".
    let length: String?
    let spokenLength: String?
    /// Still growing: the row is written again by the minute.
    let isOpen: Bool
}

enum PlaceVisits {
    struct Year: Identifiable {
        let id: String
        let title: String
        var visits: [Visit]
    }

    static func newestFirst(of place: Place) -> [Visit] {
        // Each date is read from the store once. A comparison that reads
        // its two dates reads every stay's some twenty times at a place
        // with a few thousand of them.
        place.visits
            .filter(\.isLive)
            .map { (stay: $0, arrival: $0.arrivalDate) }
            .sorted { $0.arrival > $1.arrival }
            .map(\.stay)
    }

    /// Nil once the stay is deleted.
    static func line(
        for visit: Visit,
        now: Date = Date(),
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        bundle: Bundle = .main
    ) -> PlaceVisitLine? {
        guard visit.isLive else { return nil }
        let isOpen = isStillOpen(visit, now: now)
        let isLost = visit.departureDate == nil && !isOpen
        let minutes = visit.effectiveDurationMinutes(cappedAt: nil, now: now)
        return PlaceVisitLine(
            when: text(for: visit, isSpoken: false, now: now, locale: locale, timeZone: timeZone, bundle: bundle),
            spokenWhen: text(for: visit, isSpoken: true, now: now, locale: locale, timeZone: timeZone, bundle: bundle),
            length: isLost ? nil : DurationText.short(minutes: minutes, bundle: bundle),
            spokenLength: isLost ? nil : DurationText.spoken(minutes: minutes, locale: locale),
            isOpen: isOpen
        )
    }

    static func whenText(
        for visit: Visit,
        now: Date = Date(),
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        bundle: Bundle = .main
    ) -> String {
        text(for: visit, isSpoken: false, now: now, locale: locale, timeZone: timeZone, bundle: bundle)
    }

    private static func text(
        for visit: Visit,
        isSpoken: Bool,
        now: Date,
        locale: Locale,
        timeZone: TimeZone,
        bundle: Bundle
    ) -> String {
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        let arrival = visit.arrivalDate
        let isThisYear = calendar.isDate(arrival, equalTo: now, toGranularity: .year)
        let join = isSpoken ? ", " : " · "
        let day: String
        switch (isThisYear, isSpoken) {
        case (true, false): day = DateText.shortWeekdayAndDay(arrival, locale: locale, timeZone: timeZone)
        case (true, true): day = DateText.spokenDay(arrival, locale: locale, timeZone: timeZone)
        case (false, false): day = DateText.dayMonthYear(arrival, locale: locale, timeZone: timeZone)
        case (false, true): day = DateText.spokenDayMonthYear(arrival, locale: locale, timeZone: timeZone)
        }

        guard let departure = visit.departureDate, departure > arrival else {
            let time = DateText.time(arrival, locale: locale, timeZone: timeZone)
            return day + join + (isStillOpen(visit, now: now) ? String(localized: "since \(time)", bundle: bundle) : time)
        }
        guard calendar.isDate(arrival, inSameDayAs: departure) else {
            return DateText.dayAndTimeRange(
                arrival, departure,
                withYear: !isThisYear, month: isSpoken ? .wide : .abbreviated, locale: locale, timeZone: timeZone
            )
        }
        return day + join + DateText.timeRange(arrival, departure, locale: locale, timeZone: timeZone)
    }

    /// One the tracker lost is not: nobody is there "since" three days ago.
    private static func isStillOpen(_ visit: Visit, now: Date) -> Bool {
        visit.departureDate == nil && now.timeIntervalSince(visit.arrivalDate) < Visit.openStayMaximumAge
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
