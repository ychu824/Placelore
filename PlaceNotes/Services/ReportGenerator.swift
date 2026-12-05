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
    let topPlaces: [PlaceRanking]
    let totalTrackedMinutes: Int
    let preferredTimeOfDay: TimeOfDay
    let visitsByTimeOfDay: [TimeOfDay: Int]
    let totalVisits: Int
    let placesVisited: Int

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

    /// Generates a monthly consolidated report.
    static func generateMonthlyReport(
        places: [Place],
        minStayMinutes: Int,
        referenceDate: Date = Date()
    ) -> MonthlyReport {
        let calendar = Calendar.current

        guard let startOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: referenceDate)) else {
            return MonthlyReport(
                month: DateText.fullMonthYear(referenceDate),
                topPlaces: [],
                totalTrackedMinutes: 0,
                preferredTimeOfDay: .morning,
                visitsByTimeOfDay: [:],
                totalVisits: 0,
                placesVisited: 0
            )
        }

        // Bounded at both ends: a report for an earlier month must not pick
        // up what came after it.
        let startOfNextMonth = calendar.date(byAdding: .month, value: 1, to: startOfMonth) ?? .distantFuture
        let month = startOfMonth..<startOfNextMonth

        let allVisitsThisMonth = places.flatMap { $0.visits }
            .filter { month.contains($0.arrivalDate) }

        let topPlaces = frequentPlaces(
            from: places,
            since: startOfMonth,
            until: startOfNextMonth,
            minStayMinutes: minStayMinutes
        )

        let totalMinutes = allVisitsThisMonth.reduce(0) { $0 + $1.durationMinutes }

        var timeOfDayCounts: [TimeOfDay: Int] = [:]
        for visit in allVisitsThisMonth {
            timeOfDayCounts[visit.timeOfDay, default: 0] += 1
        }

        let preferredTime = timeOfDayCounts.max(by: { $0.value < $1.value })?.key ?? .morning

        return MonthlyReport(
            month: DateText.fullMonthYear(referenceDate),
            topPlaces: Array(topPlaces.prefix(10)),
            totalTrackedMinutes: totalMinutes,
            preferredTimeOfDay: preferredTime,
            visitsByTimeOfDay: timeOfDayCounts,
            totalVisits: allVisitsThisMonth.count,
            placesVisited: places.filter { place in
                place.visits.contains { month.contains($0.arrivalDate) }
            }.count
        )
    }
}
