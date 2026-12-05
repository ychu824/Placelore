import Foundation
import SwiftData

/// Deleting a stay or a place takes its journal entries and their photos
/// with it. The entries are deleted by hand: on iOS 17 the cascade rules of
/// the models leave them in the store, without a place (seen on 17.2, after
/// a relaunch too).
enum ModelDeletion {
    @MainActor
    static func delete(_ visit: Visit, in context: ModelContext) {
        delete(visit.journalEntries, in: context)
        context.delete(visit)
    }

    @MainActor
    static func delete(_ place: Place, in context: ModelContext) {
        for visit in place.visits where visit.isLive {
            delete(visit, in: context)
        }
        // A stay moved to another place before entries moved with it
        // (`Visit.movePlace`) left its entries listed here. They are the
        // stay's: they follow it and are not deleted.
        var own: [JournalEntry] = []
        for entry in place.journalEntries where entry.isLive {
            if let stay = entry.visit, stay.isLive {
                entry.place = stay.place
            } else {
                own.append(entry)
            }
        }
        delete(own, in: context)
        context.delete(place)
    }

    /// Every row, saved. Emptying the photo folder is the caller's, once this
    /// has not thrown.
    @MainActor
    static func deleteEverything(in context: ModelContext) throws {
        for visit in try context.fetch(FetchDescriptor<Visit>()) { context.delete(visit) }
        for place in try context.fetch(FetchDescriptor<Place>()) { context.delete(place) }
        // By hand: an entry that an earlier delete left without a place
        // hangs off nothing that would take it along.
        for entry in try context.fetch(FetchDescriptor<JournalEntry>()) { context.delete(entry) }
        for category in try context.fetch(FetchDescriptor<CustomCategory>()) { context.delete(category) }
        for record in try context.fetch(FetchDescriptor<PredictionFeedback>()) { context.delete(record) }
        // Raw GPS samples are the most privacy-sensitive data in the store:
        // deleting everything must not leave the movement trace behind.
        try context.delete(model: RawLocationSample.self)
        try context.save()
    }

    @MainActor
    private static func delete(_ entries: [JournalEntry], in context: ModelContext) {
        // An entry tied to a stay is listed by the stay and by its place.
        for entry in entries where entry.isLive {
            JournalEntryDeletion.delete(entry, in: context)
        }
    }
}
