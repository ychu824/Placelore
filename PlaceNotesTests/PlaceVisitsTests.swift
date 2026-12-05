import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class PlaceVisitsTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUp() {
        super.setUp()
        container = try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    override func tearDown() {
        container = nil
        super.tearDown()
    }

    /// Thursday, May 28, 2026, 20:26 UTC.
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let utc = TimeZone(identifier: "UTC")!
    private let en = Locale(identifier: "en_US")

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    private func makePlace() -> Place {
        let place = Place(name: "Golden Gate Park", latitude: 37.77, longitude: -122.48)
        context.insert(place)
        return place
    }

    @discardableResult
    private func addStay(to place: Place, hoursAgo: Double, minutes: Double?) -> Visit {
        let arrival = now.addingTimeInterval(-hoursAgo * 3600)
        let visit = Visit(arrivalDate: arrival, departureDate: minutes.map { arrival.addingTimeInterval($0 * 60) }, place: place)
        context.insert(visit)
        return visit
    }

    private func line(_ visit: Visit, at moment: Date? = nil) throws -> String {
        PlaceVisits.whenText(for: visit, now: moment ?? now, locale: en, timeZone: utc, bundle: try bundle("en"))
    }

    private func row(_ visit: Visit, at moment: Date? = nil) throws -> PlaceVisitLine {
        try XCTUnwrap(
            PlaceVisits.line(for: visit, now: moment ?? now, locale: en, timeZone: utc, bundle: try bundle("en"))
        )
    }

    // MARK: - The row

    /// "Wed, May 27 · 4:26 – 5:56 PM" and "1h 30m" are read aloud with the
    /// dot, the letters, and "Wed" as the voice pleases.
    func testTheRowOfAStayIsSpokenInWholeWords() throws {
        let place = makePlace()
        let stay = addStay(to: place, hoursAgo: 28, minutes: 90)

        let row = try row(stay)

        XCTAssertEqual(row.when, try line(stay))
        XCTAssertTrue(row.spokenWhen.hasPrefix("Wednesday, May 27, 4:26"), row.spokenWhen)
        XCTAssertTrue(row.spokenWhen.contains("5:56"), row.spokenWhen)
        XCTAssertFalse(row.spokenWhen.contains("·"), row.spokenWhen)
        XCTAssertEqual(row.length, "1h 30m")
        XCTAssertEqual(row.spokenLength, "1 hour, 30 minutes")
        XCTAssertFalse(row.isOpen)
    }

    /// Two hundred days back is November 9, 2025: less than a year, and
    /// another year.
    func testTheRowOfAStayOfAnotherYearIsSpokenWithItsMonthInFull() throws {
        let place = makePlace()
        let stay = addStay(to: place, hoursAgo: 24 * 200, minutes: 30)

        let row = try row(stay)

        XCTAssertTrue(row.when.hasPrefix("Nov 9, 2025 · "), row.when)
        XCTAssertTrue(row.spokenWhen.hasPrefix("November 9, 2025, 8:26"), row.spokenWhen)
    }

    func testTheRowOfAStayThatEndsOnAnotherDayIsSpokenWithBothMonthsInFull() throws {
        let place = makePlace()
        let stay = addStay(to: place, hoursAgo: 24 * 200, minutes: 600)

        let row = try row(stay)

        XCTAssertEqual(row.when, try line(stay))
        XCTAssertTrue(row.when.contains("Nov 9, 2025"), row.when)
        XCTAssertTrue(row.when.contains("Nov 10, 2025"), row.when)
        XCTAssertTrue(row.spokenWhen.contains("November 9, 2025"), row.spokenWhen)
        XCTAssertTrue(row.spokenWhen.contains("November 10, 2025"), row.spokenWhen)
        XCTAssertFalse(row.spokenWhen.contains("·"), row.spokenWhen)
    }

    func testTheRowOfAStayStillOpenIsSpokenSinceItsArrival() throws {
        let place = makePlace()
        let stay = addStay(to: place, hoursAgo: 2, minutes: nil)

        let row = try row(stay)

        XCTAssertTrue(row.spokenWhen.hasPrefix("Thursday, May 28, since 6:26"), row.spokenWhen)
        XCTAssertTrue(row.spokenWhen.hasSuffix("PM"), row.spokenWhen)
        XCTAssertEqual(row.length, "2h")
        XCTAssertEqual(row.spokenLength, "2 hours")
        XCTAssertTrue(row.isOpen)
    }

    /// Its length would read "0m", and be written again by the minute for
    /// good.
    func testTheRowOfAStayTheTrackerLostHasNoLength() throws {
        let place = makePlace()
        let stay = addStay(to: place, hoursAgo: 80, minutes: nil)

        let row = try row(stay)

        XCTAssertNil(row.length)
        XCTAssertNil(row.spokenLength)
        XCTAssertFalse(row.isOpen)
        XCTAssertTrue(row.spokenWhen.hasPrefix("Monday, May 25, 12:26"), row.spokenWhen)
        XCTAssertFalse(row.spokenWhen.contains("since"), row.spokenWhen)
    }

    /// Two days: `Visit.openStayMaximumAge`.
    func testAStayIsOpenForTwoDaysAndLostAfterThem() throws {
        let place = makePlace()
        let open = try row(addStay(to: place, hoursAgo: 47, minutes: nil))
        let lost = try row(addStay(to: place, hoursAgo: 49, minutes: nil))

        XCTAssertTrue(open.isOpen)
        XCTAssertTrue(open.when.contains("since"), open.when)
        XCTAssertEqual(open.length, "47h")
        XCTAssertFalse(lost.isOpen)
        XCTAssertFalse(lost.when.contains("since"), lost.when)
        XCTAssertNil(lost.length)
    }

    func testTheRowOfAStayThatEndedAsItBeganIsWrittenByItsArrivalAlone() throws {
        let place = makePlace()
        let stay = addStay(to: place, hoursAgo: 28, minutes: 0)

        let row = try row(stay)

        XCTAssertTrue(row.when.hasPrefix("Wed, May 27 · 4:26"), row.when)
        XCTAssertTrue(row.when.hasSuffix("PM"), row.when)
        XCTAssertFalse(row.when.contains("–"), row.when)
        XCTAssertEqual(row.length, "0m")
    }

    func testTheRowIsSpokenInChinese() throws {
        let place = makePlace()
        let stay = addStay(to: place, hoursAgo: 28, minutes: 90)

        let row = try XCTUnwrap(PlaceVisits.line(
            for: stay, now: now, locale: Locale(identifier: "zh_Hans_CN"), timeZone: utc, bundle: try bundle("zh-Hans")
        ))

        XCTAssertTrue(row.spokenWhen.contains("5月27日"), row.spokenWhen)
        XCTAssertTrue(row.spokenWhen.contains("星期三"), row.spokenWhen)
        XCTAssertFalse(row.spokenWhen.contains("·"), row.spokenWhen)
        XCTAssertTrue(row.spokenLength?.contains("小时") == true, row.spokenLength ?? "nil")
    }

    /// A row is drawn again before its list has let go of a deleted stay,
    /// and an open one by the minute.
    func testThereIsNoRowOnceTheStayIsDeleted() throws {
        let place = makePlace()
        let stay = addStay(to: place, hoursAgo: 28, minutes: 90)
        try context.save()

        context.delete(stay)
        XCTAssertNil(PlaceVisits.line(for: stay, now: now, locale: en, timeZone: utc, bundle: try bundle("en")))

        try context.save()
        XCTAssertNil(PlaceVisits.line(for: stay, now: now, locale: en, timeZone: utc, bundle: try bundle("en")))
    }

    // MARK: - Order

    func testStaysRunNewestFirst() {
        let place = makePlace()
        let middle = addStay(to: place, hoursAgo: 48, minutes: 30)
        let oldest = addStay(to: place, hoursAgo: 72, minutes: 30)
        let newest = addStay(to: place, hoursAgo: 24, minutes: 30)
        // Arrived before the newest, and left after it.
        let long = addStay(to: place, hoursAgo: 30, minutes: 20 * 60)

        XCTAssertEqual(
            PlaceVisits.newestFirst(of: place).map(\.arrivalDate),
            [newest, long, middle, oldest].map(\.arrivalDate)
        )
    }

    /// The screen can be drawn between a delete and the save that follows it.
    func testAStayBeingDeletedIsLeftOut() throws {
        let place = makePlace()
        let kept = addStay(to: place, hoursAgo: 48, minutes: 30)
        let going = addStay(to: place, hoursAgo: 24, minutes: 30)
        try context.save()

        context.delete(going)

        XCTAssertEqual(PlaceVisits.newestFirst(of: place).map(\.arrivalDate), [kept.arrivalDate])
    }

    func testAPlaceWithoutStaysHasNone() {
        XCTAssertTrue(PlaceVisits.newestFirst(of: makePlace()).isEmpty)
    }

    // MARK: - The line of one stay

    func testAStayOfThisYearIsWrittenWithItsWeekdayAndItsTimes() throws {
        let place = makePlace()
        // Wednesday, May 27, 16:26 to 17:56.
        let text = try line(addStay(to: place, hoursAgo: 28, minutes: 90))

        XCTAssertTrue(text.hasPrefix("Wed, May 27 · "), text)
        XCTAssertTrue(text.contains("4:26"), text)
        XCTAssertTrue(text.contains("5:56"), text)
        XCTAssertTrue(text.hasSuffix("PM"), text)
        XCTAssertFalse(text.contains("2026"), text)
        XCTAssertEqual(text.components(separatedBy: "May 27").count, 2, text)
        let first = try XCTUnwrap(text.range(of: "4:26"))
        let second = try XCTUnwrap(text.range(of: "5:56"))
        XCTAssertLessThan(first.lowerBound, second.lowerBound, text)
    }

    /// A day old, and of another year.
    func testADayOfLastYearSeenOnNewYearsDayNamesItsYear() throws {
        let place = makePlace()
        // December 31, 2025 and January 1, 2026, both at 12:00 UTC.
        let arrival = Date(timeIntervalSince1970: 1_767_182_400)
        let stay = Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(1800), place: place)
        context.insert(stay)

        let text = try line(stay, at: Date(timeIntervalSince1970: 1_767_268_800))

        XCTAssertTrue(text.hasPrefix("Dec 31, 2025 · 12:00"), text)
    }

    /// "Wed, May 27" would read as this year's.
    func testAStayOfAnotherYearNamesTheYear() throws {
        let place = makePlace()
        let stay = addStay(to: place, hoursAgo: 28, minutes: 90)

        let text = try line(stay, at: now.addingTimeInterval(365 * 86_400))

        XCTAssertTrue(text.hasPrefix("May 27, 2026 · "), text)
        XCTAssertTrue(text.contains("4:26"), text)
        XCTAssertTrue(text.contains("5:56"), text)
        XCTAssertFalse(text.contains("Wed"), text)
    }

    func testAStayThatEndsOnAnotherDayNamesBothDays() throws {
        let place = makePlace()
        // Wednesday, May 27, 23:10 to Thursday, May 28, 07:05.
        let arrival = now.addingTimeInterval(-(21 * 3600 + 16 * 60 + 40))
        let stay = Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(475 * 60), place: place)
        context.insert(stay)

        let text = try line(stay)

        XCTAssertTrue(text.contains("May 27"), text)
        XCTAssertTrue(text.contains("May 28"), text)
        XCTAssertTrue(text.contains("11:10"), text)
        XCTAssertTrue(text.contains("7:05"), text)
        XCTAssertFalse(text.contains("2026"), text)
    }

    /// The device's own zone must not decide it.
    func testWhetherAStayEndsOnAnotherDayIsReadInTheGivenTimeZone() throws {
        let place = makePlace()
        let pacific = TimeZone(identifier: "America/Los_Angeles")!
        // May 27, 23:30 to May 28, 00:30 UTC: one afternoon in Los Angeles.
        let overUTCMidnight = addStay(to: place, hoursAgo: 20 + 56.0 / 60, minutes: 60)
        // May 28, 06:30 to 07:30 UTC: over midnight in Los Angeles.
        let overPacificMidnight = addStay(to: place, hoursAgo: 13 + 56.0 / 60, minutes: 60)
        func text(_ stay: Visit, _ zone: TimeZone) throws -> String {
            PlaceVisits.whenText(for: stay, now: now, locale: en, timeZone: zone, bundle: try bundle("en"))
        }
        let first = (utc: try text(overUTCMidnight, utc), pacific: try text(overUTCMidnight, pacific))
        let second = (utc: try text(overPacificMidnight, utc), pacific: try text(overPacificMidnight, pacific))

        XCTAssertTrue(first.utc.contains("May 28"), first.utc)
        XCTAssertTrue(first.pacific.hasPrefix("Wed, May 27 · 4:30"), first.pacific)
        XCTAssertFalse(first.pacific.contains("May 28"), first.pacific)
        XCTAssertTrue(second.utc.hasPrefix("Thu, May 28 · 6:30"), second.utc)
        XCTAssertTrue(second.pacific.contains("May 27"), second.pacific)
        XCTAssertTrue(second.pacific.contains("May 28"), second.pacific)
    }

    func testAStayStillOpenIsWrittenSinceItsArrival() throws {
        let place = makePlace()
        let text = try line(addStay(to: place, hoursAgo: 2, minutes: nil))

        XCTAssertTrue(text.hasPrefix("Thu, May 28 · since 6:26"), text)
        XCTAssertTrue(text.hasSuffix("PM"), text)
    }

    /// One the tracker lost: nobody is there "since" three days ago.
    func testAStayNeverClosedAndLongPastIsWrittenByItsArrivalAlone() throws {
        let place = makePlace()
        let text = try line(addStay(to: place, hoursAgo: 72, minutes: nil))

        XCTAssertTrue(text.hasPrefix("Mon, May 25 · 8:26"), text)
        XCTAssertTrue(text.hasSuffix("PM"), text)
        XCTAssertFalse(text.contains("since"), text)
    }

    func testTheLineIsWrittenInChinese() throws {
        let place = makePlace()
        let chinese = Locale(identifier: "zh_Hans_CN")
        let closed = PlaceVisits.whenText(
            for: addStay(to: place, hoursAgo: 28, minutes: 90),
            now: now, locale: chinese, timeZone: utc, bundle: try bundle("zh-Hans")
        )
        let open = PlaceVisits.whenText(
            for: addStay(to: place, hoursAgo: 2, minutes: nil),
            now: now, locale: chinese, timeZone: utc, bundle: try bundle("zh-Hans")
        )

        XCTAssertTrue(closed.contains("5月27日"), closed)
        XCTAssertTrue(closed.contains("周三"), closed)
        XCTAssertTrue(closed.contains("16:26"), closed)
        XCTAssertTrue(closed.contains("17:56"), closed)
        XCTAssertTrue(open.contains("自 18:26 起"), open)
    }

    func testAStayThatEndsOnAnotherDayIsWrittenInChinese() throws {
        let place = makePlace()
        // Wednesday, May 27, 23:10 to Thursday, May 28, 07:05.
        let arrival = now.addingTimeInterval(-(21 * 3600 + 16 * 60 + 40))
        let stay = Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(475 * 60), place: place)
        context.insert(stay)

        let text = PlaceVisits.whenText(
            for: stay, now: now, locale: Locale(identifier: "zh_Hans_CN"), timeZone: utc, bundle: try bundle("zh-Hans")
        )

        XCTAssertTrue(text.contains("5月27日"), text)
        XCTAssertTrue(text.contains("5月28日"), text)
    }

    // MARK: - Years

    func testStaysAreGroupedByYearNewestFirst() {
        let place = makePlace()
        let thisYear = addStay(to: place, hoursAgo: 24, minutes: 30)
        let earlierThisYear = addStay(to: place, hoursAgo: 24 * 30, minutes: 30)
        let lastYear = addStay(to: place, hoursAgo: 24 * 200, minutes: 30)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc

        let years = PlaceVisits.byYear(PlaceVisits.newestFirst(of: place), calendar: calendar, locale: en)

        XCTAssertEqual(years.map(\.title), ["2026", "2025"])
        XCTAssertEqual(years.first?.visits.map(\.arrivalDate), [thisYear, earlierThisYear].map(\.arrivalDate))
        XCTAssertEqual(years.last?.visits.map(\.arrivalDate), [lastYear.arrivalDate])
        XCTAssertEqual(Set(years.map(\.id)).count, 2)
    }

    func testTheYearOfAStayIsReadInTheCalendarsTimeZone() {
        let place = makePlace()
        // January 1, 2026, 05:00 UTC is still December 31, 2025 in Los Angeles.
        let arrival = Date(timeIntervalSince1970: 1_767_243_600)
        context.insert(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(1800), place: place))
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = utc
        var pacific = Calendar(identifier: .gregorian)
        pacific.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let stays = PlaceVisits.newestFirst(of: place)

        XCTAssertEqual(PlaceVisits.byYear(stays, calendar: utcCalendar, locale: en).map(\.title), ["2026"])
        XCTAssertEqual(PlaceVisits.byYear(stays, calendar: pacific, locale: en).map(\.title), ["2025"])
    }

    /// The device's own zone must not decide the groups either.
    func testTwoStaysAroundNewYearAreGroupedInTheCalendarsTimeZone() {
        let place = makePlace()
        // January 1, 2026, 05:00 UTC and December 31, 2025, 20:00 UTC: both
        // December 31 in Los Angeles.
        for arrival in [1_767_243_600.0, 1_767_211_200.0].map(Date.init(timeIntervalSince1970:)) {
            context.insert(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(1800), place: place))
        }
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = utc
        var pacific = Calendar(identifier: .gregorian)
        pacific.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let stays = PlaceVisits.newestFirst(of: place)

        XCTAssertEqual(PlaceVisits.byYear(stays, calendar: utcCalendar, locale: en).map(\.title), ["2026", "2025"])
        XCTAssertEqual(PlaceVisits.byYear(stays, calendar: pacific, locale: en).map(\.visits.count), [2])
    }

    /// Heisei 2 and Reiwa 2 are thirty years apart.
    func testTwoErasWithTheSameYearNumberAreTwoGroups() {
        let place = makePlace()
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = utc
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = utc
        for year in [1990, 2020] {
            let arrival = gregorian.date(from: DateComponents(year: year, month: 6, day: 1, hour: 12))!
            context.insert(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(1800), place: place))
        }

        let years = PlaceVisits.byYear(PlaceVisits.newestFirst(of: place), calendar: japanese, locale: en)

        XCTAssertEqual(years.map(\.visits.count), [1, 1])
        XCTAssertEqual(Set(years.map(\.id)).count, 2)
    }
}
