import Foundation

/// The figures of one place, as its card and its screen show them.
struct PlaceSummary: Equatable {
    let visitCount: Int
    let totalMinutes: Int
    let lastArrival: Date?
    let entryCount: Int
    let photoCount: Int

    init(_ place: Place, now: Date = Date()) {
        var visitCount = 0
        var totalMinutes = 0
        var lastArrival: Date?
        // Live ones only: this can be drawn between a delete and its save.
        for visit in place.visits where visit.isLive {
            visitCount += 1
            totalMinutes += visit.effectiveDurationMinutes(cappedAt: nil, now: now)
            if lastArrival.map({ visit.arrivalDate > $0 }) ?? true {
                lastArrival = visit.arrivalDate
            }
        }
        var entryCount = 0
        var photoCount = 0
        for entry in place.journalEntries where entry.isLive {
            entryCount += 1
            photoCount += entry.photoAssetIdentifiers.count
        }
        self.visitCount = visitCount
        self.totalMinutes = totalMinutes
        self.lastArrival = lastArrival
        self.entryCount = entryCount
        self.photoCount = photoCount
    }

    /// The same rule as the pin and the list row: heat follows the visits.
    var heat: FlameIntensity {
        FlameIntensity(visitCount: visitCount)
    }
}
