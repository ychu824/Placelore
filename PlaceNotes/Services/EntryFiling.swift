import Foundation
import SwiftData
import os

/// An entry tied to a stay is filed at the stay's place. Correcting a
/// stay's place used to move the stay and leave its entries behind: they
/// went on being listed at the old place, and a photo's "go to place"
/// opened it.
enum EntryFiling {
    private static let logger = Logger(subsystem: "dev.placelore.app", category: "EntryFiling")

    static func repairedKey(for container: ModelContainer) -> String {
        StoreMark.key("entriesRefiledWithStays", for: container)
    }

    /// Files every entry that is tied to a stay at the stay's place.
    /// Returns how many were moved.
    @MainActor
    @discardableResult
    static func refileWithStays(in context: ModelContext) throws -> Int {
        var moved = 0
        for entry in try context.fetch(FetchDescriptor<JournalEntry>()) {
            guard let stay = entry.visit, stay.isLive,
                  let place = stay.place, place.isLive,
                  entry.place !== place else { continue }
            entry.place = place
            moved += 1
        }
        if moved > 0 {
            try context.save()
        }
        return moved
    }

    /// Nothing files an entry apart from its stay any more, so once is
    /// enough. A failed run is tried again at the next launch.
    @MainActor
    static func repairOnce(in context: ModelContext, defaults: UserDefaults = .standard) {
        let key = repairedKey(for: context.container)
        guard !defaults.bool(forKey: key) else { return }
        do {
            let moved = try refileWithStays(in: context)
            defaults.set(true, forKey: key)
            logger.notice("Entries refiled with their stays: \(moved, privacy: .public)")
        } catch {
            logger.error("Refiling entries with their stays failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
