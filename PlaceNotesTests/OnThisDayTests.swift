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

    func testTheEyebrowCountsTheYears() throws {
        XCTAssertEqual(OnThisDay.eyebrow(yearsAgo: 1, bundle: try bundle("en")), "On this day · 1 year ago")
        XCTAssertEqual(OnThisDay.eyebrow(yearsAgo: 3, bundle: try bundle("en")), "On this day · 3 years ago")
        XCTAssertEqual(OnThisDay.eyebrow(yearsAgo: 3, bundle: try bundle("zh-Hans")), "那年今日 · 3 年前")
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
