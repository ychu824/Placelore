import Foundation

struct StayNote: Equatable {
    let firstLine: String?
    let photoCount: Int
}

/// Which journal entries are shown under a stay. One rule for the logbook
/// row's photo badge and for the Today rows.
enum StayEntries {
    /// An entry written from the place's own page is tied to no stay; it
    /// counts for the stay it was written during, give or take this much.
    static let windowSeconds: TimeInterval = 5 * 60

    static func belonging(to visit: Visit, now: Date = Date()) -> [JournalEntry] {
        guard visit.isLive else { return [] }
        let tied = visit.journalEntries.filter(\.isLive)
        guard let place = visit.place, place.isLive else {
            return tied.sorted { $0.date < $1.date }
        }
        // The date first: at a busy place it rules out nearly every entry
        // before anything else of the entry is read.
        let untied = place.journalEntries.filter { entry in
            guard entry.isLive else { return false }
            let distance = gap(from: entry.date, to: visit, now: now)
            return distance <= windowSeconds
                && entry.visit == nil
                && !hasNearerStay(to: entry.date, than: visit, at: distance, among: place.visits, now: now)
        }
        return (tied + untied).sorted { $0.date < $1.date }
    }

    static func note(for visit: Visit, now: Date = Date()) -> StayNote? {
        let entries = belonging(to: visit, now: now)
        let note = StayNote(
            firstLine: entries.lazy.compactMap(firstLine).first,
            photoCount: entries.reduce(0) { $0 + $1.photoAssetIdentifiers.count }
        )
        // An entry saved with nothing in it is no note.
        return note.firstLine == nil && note.photoCount == 0 ? nil : note
    }

    static func photoCount(for visit: Visit, now: Date = Date()) -> Int {
        belonging(to: visit, now: now).reduce(0) { $0 + $1.photoAssetIdentifiers.count }
    }

    static func firstPhoto(for visit: Visit, now: Date = Date()) -> String? {
        belonging(to: visit, now: now).lazy.compactMap(\.photoAssetIdentifiers.first).first
    }

    /// How far outside the stay a moment is; zero during it. A stay still
    /// open ends now, or when it stopped being the current one.
    private static func gap(from date: Date, to visit: Visit, now: Date) -> TimeInterval {
        let end = visit.departureDate
            ?? min(now, visit.arrivalDate.addingTimeInterval(Visit.openStayMaximumAge))
        if date < visit.arrivalDate {
            return visit.arrivalDate.timeIntervalSince(date)
        }
        return date > end ? date.timeIntervalSince(end) : 0
    }

    /// Two stays a few minutes apart both have the entry within their
    /// margin. It goes to the nearer, and to the earlier when they are as
    /// near, so that it is shown once.
    private static func hasNearerStay(
        to date: Date,
        than visit: Visit,
        at distance: TimeInterval,
        among stays: [Visit],
        now: Date
    ) -> Bool {
        guard distance > 0 else { return false }
        return stays.contains { other in
            guard other !== visit, other.isLive else { return false }
            let otherDistance = gap(from: date, to: other, now: now)
            return otherDistance < distance
                || (otherDistance == distance && other.arrivalDate < visit.arrivalDate)
        }
    }

    private static func firstLine(of entry: JournalEntry) -> String? {
        ([entry.title] + entry.body.components(separatedBy: .newlines))
            .lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
    }
}
