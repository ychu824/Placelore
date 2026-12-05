import Foundation

/// One figure of a month, as the screen and the shared picture both show it.
struct InsightsTile: Equatable, Sendable {
    let value: String
    /// The same in whole words: "2h 35m" is read aloud letter by letter, or
    /// as meters.
    let spokenValue: String
    let label: String
    let symbol: String
}

/// One of a month's top places, as the screen and the shared picture list
/// it. The texts are values: a row can outlast its place by a frame.
struct InsightsPlaceRow: Identifiable {
    let id: UUID
    let place: Place
    let name: String
    let stays: String
    let time: String
    /// The name, the stays and the time in whole words.
    let spoken: String
    /// Of the stays of the first place.
    let share: Double
}

/// What the shared picture of a month says, in values. It is drawn off the
/// screen and after the report was built, and reads no model.
struct InsightsShareContent: Equatable, Sendable {
    struct TopPlace: Equatable, Sendable {
        let name: String
        let detail: String
        /// Of the stays of the first place.
        let share: Double
    }

    struct TimeSlot: Equatable, Sendable {
        let name: String
        let count: Int
        /// Of the stays of the busiest time of day.
        let share: Double
    }

    let month: String
    let tiles: [InsightsTile]
    let topPlacesTitle: String
    let topPlaces: [TopPlace]
    let timeOfDayTitle: String
    let timeOfDay: [TimeSlot]

    var fileName: String { "Placelore \(month).png" }
}

enum InsightsShare {
    static let topPlaceLimit = 5

    static func tiles(of report: MonthlyReport, locale: Locale = .current, bundle: Bundle = .main) -> [InsightsTile] {
        let places = "\(report.placesVisited)"
        let new = "\(report.newPlaces)"
        let streak = String(localized: "\(report.longestStreakDays) days", bundle: bundle)
        return [
            InsightsTile(
                value: places,
                spokenValue: places,
                label: String(localized: "Places visited", bundle: bundle),
                symbol: "mappin.and.ellipse"
            ),
            InsightsTile(
                value: DurationText.short(minutes: report.totalTrackedMinutes, bundle: bundle),
                spokenValue: DurationText.spoken(minutes: report.totalTrackedMinutes, locale: locale),
                label: String(localized: "Time tracked", bundle: bundle),
                symbol: "clock"
            ),
            InsightsTile(
                value: new,
                spokenValue: new,
                label: String(localized: "New places", bundle: bundle),
                symbol: "sparkles"
            ),
            InsightsTile(
                value: streak,
                spokenValue: streak,
                label: String(localized: "Longest streak", bundle: bundle),
                symbol: "calendar"
            ),
        ]
    }

    static func rows(of report: MonthlyReport, locale: Locale = .current, bundle: Bundle = .main) -> [InsightsPlaceRow] {
        // The report is kept while its tab is behind another one, and a
        // place can be deleted there.
        let ranked = report.topPlaces.filter(\.place.isLive).prefix(topPlaceLimit)
        let mostStays = ranked.first?.qualifiedStays ?? 0
        return ranked.map { ranking in
            let name = ranking.place.displayName
            let stays = String(localized: "\(ranking.qualifiedStays) stays", bundle: bundle)
            return InsightsPlaceRow(
                id: ranking.place.id,
                place: ranking.place,
                name: name,
                stays: stays,
                time: DurationText.short(minutes: ranking.totalMinutes, bundle: bundle),
                spoken: [name, stays, DurationText.spoken(minutes: ranking.totalMinutes, locale: locale)].joined(separator: ", "),
                share: mostStays > 0 ? Double(ranking.qualifiedStays) / Double(mostStays) : 0
            )
        }
    }

    static func content(of report: MonthlyReport, locale: Locale = .current, bundle: Bundle = .main) -> InsightsShareContent {
        let counts = TimeOfDay.allCases.map { report.visitsByTimeOfDay[$0] ?? 0 }
        let busiest = counts.max() ?? 0
        return InsightsShareContent(
            month: report.month,
            tiles: tiles(of: report, locale: locale, bundle: bundle),
            topPlacesTitle: String(localized: "Top Places", bundle: bundle),
            topPlaces: rows(of: report, locale: locale, bundle: bundle).map { row in
                InsightsShareContent.TopPlace(name: row.name, detail: row.stays + " · " + row.time, share: row.share)
            },
            timeOfDayTitle: String(localized: "Visits by Time of Day", bundle: bundle),
            timeOfDay: zip(TimeOfDay.allCases, counts).map { time, count in
                InsightsShareContent.TimeSlot(
                    name: time.localizedName,
                    count: count,
                    share: busiest > 0 ? Double(count) / Double(busiest) : 0
                )
            }
        )
    }
}
