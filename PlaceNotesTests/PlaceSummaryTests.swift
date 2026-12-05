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
}
