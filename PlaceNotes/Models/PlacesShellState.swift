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

struct PlacesShellState: Equatable {
    private(set) var mode: PlacesMode = .list
    private(set) var mapWasShown = false
    private(set) var isSearching = false
    var searchText = ""
    var sort = PlaceSort.hottest
    var filters = PlaceFilters()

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
