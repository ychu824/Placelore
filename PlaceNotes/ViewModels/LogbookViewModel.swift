import Foundation
import SwiftUI
import CoreLocation
import os

@MainActor
final class LogbookViewModel: ObservableObject {
    @Published private var loadedSections: [LogbookSection] = []
    @Published private var loadedToday: [Visit] = []
    /// Whether the logbook is empty is only known after the first refresh.
    @Published private(set) var hasLoaded = false
    @Published private(set) var week: [WeekStripDay] = []
    @Published private var loadedOnThisDay: OnThisDayPick?

    /// What the last refresh found, less what was deleted since: a view can
    /// be drawn between a delete and the refresh that follows it, and a
    /// deleted stay must not reach a row.
    var sections: [LogbookSection] { loadedSections.compactMap(\.withoutDeletedStays) }
    var today: [Visit] { loadedToday.filter(\.isLive) }

    /// Nothing once its stay or its place is deleted: the card opens the
    /// place.
    var onThisDay: OnThisDayPick? {
        guard let pick = loadedOnThisDay, pick.visit.isLive, pick.visit.place?.isLive == true else { return nil }
        return pick
    }

    var isEmpty: Bool { sections.isEmpty && today.isEmpty }

    /// Not over the empty state: seven days with nothing on them say less
    /// than it does.
    var showsWeek: Bool { hasLoaded && !week.isEmpty && !isEmpty }

    private let logger = Logger(subsystem: "PlaceNotes", category: "trips")
    private let homeCacheMaxAgeSeconds: TimeInterval = 7 * 24 * 3600
    private let thisWeekWindowSeconds: TimeInterval = 7 * 24 * 3600

    func refresh(places: [Place], settings: AppSettings, referenceDate: Date = Date()) {
        let allVisits = places.flatMap { $0.visits }
        let minStay = settings.minStayMinutes
        let filtered = allVisits.filter {
            PlaceCatalog.isLogbookVisible($0, minStayMinutes: minStay, now: referenceDate)
        }
        let sortedAsc = filtered.sorted { $0.arrivalDate < $1.arrivalDate }

        // Read straight from the stays, not from the partition below: a stay
        // on a trip is still something that happened today.
        loadedToday = sortedAsc
            .filter { Calendar.current.isDate($0.arrivalDate, inSameDayAs: referenceDate) }
            .reversed()
        // Straight from the stays as well: a stay on a trip is still a stay
        // of its day.
        week = WeekStrip.days(around: referenceDate, arrivals: sortedAsc.map(\.arrivalDate))
        loadedOnThisDay = OnThisDay.pick(from: sortedAsc, on: referenceDate)
        hasLoaded = true

        let home = resolveHome(settings: settings, allVisitsSortedAsc: sortedAsc, referenceDate: referenceDate)

        guard let home else {
            loadedSections = []
            return
        }

        let result = TripDetector.partition(
            visits: sortedAsc,
            home: home,
            minDays: settings.tripMinDays,
            minDistanceKm: settings.tripMinDistanceKm
        )

        logger.info("partition produced \(result.trips.count) trips, \(result.loose.count) loose visits")

        loadedSections = assembleSections(trips: result.trips, loose: result.loose, referenceDate: referenceDate)
    }

    private func resolveHome(
        settings: AppSettings,
        allVisitsSortedAsc: [Visit],
        referenceDate: Date
    ) -> CLLocationCoordinate2D? {
        let cacheFresh: Bool = {
            guard let computedAt = settings.homeCentroidComputedAt else { return false }
            return referenceDate.timeIntervalSince(computedAt) < homeCacheMaxAgeSeconds
        }()

        if cacheFresh, let coord = settings.homeCoordinate {
            return coord
        }

        if let computed = TripDetector.computeHomeCentroid(
            visits: allVisitsSortedAsc, referenceDate: referenceDate, lookbackDays: 60
        ) {
            settings.homeLatitude = computed.latitude
            settings.homeLongitude = computed.longitude
            settings.homeCentroidComputedAt = referenceDate
            logger.info("home centroid recomputed to (\(computed.latitude), \(computed.longitude))")
            return computed
        }

        return nil
    }

    private func assembleSections(trips: [Trip], loose: [Visit], referenceDate: Date) -> [LogbookSection] {
        let thisWeekCutoff = referenceDate.addingTimeInterval(-thisWeekWindowSeconds)
        let cal = Calendar.current
        let thisWeekVisits = loose
            .filter { $0.arrivalDate >= thisWeekCutoff && !cal.isDate($0.arrivalDate, inSameDayAs: referenceDate) }
            .sorted { $0.arrivalDate > $1.arrivalDate }
        let olderVisits = loose.filter { $0.arrivalDate < thisWeekCutoff }

        var monthMap: [String: (year: Int, month: Int, visits: [Visit])] = [:]
        for v in olderVisits {
            let y = cal.component(.year, from: v.arrivalDate)
            let m = cal.component(.month, from: v.arrivalDate)
            let key = "\(y)-\(m)"
            monthMap[key, default: (y, m, [])].visits.append(v)
        }

        var assembled: [LogbookSection] = []
        if !thisWeekVisits.isEmpty {
            assembled.append(.thisWeek(thisWeekVisits))
        }
        for t in trips {
            assembled.append(.trip(t))
        }
        for entry in monthMap.values {
            let sorted = entry.visits.sorted { $0.arrivalDate > $1.arrivalDate }
            assembled.append(.earlier(year: entry.year, month: entry.month, visits: sorted))
        }

        assembled.sort { $0.representativeDate > $1.representativeDate }
        return assembled
    }
}
