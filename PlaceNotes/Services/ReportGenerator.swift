import Foundation
import SwiftData

struct PlaceRanking: Identifiable {
    let place: Place
    let qualifiedStays: Int
    let totalMinutes: Int

    /// Keyed to the place so SwiftUI identity survives ranking recomputation —
    /// a fresh UUID per ranking would tear down and rebuild every map
    /// annotation each time the list is regenerated.
    var id: UUID { place.id }

    /// All recorded visits, regardless of duration or recency — the count the
    /// place detail card, header, and charts display.
    var totalVisits: Int { place.visits.count }
}

struct MonthlyReport: Identifiable {
    let id = UUID()
    let month: String
    let monthStart: Date
    let topPlaces: [PlaceRanking]
    let totalTrackedMinutes: Int
    let preferredTimeOfDay: TimeOfDay
    let visitsByTimeOfDay: [TimeOfDay: Int]
    let totalVisits: Int
    let placesVisited: Int
    /// Places whose first stay ever began in this month.
    let newPlaces: Int
    /// The longest run of days in this month on each of which a stay began.
    let longestStreakDays: Int

    var isEmpty: Bool { totalVisits == 0 }

    /// Changes whenever the visits a report is built from change: one more
    /// or one fewer, a stay that got longer, or a visit moved to another
    /// place, which leaves both totals as they were.
    static func dataKey(for places: [Place]) -> [Int] {
        var minutes = 0
        var visitsPerPlace: [Int] = []
        for place in places {
            visitsPerPlace.append(place.visits.count)
            minutes += place.visits.reduce(0) { $0 + $1.durationMinutes }
        }
        return [minutes] + visitsPerPlace
    }
}

final class ReportGenerator {

    /// Returns places ranked by qualified stay count, then total minutes.
    /// `endDate` is exclusive; without one the range runs to the latest visit.
    static func frequentPlaces(
        from places: [Place],
        since startDate: Date,
        until endDate: Date? = nil,
        minStayMinutes: Int
    ) -> [PlaceRanking] {
        return places.compactMap { place in
            // Compared one bound at a time: a `Range` traps when the end is
            // before the start.
            let recentVisits = place.visits.filter { visit in
                visit.arrivalDate >= startDate && endDate.map { visit.arrivalDate < $0 } ?? true
            }
            let qualified = recentVisits.filter { $0.durationMinutes >= minStayMinutes }
            guard !qualified.isEmpty else { return nil }
            let totalMin = qualified.reduce(0) { $0 + $1.durationMinutes }
            return PlaceRanking(place: place, qualifiedStays: qualified.count, totalMinutes: totalMin)
        }
        .sorted { ($0.qualifiedStays, $0.totalMinutes) > ($1.qualifiedStays, $1.totalMinutes) }
    }

    /// Where each month with a stay starts, newest first. The current month
    /// is always one of them.
    static func months(of places: [Place], now: Date = Date(), calendar: Calendar = .current) -> [Date] {
        var starts: Set<Date> = []
        if let current = calendar.dateInterval(of: .month, for: now) {
            starts.insert(current.start)
        }
        // In order, so the calendar is asked once a month and not once a
        // stay.
        var known: DateInterval?
        for arrival in places.flatMap({ $0.visits.map(\.arrivalDate) }).sorted() {
            if let known, known.start <= arrival, arrival < known.end { continue }
            guard let month = calendar.dateInterval(of: .month, for: arrival) else { continue }
            known = month
            starts.insert(month.start)
        }
        return starts.sorted(by: >)
    }

    /// The report of the month `referenceDate` is in.
    static func generateMonthlyReport(
        places: [Place],
        minStayMinutes: Int,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> MonthlyReport {
        guard let month = calendar.dateInterval(of: .month, for: referenceDate) else {
            return MonthlyReport(
                month: DateText.fullMonthYear(referenceDate, timeZone: calendar.timeZone),
                monthStart: referenceDate,
                topPlaces: [],
                totalTrackedMinutes: 0,
                preferredTimeOfDay: .morning,
                visitsByTimeOfDay: [:],
                totalVisits: 0,
                placesVisited: 0,
                newPlaces: 0,
                longestStreakDays: 0
            )
        }
        // Bounded at both ends: a report for an earlier month must not pick
        // up what came after it.
        let range = month.start..<month.end

        var visitsInMonth: [Visit] = []
        var placesVisited = 0
        var newPlaces = 0
        // Within one month the numbers of consecutive days are consecutive,
        // on a day that has no midnight too.
        var days: Set<Int> = []
        for place in places {
            var firstArrival: Date?
            var isVisited = false
            for visit in place.visits {
                let arrival = visit.arrivalDate
                if firstArrival.map({ arrival < $0 }) ?? true {
                    firstArrival = arrival
                }
                if range.contains(arrival) {
                    visitsInMonth.append(visit)
                    isVisited = true
                    days.insert(calendar.component(.day, from: arrival))
                }
            }
            if isVisited {
                placesVisited += 1
            }
            if let firstArrival, range.contains(firstArrival) {
                newPlaces += 1
            }
        }

        let topPlaces = frequentPlaces(
            from: places,
            since: month.start,
            until: month.end,
            minStayMinutes: minStayMinutes
        )

        var timeOfDayCounts: [TimeOfDay: Int] = [:]
        for visit in visitsInMonth {
            timeOfDayCounts[visit.timeOfDay, default: 0] += 1
        }

        return MonthlyReport(
            month: DateText.fullMonthYear(month.start, timeZone: calendar.timeZone),
            monthStart: month.start,
            topPlaces: Array(topPlaces.prefix(10)),
            totalTrackedMinutes: visitsInMonth.reduce(0) { $0 + $1.durationMinutes },
            preferredTimeOfDay: timeOfDayCounts.max(by: { $0.value < $1.value })?.key ?? .morning,
            visitsByTimeOfDay: timeOfDayCounts,
            totalVisits: visitsInMonth.count,
            placesVisited: placesVisited,
            newPlaces: newPlaces,
            longestStreakDays: longestRun(in: days)
        )
    }

    private static func longestRun(in days: Set<Int>) -> Int {
        var longest = 0
        for day in days where !days.contains(day - 1) {
            var length = 1
            while days.contains(day + length) {
                length += 1
            }
            longest = max(longest, length)
        }
        return longest
    }
}
