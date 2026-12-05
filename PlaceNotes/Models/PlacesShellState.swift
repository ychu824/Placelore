import Foundation

enum PlacesMode: String, CaseIterable {
    case list
    case map

    var title: LocalizedStringResource {
        switch self {
        case .list: return "List"
        case .map: return "Map"
        }
    }
}

enum MapTimeRange: String, CaseIterable {
    case month
    case year
    case allTime

    var title: LocalizedStringResource {
        switch self {
        case .month: return "30 days"
        case .year: return "1 year"
        case .allTime: return "All time"
        }
    }

    /// Where the range begins, nil for the one that has no beginning.
    func start(before now: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .month: return calendar.date(byAdding: .day, value: -MapPlaces.recentDays, to: now)
        case .year: return calendar.date(byAdding: .year, value: -1, to: now)
        case .allTime: return nil
        }
    }
}

struct PlacesShellState: Equatable {
    private(set) var mode: PlacesMode = .list
    private(set) var mapWasShown = false
    private(set) var isSearching = false
    var searchText = ""
    var sort = PlaceSort.hottest
    var filters = PlaceFilters()
    /// The map's alone, as the sort is the list's.
    var mapRange = MapTimeRange.month

    mutating func select(_ mode: PlacesMode) {
        self.mode = mode
        if mode == .map {
            mapWasShown = true
            // The map ignores search text; left in the field it would claim
            // the pins were narrowed by it.
            isSearching = false
            searchText = ""
        }
    }

    /// Results are a list, so a search begun over the map moves to it.
    mutating func setSearching(_ active: Bool) {
        isSearching = active
        if active {
            mode = .list
        }
    }
}

struct PlaceFilters: Equatable {
    var category: String?
    var city: String?
    var state: String?

    var isActive: Bool { category != nil || city != nil || state != nil }
}
