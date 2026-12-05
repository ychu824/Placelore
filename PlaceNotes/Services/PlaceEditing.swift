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

    /// What the delete takes with it, said before it is done: the stays, and
    /// the notes and photos that go with the place.
    static func deleteMessage(
        name: String,
        visitCount: Int,
        noteCount: Int,
        photoCount: Int,
        bundle: Bundle = .main
    ) -> String {
        var counts: [String] = []
        if noteCount > 0 { counts.append(String(localized: "\(noteCount) notes", bundle: bundle)) }
        if photoCount > 0 { counts.append(String(localized: "\(photoCount) photos", bundle: bundle)) }
        let extras: String? = switch counts.count {
        case 0: nil
        case 1: counts[0]
        default: String(localized: "\(counts[0]) and \(counts[1])", bundle: bundle)
        }
        // Whole sentences per case: how two of them are joined is not the
        // same in every language.
        switch (visitCount > 0, extras) {
        case (true, nil):
            return String(localized: "Delete \"\(name)\" and all \(visitCount) recorded visits? This cannot be undone.", bundle: bundle)
        case (true, let extras?):
            return String(localized: "Delete \"\(name)\" and all \(visitCount) recorded visits? \(extras) will be deleted too. This cannot be undone.", bundle: bundle)
        case (false, nil):
            return String(localized: "Delete \"\(name)\"? This cannot be undone.", bundle: bundle)
        case (false, let extras?):
            return String(localized: "Delete \"\(name)\"? \(extras) will be deleted too. This cannot be undone.", bundle: bundle)
        }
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
