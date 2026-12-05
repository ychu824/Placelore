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

    // MARK: - Order

    func testStaysRunNewestFirst() {
        let place = makePlace()
        let middle = addStay(to: place, hoursAgo: 48, minutes: 30)
        let oldest = addStay(to: place, hoursAgo: 72, minutes: 30)
        let newest = addStay(to: place, hoursAgo: 24, minutes: 30)

        XCTAssertEqual(
            PlaceVisits.newestFirst(of: place).map(\.arrivalDate),
            [newest, middle, oldest].map(\.arrivalDate)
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
}
