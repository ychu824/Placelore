import Foundation
import SwiftData
import os

/// Journal entries with no place and no stay. Before entries were deleted
/// by hand (`ModelDeletion`), deleting a place removed its entries' photo
/// files and left the rows to the models' cascade rules, and on iOS 17
/// those leave the rows in the store: a grey tile in the photo feed for
/// each photo, and entries that Settings counts and no screen lists.
///
/// An entry that a deleted stay left behind is still filed at its place.
/// It is not one of these, and is not touched.
///
/// Nothing makes an entry without a place on purpose. A feature that does
/// has to end this sweep first: it runs again for a store whose mark is
/// lost or renamed, and would take those entries.
enum OrphanedEntries {
    private static let logger = Logger(subsystem: "dev.placelore.app", category: "OrphanedEntries")

    static func sweptKey(for container: ModelContainer) -> String {
        StoreMark.key("orphanedEntriesSwept", for: container)
    }

    struct Outcome: Equatable {
        var deleted = 0
        /// Orphaned too, and left for the photo it still has on disk.
        var kept = 0
    }

    /// Deletes the orphaned entries none of whose photos is on disk, with
    /// whatever was written in them. One with a photo on disk was not
    /// left by that delete, which removed the files first: it stays, and
    /// no file is removed.
    @MainActor
    @discardableResult
    static func sweep(in context: ModelContext, photoExists: (String) -> Bool) throws -> Outcome {
        // Asked of the store and then of each entry: what is deleted here
        // is gone for good, so both have to say that it hangs off nothing.
        let orphaned = try context.fetch(FetchDescriptor<JournalEntry>(
            predicate: #Predicate { $0.place == nil && $0.visit == nil }
        ))
        var outcome = Outcome()
        for entry in orphaned where entry.place == nil && entry.visit == nil {
            if entry.photoAssetIdentifiers.contains(where: photoExists) {
                outcome.kept += 1
            } else {
                context.delete(entry)
                outcome.deleted += 1
            }
        }
        if outcome.deleted > 0 {
            try context.save()
        }
        return outcome
    }

    /// Nothing leaves an entry without a place any more, so once is enough.
    /// A run that fails is tried again at the next launch. When the photo
    /// folder cannot be read nothing is deleted: every photo would look
    /// gone.
    @MainActor
    static func sweepOnce(
        in container: ModelContainer,
        defaults: UserDefaults = .standard,
        photosOnDisk: () throws -> Set<String> = PhotoStorage.storedFilenames
    ) {
        let key = sweptKey(for: container)
        guard !defaults.bool(forKey: key) else { return }
        do {
            let onDisk = try photosOnDisk()
            // In a context of its own: when the save fails, the deletes go
            // with it. Pending in the main context they would go out with
            // its next save, and taking them back there ends the process
            // on iOS 17 (seen on 17.2).
            let outcome = try sweep(in: ModelContext(container), photoExists: onDisk.contains)
            defaults.set(true, forKey: key)
            logger.notice("Orphaned entries: \(outcome.deleted, privacy: .public) deleted, \(outcome.kept, privacy: .public) left")
        } catch {
            logger.error("Sweeping orphaned entries failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
