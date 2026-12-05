import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class PlaceSummaryTests: XCTestCase {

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

    private let noon = Date(timeIntervalSince1970: 1_780_000_000)

    private func makePlace() -> Place {
        let place = Place(name: "Golden Gate Park", latitude: 37.77, longitude: -122.48)
        context.insert(place)
        return place
    }

    @discardableResult
    private func addStay(to place: Place, hoursAgo: Double, minutes: Double?) -> Visit {
        let arrival = noon.addingTimeInterval(-hoursAgo * 3600)
        let visit = Visit(arrivalDate: arrival, departureDate: minutes.map { arrival.addingTimeInterval($0 * 60) }, place: place)
        context.insert(visit)
        return visit
    }

    private func addEntry(to place: Place, photos: [String] = []) {
        let entry = JournalEntry(body: "Note", photoAssetIdentifiers: photos)
        context.insert(entry)
        entry.place = place
    }

    func testTheFiguresOfAPlaceWithStaysAndEntries() {
        let place = makePlace()
        addStay(to: place, hoursAgo: 72, minutes: 30)
        addStay(to: place, hoursAgo: 24, minutes: 90)
        addStay(to: place, hoursAgo: 48, minutes: 60)
        addEntry(to: place)
        addEntry(to: place, photos: ["a.jpg", "b.jpg"])

        let summary = PlaceSummary(place, now: noon)

        XCTAssertEqual(summary.visitCount, 3)
        XCTAssertEqual(summary.totalMinutes, 180)
        XCTAssertEqual(summary.lastArrival, noon.addingTimeInterval(-24 * 3600))
        XCTAssertEqual(summary.entryCount, 2)
        XCTAssertEqual(summary.photoCount, 2)
    }

    func testAPlaceWithoutStaysHasNoLastVisit() {
        let place = makePlace()
        addEntry(to: place, photos: ["a.jpg"])

        let summary = PlaceSummary(place, now: noon)

        XCTAssertEqual(summary.visitCount, 0)
        XCTAssertEqual(summary.totalMinutes, 0)
        XCTAssertNil(summary.lastArrival)
        XCTAssertEqual(summary.entryCount, 1)
        XCTAssertEqual(summary.photoCount, 1)
        XCTAssertEqual(summary.heat, .none)
    }

    func testAStayStillOpenIsAVisitThatLastsUntilNow() {
        let place = makePlace()
        addStay(to: place, hoursAgo: 30, minutes: 60)
        addStay(to: place, hoursAgo: 2, minutes: nil)

        let summary = PlaceSummary(place, now: noon)

        XCTAssertEqual(summary.visitCount, 2)
        XCTAssertEqual(summary.totalMinutes, 60 + 120)
        XCTAssertEqual(summary.lastArrival, noon.addingTimeInterval(-2 * 3600))
    }

    func testHeatFollowsTheNumberOfVisits() {
        let place = makePlace()
        for hour in 1...10 {
            addStay(to: place, hoursAgo: Double(hour * 24), minutes: 20)
        }

        let summary = PlaceSummary(place, now: noon)

        XCTAssertEqual(summary.visitCount, 10)
        XCTAssertEqual(summary.heat, FlameIntensity(visitCount: 10))
        XCTAssertEqual(summary.heat, .hot)
    }

    // MARK: - Texts. `noon` is May 28, 2026, 20:26 UTC.

    private let utc = TimeZone(identifier: "UTC")!
    private let en = Locale(identifier: "en_US")

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    func testALastVisitThisYearIsWrittenAsMonthAndDay() {
        let place = makePlace()
        addStay(to: place, hoursAgo: 24, minutes: 90)

        let text = PlaceSummary(place, now: noon).lastVisitText(now: noon, locale: en, timeZone: utc)

        XCTAssertEqual(text, "May 27")
    }

    /// "Nov 9" would read as this year's.
    func testALastVisitInAnEarlierYearNamesTheYear() {
        let place = makePlace()
        addStay(to: place, hoursAgo: 24 * 200, minutes: 30)

        let text = PlaceSummary(place, now: noon).lastVisitText(now: noon, locale: en, timeZone: utc)

        XCTAssertEqual(text, "Nov 2025")
    }

    func testTheYearOfALastVisitIsReadInTheGivenTimeZone() {
        let place = makePlace()
        // January 1, 2026, 05:00 UTC is still December 31, 2025 in Los Angeles.
        let arrival = Date(timeIntervalSince1970: 1_767_243_600)
        context.insert(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(1800), place: place))
        let summary = PlaceSummary(place, now: noon)

        XCTAssertEqual(summary.lastVisitText(now: noon, locale: en, timeZone: utc), "Jan 1")
        XCTAssertEqual(
            summary.lastVisitText(now: noon, locale: en, timeZone: TimeZone(identifier: "America/Los_Angeles")!),
            "Dec 2025"
        )
    }

    func testTheLineUnderTheNameGivesTheTotalTimeAndTheLastVisit() throws {
        let place = makePlace()
        addStay(to: place, hoursAgo: 48, minutes: 60)
        addStay(to: place, hoursAgo: 24, minutes: 90)
        let summary = PlaceSummary(place, now: noon)

        XCTAssertEqual(
            summary.detailLine(now: noon, locale: en, timeZone: utc, bundle: try bundle("en")),
            "2h 30m total · last visit May 27"
        )
        let chinese = try XCTUnwrap(summary.detailLine(
            now: noon, locale: Locale(identifier: "zh_Hans_CN"), timeZone: utc, bundle: try bundle("zh-Hans")
        ))
        XCTAssertTrue(chinese.hasPrefix("共 "), chinese)
        XCTAssertTrue(chinese.hasSuffix("上次到访 5月27日"), chinese)
    }

    func testAPlaceWithoutStaysHasNoLine() throws {
        let place = makePlace()
        addEntry(to: place)
        let summary = PlaceSummary(place, now: noon)

        XCTAssertNil(summary.lastVisitText(now: noon, locale: en, timeZone: utc))
        XCTAssertNil(summary.detailLine(now: noon, locale: en, timeZone: utc, bundle: try bundle("en")))
    }

    func testTheJournalHeaderCountsNotesAndPhotos() throws {
        let place = makePlace()
        addEntry(to: place)
        addEntry(to: place)
        addEntry(to: place, photos: ["a.jpg", "b.jpg"])
        let summary = PlaceSummary(place, now: noon)

        XCTAssertEqual(summary.journalCountsText(bundle: try bundle("en")), "3 notes · 2 photos")
        XCTAssertEqual(summary.journalCountsText(bundle: try bundle("zh-Hans")), "3 条笔记 · 2 张照片")
    }

    func testTheJournalHeaderCountsOnePhotoAsOne() throws {
        let place = makePlace()
        addEntry(to: place)
        addEntry(to: place, photos: ["a.jpg"])

        XCTAssertEqual(PlaceSummary(place, now: noon).journalCountsText(bundle: try bundle("en")), "2 notes · 1 photo")
    }

    /// "This year" is the year of the moment the line is written for, not
    /// of the day the test runs.
    func testTheLineUnderTheNameReadsTheYearFromTheGivenMoment() throws {
        let place = makePlace()
        addStay(to: place, hoursAgo: 24, minutes: 90)
        let aYearOn = noon.addingTimeInterval(365 * 86_400)
        let summary = PlaceSummary(place, now: aYearOn)

        XCTAssertEqual(
            summary.detailLine(now: aYearOn, locale: en, timeZone: utc, bundle: try bundle("en")),
            "1h 30m total · last visit May 2026"
        )
    }

    func testTheJournalHeaderLeavesOutPhotosWhenThereAreNone() throws {
        let place = makePlace()
        addEntry(to: place)

        XCTAssertEqual(PlaceSummary(place, now: noon).journalCountsText(bundle: try bundle("en")), "1 note")
    }

    func testAPlaceWithoutEntriesHasNoJournalCounts() throws {
        let place = makePlace()
        addStay(to: place, hoursAgo: 24, minutes: 30)

        XCTAssertNil(PlaceSummary(place, now: noon).journalCountsText(bundle: try bundle("en")))
    }

    /// The card can be drawn between a delete and the save that follows it.
    func testAStayAndAnEntryBeingDeletedAreNotCounted() throws {
        let place = makePlace()
        addStay(to: place, hoursAgo: 48, minutes: 60)
        let going = addStay(to: place, hoursAgo: 24, minutes: 30)
        addEntry(to: place)
        let goingEntry = JournalEntry(body: "Going", photoAssetIdentifiers: ["a.jpg"])
        context.insert(goingEntry)
        goingEntry.place = place
        try context.save()

        context.delete(going)
        context.delete(goingEntry)

        let summary = PlaceSummary(place, now: noon)

        XCTAssertEqual(summary.visitCount, 1)
        XCTAssertEqual(summary.totalMinutes, 60)
        XCTAssertEqual(summary.lastArrival, noon.addingTimeInterval(-48 * 3600))
        XCTAssertEqual(summary.entryCount, 1)
        XCTAssertEqual(summary.photoCount, 0)
    }

    /// Once the delete is saved, a model no longer says it is deleted.
    func testAStayAndAnEntryDeletedAndSavedAreNotCounted() throws {
        let place = makePlace()
        addStay(to: place, hoursAgo: 48, minutes: 60)
        let gone = addStay(to: place, hoursAgo: 24, minutes: 30)
        let goneEntry = JournalEntry(body: "Gone", photoAssetIdentifiers: ["a.jpg"])
        context.insert(goneEntry)
        goneEntry.place = place
        try context.save()

        context.delete(gone)
        context.delete(goneEntry)
        try context.save()

        let summary = PlaceSummary(place, now: noon)

        XCTAssertEqual(summary.visitCount, 1)
        XCTAssertEqual(summary.totalMinutes, 60)
        XCTAssertEqual(summary.entryCount, 0)
        XCTAssertEqual(summary.photoCount, 0)
    }
}
