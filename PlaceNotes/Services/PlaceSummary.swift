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

    /// With its year once it is not this year's: "Nov 9" would read as the
    /// last one.
    func lastVisitText(now: Date = Date(), locale: Locale = .current, timeZone: TimeZone = .current) -> String? {
        guard let lastArrival else { return nil }
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        return calendar.isDate(lastArrival, equalTo: now, toGranularity: .year)
            ? DateText.monthDay(lastArrival, locale: locale, timeZone: timeZone)
            : DateText.monthYear(lastArrival, locale: locale, timeZone: timeZone)
    }

    func detailLine(
        now: Date = Date(),
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        bundle: Bundle = .main
    ) -> String? {
        guard let lastVisit = lastVisitText(now: now, locale: locale, timeZone: timeZone) else { return nil }
        let total = DurationText.short(minutes: totalMinutes, bundle: bundle)
        return String(localized: "\(total) total · last visit \(lastVisit)", bundle: bundle)
    }

    func journalCountsText(bundle: Bundle = .main) -> String? {
        guard entryCount > 0 else { return nil }
        let notes = String(localized: "\(entryCount) notes", bundle: bundle)
        guard photoCount > 0 else { return notes }
        return notes + " · " + String(localized: "\(photoCount) photos", bundle: bundle)
    }

    /// The same rule as the pin and the list row: heat follows the visits.
    var heat: FlameIntensity {
        FlameIntensity(visitCount: visitCount)
    }
}
