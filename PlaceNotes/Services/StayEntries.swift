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
        let start = visit.arrivalDate.addingTimeInterval(-windowSeconds)
        let end = (visit.departureDate ?? now).addingTimeInterval(windowSeconds)
        let untied = (visit.place?.journalEntries ?? []).filter { entry in
            entry.visit == nil && entry.date >= start && entry.date <= end
        }
        return (visit.journalEntries + untied).sorted { $0.date < $1.date }
    }

    static func note(for visit: Visit, now: Date = Date()) -> StayNote? {
        let entries = belonging(to: visit, now: now)
        guard !entries.isEmpty else { return nil }
        return StayNote(
            firstLine: entries.lazy.compactMap(firstLine).first,
            photoCount: entries.reduce(0) { $0 + $1.photoAssetIdentifiers.count }
        )
    }

    private static func firstLine(of entry: JournalEntry) -> String? {
        ([entry.title] + entry.body.components(separatedBy: .newlines))
            .lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
    }
}
