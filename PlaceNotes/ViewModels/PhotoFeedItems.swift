import Foundation
import SwiftData

struct PhotoFeedItem: Identifiable, Equatable {
    let id: String
    let filename: String
    let entryID: PersistentIdentifier
    let placeID: PersistentIdentifier?
    let date: Date
}

enum PhotoFeedItems {
    /// Flattens a list of `JournalEntry` into per-photo items, preserving the
    /// input order of entries and the order of `photoAssetIdentifiers` within
    /// each entry. Entries with no photos are skipped.
    static func flatten(_ entries: [JournalEntry]) -> [PhotoFeedItem] {
        entries.flatMap { entry -> [PhotoFeedItem] in
            entry.photoAssetIdentifiers.map { filename in
                PhotoFeedItem(
                    id: filename,
                    filename: filename,
                    entryID: entry.persistentModelID,
                    placeID: entry.place?.persistentModelID,
                    date: entry.date
                )
            }
        }
    }
}
