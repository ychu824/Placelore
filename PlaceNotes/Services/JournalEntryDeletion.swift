import Foundation
import SwiftData

/// Deleting a JournalEntry leaves its photo files on disk: remove an entry
/// through here. A stay or a place goes through `ModelDeletion`.
enum JournalEntryDeletion {

    @MainActor
    static func delete(_ entry: JournalEntry, in context: ModelContext) {
        for filename in entry.photoAssetIdentifiers {
            PhotoStorage.deleteImage(filename: filename)
        }
        context.delete(entry)
    }
}
