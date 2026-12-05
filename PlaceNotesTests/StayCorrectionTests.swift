import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class StayCorrectionTests: XCTestCase {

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

    private let arrival = Date(timeIntervalSince1970: 1_780_000_000)

    private func makePlace(_ name: String, latitude: Double, longitude: Double) -> Place {
        let place = Place(name: name, latitude: latitude, longitude: longitude, category: "Cafe", city: "Seattle", state: "WA")
        context.insert(place)
        return place
    }

    /// A stay of an hour at `place`, with one entry tied to it.
    private func makeStay(at place: Place) -> (visit: Visit, entry: JournalEntry) {
        let visit = Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(3600), place: place)
        context.insert(visit)
        let entry = JournalEntry(body: "Flat white", date: arrival.addingTimeInterval(600))
        context.insert(entry)
        entry.place = place
        entry.visit = visit
        return (visit, entry)
    }

    private func candidate(_ name: String, latitude: Double, longitude: Double) -> PlaceCandidate {
        PlaceCandidate(name: name, latitude: latitude, longitude: longitude, category: "Bakery", city: "Seattle", state: "WA", distanceMeters: 40)
    }

    private func placeCount() -> Int {
        (try? context.fetchCount(FetchDescriptor<Place>())) ?? -1
    }

    func testTheStayAndItsEntryMoveToThePlaceThatIsAlreadyThere() throws {
        let original = makePlace("Cafe A", latitude: 10, longitude: 20)
        let existing = makePlace("Bakery B", latitude: 10.001, longitude: 20.001)
        let (visit, entry) = makeStay(at: original)
        try context.save()

        let moved = StayCorrection.move(visit, to: candidate("Bakery B", latitude: 10.001, longitude: 20.001), in: context)

        XCTAssertTrue(moved === existing)
        XCTAssertTrue(visit.place === existing)
        XCTAssertTrue(entry.place === existing)
        XCTAssertTrue(visit.placeConfirmed)
        XCTAssertFalse(original.visits.contains { $0 === visit })
        XCTAssertTrue(original.journalEntries.isEmpty)
        XCTAssertEqual(existing.visits.count, 1)
        XCTAssertEqual(placeCount(), 2)
    }

    func testAPlaceIsMadeForACandidateThatIsNew() throws {
        let original = makePlace("Cafe A", latitude: 10, longitude: 20)
        let (visit, entry) = makeStay(at: original)
        try context.save()

        let moved = StayCorrection.move(visit, to: candidate("Bakery B", latitude: 10.001, longitude: 20.001), in: context)

        XCTAssertEqual(placeCount(), 2)
        XCTAssertEqual(moved.name, "Bakery B")
        XCTAssertEqual(moved.category, "Bakery")
        XCTAssertEqual(moved.city, "Seattle")
        XCTAssertTrue(visit.place === moved)
        XCTAssertTrue(entry.place === moved)
        XCTAssertNotNil(moved.modelContext)
    }

    func testThePlaceLeftBehindBecomesAnAlternative() throws {
        let original = makePlace("Cafe A", latitude: 10, longitude: 20)
        let (visit, _) = makeStay(at: original)
        let picked = candidate("Bakery B", latitude: 10.001, longitude: 20.001)
        let other = candidate("Bookshop C", latitude: 10.002, longitude: 20.002)
        visit.alternativePlaces = [picked, other]
        try context.save()

        StayCorrection.move(visit, to: picked, in: context)

        XCTAssertEqual(visit.alternativePlaces.map(\.name), ["Bookshop C", "Cafe A"])
    }

    /// The row of a stay shows a note written from the place's own page
    /// while the stay lasted. It must still show it after the correction.
    func testANoteWrittenFromTheOldPlacesPageDuringTheStayFollowsIt() throws {
        let original = makePlace("Cafe A", latitude: 10, longitude: 20)
        let (visit, _) = makeStay(at: original)
        let during = JournalEntry(body: "Written from the page", date: arrival.addingTimeInterval(1200))
        context.insert(during)
        during.place = original
        let weekBefore = JournalEntry(body: "Another day", date: arrival.addingTimeInterval(-7 * 86_400))
        context.insert(weekBefore)
        weekBefore.place = original
        try context.save()

        let moved = StayCorrection.move(visit, to: candidate("Bakery B", latitude: 10.001, longitude: 20.001), in: context)

        XCTAssertTrue(during.place === moved)
        XCTAssertNil(during.visit)
        XCTAssertTrue(weekBefore.place === original)
        XCTAssertEqual(
            StayEntries.belonging(to: visit, now: arrival.addingTimeInterval(7200)).map(\.body),
            ["Flat white", "Written from the page"]
        )
    }

    func testPickingThePlaceTheStayIsAtKeepsItThereOnce() throws {
        let original = makePlace("Cafe A", latitude: 10, longitude: 20)
        let (visit, entry) = makeStay(at: original)
        try context.save()

        let moved = StayCorrection.move(visit, to: candidate("Cafe A", latitude: 10, longitude: 20), in: context)

        XCTAssertTrue(moved === original)
        XCTAssertTrue(visit.place === original)
        XCTAssertTrue(entry.place === original)
        XCTAssertEqual(original.visits.filter { $0 === visit }.count, 1)
        XCTAssertEqual(placeCount(), 1)
        XCTAssertTrue(visit.alternativePlaces.isEmpty)
    }

    func testTheMoveIsSaved() throws {
        let original = makePlace("Cafe A", latitude: 10, longitude: 20)
        let (visit, _) = makeStay(at: original)
        try context.save()

        StayCorrection.move(visit, to: candidate("Bakery B", latitude: 10.001, longitude: 20.001), in: context)

        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(visit.place?.name, "Bakery B")
    }
}
