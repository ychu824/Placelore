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
        for visit in place.visits {
            delete(visit, in: context)
        }
        delete(place.journalEntries, in: context)
        context.delete(place)
    }

    @MainActor
    private static func delete(_ entries: [JournalEntry], in context: ModelContext) {
        // An entry tied to a stay is listed by the stay and by its place.
        for entry in entries where !entry.isDeleted {
            JournalEntryDeletion.delete(entry, in: context)
        }
    }
}
