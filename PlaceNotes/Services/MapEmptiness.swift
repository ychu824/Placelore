import Foundation

/// Why the map has no place to show, for the card that says so: a map with
/// no pin and no word reads as one that did not load. The reason named is
/// the one whose remedy fills the map. The list beside the map holds places
/// of every time, so the filters are blamed only when no place of any time
/// matches them, and a range only when an older place is there to bring in.
enum MapEmptiness: Equatable, CaseIterable {
    case noMatch
    case noMatchInMonth
    case noMatchInYear
    case noneInMonth
    case noneInYear
    case noPlaces

    enum Remedy: Equatable {
        case clearFilters
        case showAllTime

        var title: LocalizedStringResource {
            switch self {
            case .clearFilters: return "Clear filters"
            case .showAllTime: return "Show all time"
            }
        }
    }

    /// `hasPlacesOfAnyTime`: whether the all-time map would show a place
    /// with these filters.
    static func reason(
        placesOnMap: Int,
        hasPlacesOfAnyTime: Bool,
        filters: PlaceFilters,
        range: MapTimeRange
    ) -> MapEmptiness? {
        guard placesOnMap == 0 else { return nil }
        guard hasPlacesOfAnyTime else { return filters.isActive ? .noMatch : .noPlaces }
        switch range {
        case .month: return filters.isActive ? .noMatchInMonth : .noneInMonth
        case .year: return filters.isActive ? .noMatchInYear : .noneInYear
        case .allTime: return filters.isActive ? .noMatch : .noPlaces
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .noMatch: return "No Matching Places"
        case .noMatchInMonth: return "No Matching Places in the Past 30 Days"
        case .noMatchInYear: return "No Matching Places in the Past Year"
        case .noneInMonth: return "No Places in the Past 30 Days"
        case .noneInYear: return "No Places in the Past Year"
        case .noPlaces: return "No Places Yet"
        }
    }

    var detail: LocalizedStringResource? {
        switch self {
        case .noMatch: return "No place matches the filters that are on."
        case .noMatchInMonth, .noMatchInYear, .noneInMonth, .noneInYear: return nil
        case .noPlaces: return "Places you stay at or take a photo at are shown here."
        }
    }

    var remedy: Remedy? {
        switch self {
        case .noMatch: return .clearFilters
        case .noMatchInMonth, .noMatchInYear, .noneInMonth, .noneInYear: return .showAllTime
        case .noPlaces: return nil
        }
    }

    /// The filters' reasons carry the filter menu's symbol, as the list's
    /// own "no match" does.
    var symbolName: String {
        switch self {
        case .noMatch, .noMatchInMonth, .noMatchInYear: return "line.3.horizontal.decrease.circle"
        case .noneInMonth, .noneInYear, .noPlaces: return "mappin.slash"
        }
    }

    /// For VoiceOver: the card comes up in the map's foot, far in the
    /// reading order from the menu that emptied the map.
    var announcement: String {
        [String(localized: title), detail.map { String(localized: $0) }]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}
