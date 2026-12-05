import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class OnThisDayTests: XCTestCase {

    private var container: ModelContainer!
    private var place: Place!
    private var calendar: Calendar!

    override func setUp() {
        super.setUp()
        container = try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        place = Place(name: "Park", latitude: 37.77, longitude: -122.42)
        container.mainContext.insert(place)
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    }

    override func tearDown() {
        place = nil
        container = nil
        calendar = nil
        super.tearDown()
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private var today: Date { date(2026, 12, 5) }

    @discardableResult
    private func makeStay(at arrival: Date, minutes: Int = 60, in place: Place? = nil) -> Visit {
        let home = place ?? self.place!
        let stay = Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(TimeInterval(minutes * 60)), place: home)
        home.visits.append(stay)
        return stay
    }

    @discardableResult
    private func makeEntry(body: String = "", photos: [String] = [], at date: Date, tiedTo stay: Visit? = nil) -> JournalEntry {
        let entry = JournalEntry(body: body, date: date, photoAssetIdentifiers: photos)
        container.mainContext.insert(entry)
        place.journalEntries.append(entry)
        stay?.journalEntries.append(entry)
        return entry
    }

    private func pick(on reference: Date? = nil, calendar: Calendar? = nil) -> OnThisDayPick? {
        OnThisDay.pick(from: place.visits, on: reference ?? today, calendar: calendar ?? self.calendar)
    }

    func testNothingOnTheDayIsNoPick() {
        makeStay(at: date(2025, 12, 4))
        makeStay(at: date(2025, 12, 6))
        makeStay(at: date(2025, 11, 5))

        XCTAssertNil(pick())
    }

    func testAStayOfTodayIsNoPick() {
        makeStay(at: date(2026, 12, 5, 9))

        XCTAssertNil(pick())
    }

    func testAStayOfTheSameDayLastYearIsPickedAsOneYearAgo() {
        let stay = makeStay(at: date(2025, 12, 5, 9, 42))

        XCTAssertEqual(pick(), OnThisDayPick(visit: stay, yearsAgo: 1))
    }

    func testAStayWithPhotosComesBeforeOneWithTextAndOneWithNothing() {
        makeStay(at: date(2025, 12, 5))
        let written = makeStay(at: date(2024, 12, 5))
        makeEntry(body: "First run after the move", at: date(2024, 12, 5, 12, 10), tiedTo: written)
        let photographed = makeStay(at: date(2023, 12, 5))
        makeEntry(photos: ["a.jpg"], at: date(2023, 12, 5, 12, 10), tiedTo: photographed)

        XCTAssertEqual(pick(), OnThisDayPick(visit: photographed, yearsAgo: 3))
    }

    func testAStayWithTextComesBeforeOneWithNothing() {
        makeStay(at: date(2025, 12, 5))
        let written = makeStay(at: date(2024, 12, 5))
        makeEntry(body: "First run after the move", at: date(2024, 12, 5, 12, 10), tiedTo: written)

        XCTAssertEqual(pick(), OnThisDayPick(visit: written, yearsAgo: 2))
    }

    func testAmongEqualsTheMostRecentYearIsPicked() {
        makeStay(at: date(2023, 12, 5))
        let recent = makeStay(at: date(2025, 12, 5))
        makeStay(at: date(2024, 12, 5))

        XCTAssertEqual(pick(), OnThisDayPick(visit: recent, yearsAgo: 1))
    }

    func testAmongEqualsOfOneYearTheLaterArrivalIsPicked() {
        makeStay(at: date(2025, 12, 5, 9))
        let later = makeStay(at: date(2025, 12, 5, 15))
        makeStay(at: date(2025, 12, 5, 11))

        XCTAssertEqual(pick()?.visit.id, later.id)
    }

    func testTheDayRunsFromMidnightToMidnight() {
        makeStay(at: date(2025, 12, 4, 23, 59))
        XCTAssertNil(pick())

        makeStay(at: date(2025, 12, 6, 0, 0))
        XCTAssertNil(pick())

        let first = makeStay(at: date(2025, 12, 5, 0, 0))
        XCTAssertEqual(pick()?.visit.id, first.id)

        let last = makeStay(at: date(2025, 12, 5, 23, 59))
        XCTAssertEqual(pick()?.visit.id, last.id)
    }

    func testALeapDayIsSeenOnALeapDayOnly() {
        let leap = makeStay(at: date(2024, 2, 29))

        XCTAssertEqual(pick(on: date(2028, 2, 29)), OnThisDayPick(visit: leap, yearsAgo: 4))
        XCTAssertNil(pick(on: date(2027, 2, 28)))
        XCTAssertNil(pick(on: date(2027, 3, 1)))
    }

    func testTheDayBeforeALeapDayIsNotTheLeapDay() {
        makeStay(at: date(2027, 2, 28))

        XCTAssertNil(pick(on: date(2028, 2, 29)))
    }

    func testTheCalendarsTimeZoneDecidesTheDay() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        // 22:30 on the 4th in Los Angeles, 06:30 on the 5th in UTC.
        let stay = makeStay(at: date(2025, 12, 4, 22, 30))
        let noonUTC = utc.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12))!

        XCTAssertNil(pick(on: today))
        XCTAssertEqual(pick(on: noonUTC, calendar: utc), OnThisDayPick(visit: stay, yearsAgo: 1))
    }

    func testADeletedStayIsNotPicked() {
        let stay = makeStay(at: date(2025, 12, 5))
        let stays = place.visits
        ModelDeletion.delete(stay, in: container.mainContext)

        XCTAssertNil(OnThisDay.pick(from: stays, on: today, calendar: calendar))
    }

    /// A clock set wrong leaves stays in years to come.
    func testAStayOfALaterYearIsNoPick() {
        makeStay(at: date(2027, 12, 5))
        makeStay(at: date(2028, 12, 5))

        XCTAssertNil(pick())
    }

    /// In Cairo the clocks went forward at midnight on April 25, 2025: that
    /// day began at one, a year less an hour before the same day of 2026.
    func testADayThatBeganAnHourLateIsStillAYearBefore() throws {
        var cairo = Calendar(identifier: .gregorian)
        cairo.timeZone = TimeZone(identifier: "Africa/Cairo")!
        func noon(_ year: Int) -> Date {
            cairo.date(from: DateComponents(year: year, month: 4, day: 25, hour: 12))!
        }
        try XCTSkipUnless(
            cairo.component(.hour, from: cairo.startOfDay(for: noon(2025))) == 1,
            "this system's zone data has no change of clocks at that midnight"
        )
        let stay = makeStay(at: noon(2025))

        XCTAssertEqual(pick(on: noon(2026), calendar: cairo), OnThisDayPick(visit: stay, yearsAgo: 1))
        XCTAssertEqual(pick(on: noon(2027), calendar: cairo), OnThisDayPick(visit: stay, yearsAgo: 2))
    }

    /// A leap month has the number of the month it follows. 2025 had a
    /// leap sixth month.
    func testAStayOfALeapMonthIsNotSeenInTheMonthItRepeats() throws {
        var chinese = Calendar(identifier: .chinese)
        chinese.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        func tenthOfTheSixthMonth(year: Int, isLeap: Bool = false) -> Date {
            var parts = DateComponents(era: 78, year: year, month: 6, day: 10, hour: 12)
            parts.isLeapMonth = isLeap
            return chinese.date(from: parts)!
        }
        let inTheLeapMonth = tenthOfTheSixthMonth(year: 42, isLeap: true)
        let inTheMonth = tenthOfTheSixthMonth(year: 42)
        let reference = tenthOfTheSixthMonth(year: 44)
        let read = chinese.dateComponents([.month, .day, .isLeapMonth], from: inTheLeapMonth)
        try XCTSkipUnless(
            read.month == 6 && read.day == 10 && read.isLeapMonth == true && inTheLeapMonth > inTheMonth,
            "this system's calendar has no leap sixth month in that year"
        )
        let ordinary = makeStay(at: inTheMonth)
        makeStay(at: inTheLeapMonth)

        // Seen, the leap month's stay would win: it is the more recent.
        XCTAssertEqual(pick(on: reference, calendar: chinese), OnThisDayPick(visit: ordinary, yearsAgo: 2))
    }

    func testAStayWithoutAPlaceIsNotPicked() {
        let stay = Visit(arrivalDate: date(2025, 12, 5), departureDate: date(2025, 12, 5, 13))
        container.mainContext.insert(stay)

        XCTAssertNil(OnThisDay.pick(from: [stay], on: today, calendar: calendar))
    }

    func testAnEntryTiedToNoStayButWrittenDuringItCounts() {
        makeStay(at: date(2025, 12, 5))
        let photographed = makeStay(at: date(2024, 12, 5, 12), minutes: 60)
        makeEntry(photos: ["a.jpg"], at: date(2024, 12, 5, 12, 30))

        XCTAssertEqual(pick(), OnThisDayPick(visit: photographed, yearsAgo: 2))
    }

    func testACalendarWhoseYearsAreNotACountStillCountsThem() {
        var chinese = Calendar(identifier: .chinese)
        chinese.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        // The last year of one sixty-year cycle and the first of the next.
        let before = chinese.date(from: DateComponents(era: 78, year: 60, month: 1, day: 10, hour: 12))!
        let after = chinese.date(from: DateComponents(era: 79, year: 1, month: 1, day: 10, hour: 12))!
        let stay = makeStay(at: before)

        XCTAssertEqual(pick(on: after, calendar: chinese), OnThisDayPick(visit: stay, yearsAgo: 1))
    }

    func testTheYearsAreCountedInWords() throws {
        XCTAssertEqual(OnThisDay.yearsAgoText(1, bundle: try bundle("en")), "1 year ago")
        XCTAssertEqual(OnThisDay.yearsAgoText(3, bundle: try bundle("en")), "3 years ago")
        XCTAssertEqual(OnThisDay.yearsAgoText(3, bundle: try bundle("zh-Hans")), "3 年前")
    }

    func testAStayNothingWasWrittenAboutIsToldByItsTimeAndLength() throws {
        let stay = makeStay(at: date(2025, 12, 5, 9, 42), minutes: 72)

        let line = OnThisDay.fallbackLine(
            for: stay,
            locale: Locale(identifier: "en_US"),
            timeZone: calendar.timeZone,
            bundle: try bundle("en")
        )

        XCTAssertTrue(line.hasPrefix("9:42"), line)
        XCTAssertTrue(line.contains("AM"), line)
        XCTAssertTrue(line.hasSuffix(" · 1h 12m"), line)
    }

    func testAStayThatWasNeverClosedIsToldByItsTimeAlone() throws {
        let stay = Visit(arrivalDate: date(2025, 12, 5, 9, 42), departureDate: nil, place: place)
        place.visits.append(stay)

        let line = OnThisDay.fallbackLine(
            for: stay,
            locale: Locale(identifier: "en_US"),
            timeZone: calendar.timeZone,
            bundle: try bundle("en")
        )

        XCTAssertTrue(line.hasPrefix("9:42"), line)
        XCTAssertTrue(line.hasSuffix("AM"), line)
    }

    // MARK: - Content

    private func content(of stay: Visit, yearsAgo: Int = 1) throws -> OnThisDayContent? {
        OnThisDay.content(
            of: OnThisDayPick(visit: stay, yearsAgo: yearsAgo),
            now: today,
            locale: Locale(identifier: "en_US"),
            timeZone: calendar.timeZone,
            bundle: try bundle("en")
        )
    }

    func testTheContentIsThePlaceTheWordsAndTheFirstPhoto() throws {
        place.nickname = "The park by the lake"
        let stay = makeStay(at: date(2023, 12, 5, 9, 42), minutes: 72)
        makeEntry(body: "First run", photos: ["a.jpg", "b.jpg"], at: date(2023, 12, 5, 9, 50), tiedTo: stay)

        let content = try XCTUnwrap(content(of: stay, yearsAgo: 3))

        XCTAssertEqual(content.placeName, "The park by the lake")
        XCTAssertEqual(content.yearsAgo, 3)
        XCTAssertEqual(content.note, StayNote(firstLine: "First run", photoCount: 2))
        XCTAssertEqual(content.photo, "a.jpg")
    }

    /// "9:42 AM · 1h 12m" is read aloud with its dot and its letters.
    func testTheContentOfAStayNothingWasWrittenAboutSaysItsLengthInWords() throws {
        let stay = makeStay(at: date(2025, 12, 5, 9, 42), minutes: 72)

        let content = try XCTUnwrap(content(of: stay))

        XCTAssertEqual(content.placeName, "Park")
        XCTAssertNil(content.note)
        XCTAssertNil(content.photo)
        XCTAssertTrue(content.fallbackLine.hasPrefix("9:42"), content.fallbackLine)
        XCTAssertTrue(content.fallbackLine.hasSuffix(" · 1h 12m"), content.fallbackLine)
        XCTAssertTrue(content.spokenFallbackLine.hasPrefix("9:42"), content.spokenFallbackLine)
        XCTAssertTrue(content.spokenFallbackLine.hasSuffix("AM, 1 hour, 12 minutes"), content.spokenFallbackLine)
    }

    func testTheContentOfAStayThatWasNeverClosedIsSpokenByItsTimeAlone() throws {
        let stay = Visit(arrivalDate: date(2025, 12, 5, 9, 42), departureDate: nil, place: place)
        place.visits.append(stay)

        let content = try XCTUnwrap(content(of: stay))

        XCTAssertTrue(content.spokenFallbackLine.hasPrefix("9:42"), content.spokenFallbackLine)
        XCTAssertEqual(content.spokenFallbackLine, content.fallbackLine)
    }

    /// The card is drawn between the delete of its stay and the refresh
    /// that lets go of it, and after the save too.
    func testThereIsNoContentOnceTheStayIsDeleted() throws {
        let stay = makeStay(at: date(2025, 12, 5))
        try container.mainContext.save()

        ModelDeletion.delete(stay, in: container.mainContext)
        XCTAssertNil(try content(of: stay))

        try container.mainContext.save()
        XCTAssertNil(try content(of: stay))
    }

    func testThereIsNoContentOnceThePlaceIsDeleted() throws {
        let stay = makeStay(at: date(2025, 12, 5))

        container.mainContext.delete(place)

        XCTAssertNil(try content(of: stay))
    }

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    func testAnEntryWithNothingInItIsNoText() {
        let recent = makeStay(at: date(2025, 12, 5))
        let older = makeStay(at: date(2024, 12, 5))
        makeEntry(body: "   ", at: date(2024, 12, 5, 12, 10), tiedTo: older)

        XCTAssertEqual(pick()?.visit.id, recent.id)
    }
}
