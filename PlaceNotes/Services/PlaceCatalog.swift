import Foundation
import SwiftData

struct PlaceListItem: Identifiable {
    let place: Place
    /// Copied out for the sort, which compares it thousands of times.
    let displayName: String
    let visitCount: Int
    let totalMinutes: Int
    let lastArrival: Date?
    /// Set by a search that found the place by a note and by nothing else.
    var quote: NoteSnippet?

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
        isLogbookVisible(
            visit,
            minutes: visit.effectiveDurationMinutes(cappedAt: nil, now: now),
            minStayMinutes: minStayMinutes
        )
    }

    /// The entries are asked for last: they are a relationship, and most
    /// stays are settled by their length.
    private static func isLogbookVisible(_ visit: Visit, minutes: Int, minStayMinutes: Int) -> Bool {
        visit.isQuickCapture || minutes >= minStayMinutes || !visit.journalEntries.isEmpty
    }

    /// One pass over each place's stays: this runs on every render of the
    /// list, for every place there is.
    static func items(from places: [Place], minStayMinutes: Int, now: Date = Date()) -> [PlaceListItem] {
        places.compactMap { place in
            // The list can be drawn between a delete and the query's update.
            guard place.isLive else { return nil }
            let visits = place.visits
            var isListed = false
            var totalMinutes = 0
            var lastArrival: Date?
            for visit in visits {
                let minutes = visit.effectiveDurationMinutes(cappedAt: nil, now: now)
                totalMinutes += minutes
                if lastArrival.map({ visit.arrivalDate > $0 }) ?? true {
                    lastArrival = visit.arrivalDate
                }
                if !isListed {
                    isListed = isLogbookVisible(visit, minutes: minutes, minStayMinutes: minStayMinutes)
                }
            }
            guard isListed else { return nil }
            return PlaceListItem(
                place: place,
                displayName: place.displayName,
                visitCount: visits.count,
                totalMinutes: totalMinutes,
                lastArrival: lastArrival
            )
        }
    }

    /// What the list shows of `items`: a place has to pass the filters and
    /// the search, both. The search finds a place by what it is or by what
    /// was written there, and a row found by a note alone quotes it: its
    /// name does not say why it is there.
    static func shown(
        _ items: [PlaceListItem],
        notes: PlaceNotes = PlaceNotes(),
        query: String,
        filters: PlaceFilters,
        sort: PlaceSort,
        bundle: Bundle = .main
    ) -> [PlaceListItem] {
        let words = SearchWords(query)
        let found: [PlaceListItem] = items.compactMap { item in
            guard filters.matches(item.place) else { return nil }
            var item = item
            item.quote = nil
            guard let words, !matches(item.place, words: words, bundle: bundle) else { return item }
            item.quote = PlaceNotes.quote(in: notes[item.id], holding: words)
            return item.quote == nil ? nil : item
        }
        return sorted(found, by: sort)
    }

    /// A total order: two places of one name and the same figures must not
    /// swap rows from one render to the next.
    static func sorted(_ items: [PlaceListItem], by sort: PlaceSort) -> [PlaceListItem] {
        items.sorted { first, second in
            let firstArrival = first.lastArrival ?? .distantPast
            let secondArrival = second.lastArrival ?? .distantPast
            switch sort {
            case .hottest:
                if first.visitCount != second.visitCount { return first.visitCount > second.visitCount }
                if first.totalMinutes != second.totalMinutes { return first.totalMinutes > second.totalMinutes }
            case .recent:
                if firstArrival != secondArrival { return firstArrival > secondArrival }
            }
            let byName = first.displayName.localizedStandardCompare(second.displayName)
            if byName != .orderedSame { return byName == .orderedAscending }
            if firstArrival != secondArrival { return firstArrival > secondArrival }
            return first.place.id.uuidString < second.place.id.uuidString
        }
    }

    static func matches(_ place: Place, query: String, bundle: Bundle = .main) -> Bool {
        guard let words = SearchWords(query) else { return true }
        return matches(place, words: words, bundle: bundle)
    }

    private static func matches(_ place: Place, words: SearchWords, bundle: Bundle) -> Bool {
        var fields: [String?] = [place.name, place.nickname, place.city, place.state]
        if let category = place.category, !category.isEmpty {
            fields.append(category)
            fields.append(PlaceCategorizer.localizedLabel(for: category, bundle: bundle))
        }
        return fields.contains { field in
            field.map(SearchText.straightened)?.range(of: words.plain, options: SearchText.options) != nil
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

    /// A choice whose place has since been renamed or deleted is no longer
    /// among the options, and must stay listed to be turned off.
    static func listed(_ options: [String], selected: String?) -> [String] {
        guard let selected, !options.contains(selected) else { return options }
        return options + [selected]
    }

    /// `label` is what a category is shown as: the categories are in the
    /// order of those names, not of their keys.
    static func options(
        for places: [Place],
        label: (String) -> String = { PlaceCategorizer.localizedLabel(for: $0) }
    ) -> Options {
        Options(
            categories: choices(places.map(\.category), shownAs: label),
            cities: choices(places.map(\.city)),
            states: choices(places.map(\.state))
        )
    }

    private static func choices(_ values: [String?], shownAs label: (String) -> String = { $0 }) -> [String] {
        Set(values.compactMap { $0 }.filter { !$0.isEmpty })
            .map { (value: $0, label: label($0)) }
            .sorted { first, second in
                let byLabel = first.label.localizedStandardCompare(second.label)
                return byLabel == .orderedSame ? first.value < second.value : byLabel == .orderedAscending
            }
            .map(\.value)
    }
}
