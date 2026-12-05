import Foundation
import SwiftData
import os

/// What the list's swipe actions, the map and the place screen all do to a
/// place, so that none of them forgets a step.
enum PlaceEditing {
    private static let logger = Logger(subsystem: "dev.placelore.app", category: "PlaceEditing")

    static func nickname(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// The name the place was found under is no nickname: saving it, or the
    /// field left as it opened, sets none.
    @MainActor
    static func rename(_ place: Place, to text: String, in context: ModelContext) {
        guard let typed = nickname(from: text) else { return }
        let nickname = typed == place.name ? nil : typed
        guard nickname != place.nickname else { return }
        place.nickname = nickname
        save(context, after: "rename")
    }

    @MainActor
    static func resetName(of place: Place, in context: ModelContext) {
        place.nickname = nil
        save(context, after: "name reset")
    }

    @MainActor
    static func delete(_ place: Place, in context: ModelContext) {
        ModelDeletion.delete(place, in: context)
        save(context, after: "delete")
    }

    @MainActor
    private static func save(_ context: ModelContext, after change: String) {
        do {
            try context.save()
        } catch {
            logger.error("Saving after a place \(change, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
