import Foundation
import SwiftData

/// A lightweight alternative place candidate stored as JSON on a Visit.
struct PlaceCandidate: Codable, Identifiable {
    var id: UUID = UUID()
    let name: String
    let latitude: Double
    let longitude: Double
    let category: String?
    let city: String?
    let state: String?
    let distanceMeters: Double
}

@Model
final class Visit {
    var id: UUID
    var arrivalDate: Date
    var departureDate: Date?
    var place: Place?

    /// JSON-encoded array of PlaceCandidate — the runner-up places from POI search.
    var alternativePlacesData: Data?

    /// How confidently this visit was resolved to a place.
    var confidenceRaw: String?

    /// Median horizontal accuracy of samples collected during the stay (meters).
    var medianAccuracyMeters: Double?

    /// True for visits created via the first-tab shutter button.
    /// Quick captures are short by design and bypass the logbook's minStayMinutes filter.
    var isQuickCapture: Bool = false

    /// True once the user has explicitly confirmed the place (or picked an alternative).
    /// Used to dim the "Not the right place?" affordance after a deliberate choice.
    var placeConfirmed: Bool = false

    /// Journal entries explicitly tied to this visit. Quick-capture creates one;
    /// dwell-recorded visits start empty. Cascade-deletes when the visit is removed.
    @Relationship(deleteRule: .cascade, inverse: \JournalEntry.visit)
    var journalEntries: [JournalEntry] = []

    var confidence: PlaceConfidence {
        get { PlaceConfidence(rawValue: confidenceRaw ?? "") ?? .medium }
        set { confidenceRaw = newValue.rawValue }
    }

    var alternativePlaces: [PlaceCandidate] {
        get {
            guard let data = alternativePlacesData else { return [] }
            return (try? JSONDecoder().decode([PlaceCandidate].self, from: data)) ?? []
        }
        set {
            alternativePlacesData = try? JSONEncoder().encode(newValue)
        }
    }

    var durationMinutes: Int {
        effectiveDurationMinutes(cappedAt: nil)
    }

    /// A stay still open after this long was never closed: the tracker lost it.
    static let openStayMaximumAge: TimeInterval = 48 * 3600

    /// A stay still open lasts until `now`, across midnight too: it is where
    /// the person slept. One the tracker lost counts for nothing. Pass the
    /// next visit's `arrivalDate` as `cap` when there is one; the stay had
    /// ended by then.
    func effectiveDurationMinutes(cappedAt cap: Date?, now: Date = Date()) -> Int {
        let end: Date
        if let departureDate {
            end = departureDate
        } else if let cap {
            end = cap
        } else if now.timeIntervalSince(arrivalDate) < Self.openStayMaximumAge {
            end = now
        } else {
            return 0
        }
        return max(0, Int(end.timeIntervalSince(arrivalDate) / 60))
    }

    var durationString: String {
        DurationText.short(minutes: durationMinutes)
    }

    func effectiveDurationString(cappedAt cap: Date?, now: Date = Date()) -> String {
        DurationText.short(minutes: effectiveDurationMinutes(cappedAt: cap, now: now))
    }

    var timeOfDay: TimeOfDay {
        let hour = Calendar.current.component(.hour, from: arrivalDate)
        switch hour {
        case 5..<12: return .morning
        case 12..<17: return .afternoon
        case 17..<21: return .evening
        default: return .night
        }
    }

    var isActive: Bool {
        departureDate == nil
    }

    init(arrivalDate: Date, departureDate: Date? = nil, place: Place? = nil) {
        self.id = UUID()
        self.arrivalDate = arrivalDate
        self.departureDate = departureDate
        self.place = place
    }

    /// Reassigns the visit and carries its journal entries along. Entries left
    /// on the old place would show up there and be cascade-deleted with it.
    ///
    /// Pass `old` when the visit was already taken off its old place's list:
    /// that empties `place`, and the entries filed at the old place could no
    /// longer be told from ones filed elsewhere.
    func movePlace(to newPlace: Place, from old: Place? = nil) {
        let previous = old ?? place
        place = newPlace
        for entry in journalEntries where entry.place == nil || entry.place?.id == previous?.id {
            entry.place = newPlace
        }
    }
}

enum TimeOfDay: String, CaseIterable, Codable {
    case morning = "Morning"
    case afternoon = "Afternoon"
    case evening = "Evening"
    case night = "Night"

    var localizedName: String {
        switch self {
        case .morning:   return String(localized: "Morning")
        case .afternoon: return String(localized: "Afternoon")
        case .evening:   return String(localized: "Evening")
        case .night:     return String(localized: "Night")
        }
    }
}

/// Confidence level for how reliably a visit was resolved to a place.
/// - high: Good accuracy, long dwell, one clear POI nearby.
/// - medium: Decent address, multiple nearby businesses.
/// - low: Noisy location or no reliable POI — shows address fallback.
enum PlaceConfidence: String, Codable, CaseIterable {
    case high = "High"
    case medium = "Medium"
    case low = "Low"
}
