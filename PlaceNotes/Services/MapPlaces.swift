import Foundation

/// Which places the map draws: the most frequent of the last 30 days, plus
/// every place visited in that time or with a journal entry dated in it.
/// Stays under the minimum length and photo captures are real places with a
/// day route, and counting only the frequent ones would leave them with no
/// pin to open.
///
/// A longer range adds to these, and takes none away: every place with an
/// entry dated in that time, or a stay of it that the logbook lists, which
/// is what puts a place in the list.
enum MapPlaces {
    static let frequentLimit = 50
    static let recentDays = 30

    static func rankings(
        places: [Place],
        monthly: [PlaceRanking],
        filters: PlaceFilters = PlaceFilters(),
        range: MapTimeRange,
        minStayMinutes: Int,
        now: Date = Date()
    ) -> [PlaceRanking] {
        // The map can be built between a delete and the query's update.
        var rankings = Array(monthly.lazy.filter { $0.place.isLive }.prefix(frequentLimit))
        let included = Set(rankings.map { $0.place.id })
        let bounds = Bounds(range: range, now: now)
        let others = places
            .filter { place in
                guard place.isLive, !included.contains(place.id) else { return false }
                return isOfRange(place, bounds, minStayMinutes: minStayMinutes, now: now)
            }
            .map { PlaceRanking(place: $0, qualifiedStays: 0, totalMinutes: 0) }
        rankings.append(contentsOf: others)
        // `Place.id` is not unique in the store, and two annotations with one
        // identity are undefined behaviour in the map.
        return MapClustering.unique(rankings) { $0.place.id }
            .filter { filters.matches($0.place) }
    }

    /// Whether the all-time map would show a place with these filters,
    /// taking them in the order the map does: the frequent places first,
    /// and of two places with one identifier the first, whatever the
    /// filters say of it. It stops at the first one: reading them all, as
    /// the map does, goes through every stay of every place.
    static func hasPlaceOfAnyTime(
        _ places: [Place],
        monthly: [PlaceRanking] = [],
        filters: PlaceFilters = PlaceFilters(),
        minStayMinutes: Int,
        now: Date = Date()
    ) -> Bool {
        let bounds = Bounds(range: .allTime, now: now)
        var taken = Set<UUID>()
        for ranking in monthly.lazy.filter({ $0.place.isLive }).prefix(frequentLimit) {
            guard taken.insert(ranking.place.id).inserted else { continue }
            if filters.matches(ranking.place) { return true }
        }
        for place in places where place.isLive && !taken.contains(place.id) {
            guard isOfRange(place, bounds, minStayMinutes: minStayMinutes, now: now) else { continue }
            taken.insert(place.id)
            if filters.matches(place) { return true }
        }
        return false
    }

    private struct Bounds {
        let range: MapTimeRange
        let recent: Date
        let start: Date
        /// The editor's picker shows a day and no time, and the entry keeps
        /// the time it was opened at: an entry is of its day.
        let firstEntryDay: Date

        init(range: MapTimeRange, now: Date) {
            self.range = range
            recent = MapTimeRange.month.start(before: now) ?? .distantPast
            start = range.start(before: now) ?? .distantPast
            firstEntryDay = range.start(before: now).map { Calendar.current.startOfDay(for: $0) } ?? .distantPast
        }
    }

    /// What puts a place on the map of a range, besides being one of the
    /// frequent: those all have a stay of the last 30 days.
    private static func isOfRange(_ place: Place, _ bounds: Bounds, minStayMinutes: Int, now: Date) -> Bool {
        if place.visits.contains(where: { $0.arrivalDate >= bounds.recent }) {
            return true
        }
        // The date the writer gave the entry, not when it was filed. A
        // deleted entry is still listed, and its date may not be there to
        // read.
        if place.journalEntries.contains(where: { $0.isLive && $0.date >= bounds.firstEntryDay }) {
            return true
        }
        guard bounds.range != .month else { return false }
        return place.visits.contains { visit in
            visit.arrivalDate >= bounds.start
                && PlaceCatalog.isLogbookVisible(visit, minStayMinutes: minStayMinutes, now: now)
        }
    }

    /// The map opens on the places around the first of these. A frequent
    /// place leads as it is ranked. The rest follow in the store's order,
    /// which says nothing about where to look: with none of the frequent
    /// ones, the place visited last leads.
    static func openingOrder(_ rankings: [PlaceRanking]) -> [PlaceRanking] {
        guard let first = rankings.first, first.qualifiedStays == 0 else { return rankings }
        let lastArrivals = rankings.map { $0.place.visits.map(\.arrivalDate).max() ?? .distantPast }
        guard let latest = rankings.indices.max(by: { lastArrivals[$0] < lastArrivals[$1] }), latest != 0 else {
            return rankings
        }
        var ordered = rankings
        ordered.insert(ordered.remove(at: latest), at: 0)
        return ordered
    }
}
