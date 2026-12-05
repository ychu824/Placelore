import Foundation

/// Which places the map draws: the most frequent of the last 30 days, plus
/// every place visited in that time or holding a journal entry. Stays under
/// the minimum length and photo captures are real places with a day route,
/// and without the second part they could not be opened from the map.
enum MapPlaces {
    static let frequentLimit = 50
    static let recentDays = 30

    static func rankings(
        places: [Place],
        monthly: [PlaceRanking],
        filters: PlaceFilters = PlaceFilters(),
        now: Date = Date()
    ) -> [PlaceRanking] {
        var rankings = Array(monthly.prefix(frequentLimit))
        let included = Set(rankings.map { $0.place.id })
        let cutoff = Calendar.current.date(byAdding: .day, value: -recentDays, to: now) ?? .distantPast
        let others = places
            .filter { place in
                guard !included.contains(place.id) else { return false }
                return !place.journalEntries.isEmpty
                    || place.visits.contains { $0.arrivalDate >= cutoff }
            }
            .map { PlaceRanking(place: $0, qualifiedStays: 0, totalMinutes: 0) }
        rankings.append(contentsOf: others)
        // `Place.id` is not unique in the store, and two annotations with one
        // identity are undefined behaviour in the map.
        return MapClustering.unique(rankings) { $0.place.id }
            .filter { filters.matches($0.place) }
    }
}
