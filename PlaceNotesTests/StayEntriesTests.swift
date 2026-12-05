import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class StayEntriesTests: XCTestCase {

    private var container: ModelContainer!
    private var place: Place!
    private let arrival = Date(timeIntervalSince1970: 1_780_000_000)
    private var departure: Date { arrival.addingTimeInterval(3600) }

    override func setUp() {
        super.setUp()
        container = try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        place = Place(name: "Cafe", latitude: 37.77, longitude: -122.42)
        container.mainContext.insert(place)
    }

    override func tearDown() {
        place = nil
        container = nil
        super.tearDown()
    }

    private func makeStay(departure: Date?) -> Visit {
        makeStay(arrival: arrival, departure: departure)
    }

    private func makeStay(arrival: Date, departure: Date?) -> Visit {
        let stay = Visit(arrivalDate: arrival, departureDate: departure, place: place)
        place.visits.append(stay)
        return stay
    }

    @discardableResult
    private func makeEntry(
        title: String = "",
        body: String = "",
        at date: Date,
        photos: [String] = [],
        tiedTo stay: Visit? = nil
    ) -> JournalEntry {
        let entry = JournalEntry(title: title, body: body, date: date, photoAssetIdentifiers: photos)
        container.mainContext.insert(entry)
        place.journalEntries.append(entry)
        stay?.journalEntries.append(entry)
        return entry
    }

    func testTheFirstPhotoIsTheFirstOfTheEarliestEntryThatHasOne() {
        let stay = makeStay(departure: departure)
        makeEntry(body: "No photo", at: arrival.addingTimeInterval(60), tiedTo: stay)
        makeEntry(at: arrival.addingTimeInterval(1800), photos: ["late-1.jpg", "late-2.jpg"], tiedTo: stay)
        makeEntry(at: arrival.addingTimeInterval(600), photos: ["early-1.jpg", "early-2.jpg"])

        XCTAssertEqual(StayEntries.firstPhoto(for: stay), "early-1.jpg")
    }

    func testAStayNothingWasPhotographedDuringHasNoFirstPhoto() {
        let stay = makeStay(departure: departure)
        makeEntry(body: "No photo", at: arrival.addingTimeInterval(60), tiedTo: stay)

        XCTAssertNil(StayEntries.firstPhoto(for: stay))
    }

    func testAnEntryTiedToTheStayBelongsWhateverItsDate() {
        let stay = makeStay(departure: departure)
        let entry = makeEntry(body: "Later thought", at: departure.addingTimeInterval(86_400), tiedTo: stay)

        XCTAssertEqual(StayEntries.belonging(to: stay).map(\.id), [entry.id])
    }

    func testAnUntiedEntryAtThePlaceBelongsFromFiveMinutesBeforeToFiveMinutesAfter() {
        let stay = makeStay(departure: departure)
        let early = makeEntry(body: "Early", at: arrival.addingTimeInterval(-300))
        let late = makeEntry(body: "Late", at: departure.addingTimeInterval(300))

        XCTAssertEqual(StayEntries.belonging(to: stay).map(\.id), [early.id, late.id])
    }

    func testAnUntiedEntryOutsideTheWindowDoesNotBelong() {
        let stay = makeStay(departure: departure)
        makeEntry(body: "Too early", at: arrival.addingTimeInterval(-301))
        makeEntry(body: "Too late", at: departure.addingTimeInterval(301))

        XCTAssertTrue(StayEntries.belonging(to: stay).isEmpty)
    }

    func testAnEntryTiedToAnotherStayDoesNotBelong() {
        let stay = makeStay(departure: departure)
        let other = Visit(arrivalDate: departure.addingTimeInterval(60), departureDate: departure.addingTimeInterval(1800), place: place)
        place.visits.append(other)
        makeEntry(body: "Theirs", at: departure.addingTimeInterval(120), tiedTo: other)

        XCTAssertTrue(StayEntries.belonging(to: stay).isEmpty)
    }

    func testAStayInProgressTakesUntiedEntriesUpToNow() {
        let stay = makeStay(departure: nil)
        let entry = makeEntry(body: "Still here", at: arrival.addingTimeInterval(7200))

        XCTAssertEqual(
            StayEntries.belonging(to: stay, now: arrival.addingTimeInterval(7300)).map(\.id),
            [entry.id]
        )
        XCTAssertTrue(StayEntries.belonging(to: stay, now: arrival.addingTimeInterval(3600)).isEmpty)
    }

    /// The tied entries are read first, so only an untied one written
    /// before them shows whether the result is sorted.
    func testEntriesComeInTheOrderTheyWereWritten() {
        let stay = makeStay(departure: departure)
        let third = makeEntry(body: "Third", at: arrival.addingTimeInterval(1800))
        let second = makeEntry(body: "Second", at: arrival.addingTimeInterval(900), tiedTo: stay)
        let first = makeEntry(body: "First", at: arrival.addingTimeInterval(600))

        XCTAssertEqual(StayEntries.belonging(to: stay).map(\.id), [first.id, second.id, third.id])
    }

    /// Two stays a few minutes apart both have the entry inside their
    /// margin; it is shown under one of them.
    func testAnEntryBetweenTwoStaysBelongsToTheNearerOne() {
        let first = makeStay(departure: departure)
        let second = makeStay(arrival: departure.addingTimeInterval(180), departure: departure.addingTimeInterval(3600))
        let justAfterLeaving = makeEntry(body: "Leaving", at: departure.addingTimeInterval(60))
        let justAfterComingBack = makeEntry(body: "Back", at: departure.addingTimeInterval(240))

        XCTAssertEqual(StayEntries.belonging(to: first).map(\.id), [justAfterLeaving.id])
        XCTAssertEqual(StayEntries.belonging(to: second).map(\.id), [justAfterComingBack.id])
    }

    func testAStayLeftOpenStopsTakingEntriesWhenItStopsBeingCurrent() {
        let stay = makeStay(departure: nil)
        let now = arrival.addingTimeInterval(60 * 3600)
        let whileCurrent = makeEntry(body: "Still here", at: arrival.addingTimeInterval(47 * 3600))
        makeEntry(body: "Long after", at: arrival.addingTimeInterval(50 * 3600))

        XCTAssertEqual(StayEntries.belonging(to: stay, now: now).map(\.id), [whileCurrent.id])
    }

    func testAnEntryWithNothingInItMakesNoNote() {
        let stay = makeStay(departure: departure)
        makeEntry(body: "\n  \n", at: arrival.addingTimeInterval(60), tiedTo: stay)

        XCTAssertNil(StayEntries.note(for: stay))
    }

    func testThePhotoCountAddsUpTheStaysEntries() {
        let stay = makeStay(departure: departure)
        makeEntry(at: arrival.addingTimeInterval(60), photos: ["a"], tiedTo: stay)
        makeEntry(at: arrival.addingTimeInterval(120), photos: ["b", "c"])
        makeEntry(at: arrival.addingTimeInterval(-3600), photos: ["d"])

        XCTAssertEqual(StayEntries.photoCount(for: stay), 3)
    }

    func testAStayWithoutEntriesHasNoNote() {
        XCTAssertNil(StayEntries.note(for: makeStay(departure: departure)))
    }

    func testANoteLeadsWithTheFirstLineOfTextAndCountsEveryPhoto() {
        let stay = makeStay(departure: departure)
        makeEntry(at: arrival.addingTimeInterval(60), photos: ["a"], tiedTo: stay)
        makeEntry(body: "\n  Window seat  \nSecond line", at: arrival.addingTimeInterval(600), photos: ["b", "c"], tiedTo: stay)
        makeEntry(body: "A later entry", at: arrival.addingTimeInterval(900), tiedTo: stay)

        XCTAssertEqual(StayEntries.note(for: stay), StayNote(firstLine: "Window seat", photoCount: 3))
    }

    func testATitleLeadsTheNoteWhenTheEntryHasOne() {
        let stay = makeStay(departure: departure)
        makeEntry(title: " Morning ", body: "Flat white", at: arrival.addingTimeInterval(60), tiedTo: stay)

        XCTAssertEqual(StayEntries.note(for: stay)?.firstLine, "Morning")
    }

    func testANoteOfPhotosAloneHasNoLine() {
        let stay = makeStay(departure: departure)
        makeEntry(body: "  \n ", at: arrival.addingTimeInterval(60), photos: ["a"], tiedTo: stay)

        XCTAssertEqual(StayEntries.note(for: stay), StayNote(firstLine: nil, photoCount: 1))
    }
}
