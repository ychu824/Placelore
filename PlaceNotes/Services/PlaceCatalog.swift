import Foundation
import SwiftData

struct PlaceListItem: Identifiable {
    let place: Place
    let visitCount: Int
    let totalMinutes: Int
    let lastArrival: Date?

    /// `Place.id` is not unique in the store, and a list with two rows of
    /// one identity is undefined behaviour.
    var id: PersistentIdentifier { place.persistentModelID }
}

enum PlaceSort: String, CaseIterable {
    case hottest
    case recent

    var title: LocalizedStringResource {
        switch self {
        case .hottest: return "Hottest"
        case .recent: return "Recent"
        }
    }
}

enum PlaceCatalog {
    /// The one rule for what the logbook shows. A place is listed when the
    /// logbook shows at least one of its stays, so the two cannot disagree.
    static func isLogbookVisible(_ visit: Visit, minStayMinutes: Int, now: Date = Date()) -> Bool {
        visit.isQuickCapture
            || !visit.journalEntries.isEmpty
            || visit.effectiveDurationMinutes(cappedAt: nil, now: now) >= minStayMinutes
    }

    static func items(from places: [Place], minStayMinutes: Int) -> [PlaceListItem] {
        places.compactMap { place in
            let visits = place.visits
            guard visits.contains(where: { isLogbookVisible($0, minStayMinutes: minStayMinutes) }) else {
                return nil
            }
            return PlaceListItem(
                place: place,
                visitCount: visits.count,
                totalMinutes: visits.reduce(0) { $0 + $1.durationMinutes },
                lastArrival: visits.map(\.arrivalDate).max()
            )
        }
    }

    static func sorted(_ items: [PlaceListItem], by sort: PlaceSort) -> [PlaceListItem] {
        items.sorted { first, second in
            switch sort {
            case .hottest:
                if first.visitCount != second.visitCount { return first.visitCount > second.visitCount }
                if first.totalMinutes != second.totalMinutes { return first.totalMinutes > second.totalMinutes }
            case .recent:
                let firstArrival = first.lastArrival ?? .distantPast
                let secondArrival = second.lastArrival ?? .distantPast
                if firstArrival != secondArrival { return firstArrival > secondArrival }
            }
            return first.place.displayName.localizedStandardCompare(second.place.displayName) == .orderedAscending
        }
    }

    static func matches(_ place: Place, query: String, bundle: Bundle = .main) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }

        var fields: [String?] = [place.name, place.nickname, place.city, place.state]
        if let category = place.category, !category.isEmpty {
            fields.append(category)
            fields.append(PlaceCategorizer.localizedLabel(for: category, bundle: bundle))
        }
        return fields.contains { field in
            field?.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}

extension PlaceFilters {
    struct Options: Equatable {
        var categories: [String] = []
        var cities: [String] = []
        var states: [String] = []
    }

    func matches(_ place: Place) -> Bool {
        if let category, place.category != category { return false }
        if let city, place.city != city { return false }
        if let state, place.state != state { return false }
        return true
    }

    static func options(for places: [Place]) -> Options {
        Options(
            categories: choices(places.map(\.category)),
            cities: choices(places.map(\.city)),
            states: choices(places.map(\.state))
        )
    }

    private static func choices(_ values: [String?]) -> [String] {
        Set(values.compactMap { $0 }.filter { !$0.isEmpty })
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}
