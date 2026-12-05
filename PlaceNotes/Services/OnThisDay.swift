import Foundation

struct OnThisDayPick: Equatable {
    let visit: Visit
    let yearsAgo: Int
}

/// The stay of an earlier year that the journal shows on its day.
enum OnThisDay {
    /// One with photos before one with text before any other; among equals
    /// the most recent.
    static func pick(from visits: [Visit], on reference: Date, calendar: Calendar = .current) -> OnThisDayPick? {
        let today = calendar.startOfDay(for: reference)
        let wanted = calendar.dateComponents([.month, .day], from: today)

        let candidates = visits.compactMap { visit -> (pick: OnThisDayPick, rank: Int)? in
            guard visit.isLive, let place = visit.place, place.isLive else { return nil }
            let day = calendar.startOfDay(for: visit.arrivalDate)
            let found = calendar.dateComponents([.month, .day], from: day)
            guard found.month == wanted.month,
                  found.day == wanted.day,
                  (found.isLeapMonth ?? false) == (wanted.isLeapMonth ?? false) else { return nil }
            // Counted, not subtracted: not every calendar numbers its years.
            guard let yearsAgo = calendar.dateComponents([.year], from: day, to: today).year, yearsAgo >= 1 else {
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

    static func eyebrow(yearsAgo: Int, bundle: Bundle = .main) -> String {
        String(localized: "On this day · \(yearsAgo) years ago", bundle: bundle)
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

    private static func rank(of visit: Visit, now: Date) -> Int {
        guard let note = StayEntries.note(for: visit, now: now) else { return 0 }
        return note.photoCount > 0 ? 2 : 1
    }
}
