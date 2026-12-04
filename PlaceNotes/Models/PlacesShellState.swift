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

    mutating func select(_ mode: PlacesMode) {
        self.mode = mode
        if mode == .map {
            mapWasShown = true
        }
    }

    mutating func searchBecameActive() {
        mode = .list
    }
}

struct PlaceFilters: Equatable {
    var category: String?
    var city: String?
    var state: String?

    var isActive: Bool { category != nil || city != nil || state != nil }
}
