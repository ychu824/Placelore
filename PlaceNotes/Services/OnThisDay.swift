import Foundation

struct OnThisDayPick: Equatable {
    let visit: Visit
    let yearsAgo: Int
}

/// What the card shows, read from the stay in one place. The card is handed
/// values: it is drawn once more after its stay is deleted, and reads
/// nothing of it then.
struct OnThisDayContent: Equatable {
    let placeName: String
    let yearsAgo: Int
    let note: StayNote?
    /// When the stay was and how long: shown of one nothing was written about.
    let fallbackLine: String
    let spokenFallbackLine: String
    let photo: String?
}

/// The stay of an earlier year that the journal shows on its day.
enum OnThisDay {
    static func content(
        of pick: OnThisDayPick,
        now: Date = Date(),
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        bundle: Bundle = .main
    ) -> OnThisDayContent? {
        guard let place = place(of: pick) else { return nil }
        let visit = pick.visit
        return OnThisDayContent(
            placeName: place.displayName,
            yearsAgo: pick.yearsAgo,
            note: StayEntries.note(for: visit, now: now),
            fallbackLine: fallbackLine(for: visit, locale: locale, timeZone: timeZone, bundle: bundle),
            spokenFallbackLine: spokenFallbackLine(for: visit, locale: locale, timeZone: timeZone),
            photo: StayEntries.firstPhoto(for: visit, now: now)
        )
    }

    /// The place the card opens; none once the stay or the place is deleted.
    static func place(of pick: OnThisDayPick) -> Place? {
        guard pick.visit.isLive, let place = pick.visit.place, place.isLive else { return nil }
        return place
    }

    /// One with photos before one with text before any other; among equals
    /// the most recent.
    static func pick(from visits: [Visit], on reference: Date, calendar: Calendar = .current) -> OnThisDayPick? {
        let today = calendar.startOfDay(for: reference)
        let wanted = calendar.dateComponents([.month, .day, .isLeapMonth], from: today)
        // A day that began an hour late, the clocks going forward at
        // midnight, is an hour short of a year before the same day.
        let midday = today.addingTimeInterval(12 * 3600)

        let candidates = visits.compactMap { visit -> (pick: OnThisDayPick, rank: Int)? in
            guard visit.isLive, let place = visit.place, place.isLive else { return nil }
            let day = calendar.startOfDay(for: visit.arrivalDate)
            let found = calendar.dateComponents([.month, .day, .isLeapMonth], from: day)
            guard found.month == wanted.month,
                  found.day == wanted.day,
                  (found.isLeapMonth ?? false) == (wanted.isLeapMonth ?? false) else { return nil }
            // Counted, not subtracted: not every calendar numbers its years.
            guard let yearsAgo = calendar.dateComponents([.year], from: day, to: midday).year, yearsAgo >= 1 else {
                return nil
            }
            return (OnThisDayPick(visit: visit, yearsAgo: yearsAgo), rank(of: visit, now: reference))
        }

        return candidates.max { first, second in
            if first.rank != second.rank { return first.rank < second.rank }
            if first.pick.yearsAgo != second.pick.yearsAgo { return first.pick.yearsAgo > second.pick.yearsAgo }
            return first.pick.visit.arrivalDate < second.pick.visit.arrivalDate
        }?.pick
    }

    static func yearsAgoText(_ yearsAgo: Int, bundle: Bundle = .main) -> String {
        String(localized: "\(yearsAgo) years ago", bundle: bundle)
    }

    /// What the card says of a stay nothing was written about.
    static func fallbackLine(
        for visit: Visit,
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        bundle: Bundle = .main
    ) -> String {
        let time = DateText.time(visit.arrivalDate, locale: locale, timeZone: timeZone)
        // A stay the tracker lost has no length to tell.
        let minutes = visit.durationMinutes
        guard minutes > 0 else { return time }
        return "\(time) · \(DurationText.short(minutes: minutes, bundle: bundle))"
    }

    /// The same line for VoiceOver, which reads the dot and "1h 12m" out.
    static func spokenFallbackLine(
        for visit: Visit,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let time = DateText.time(visit.arrivalDate, locale: locale, timeZone: timeZone)
        let minutes = visit.durationMinutes
        guard minutes > 0 else { return time }
        return "\(time), \(DurationText.spoken(minutes: minutes, locale: locale))"
    }

    private static func rank(of visit: Visit, now: Date) -> Int {
        guard let note = StayEntries.note(for: visit, now: now) else { return 0 }
        return note.photoCount > 0 ? 2 : 1
    }
}
