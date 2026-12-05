import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class PlaceEditingTests: XCTestCase {

    private var container: ModelContainer!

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

    private func count<Model: PersistentModel>(_ type: Model.Type) -> Int {
        (try? container.mainContext.fetchCount(FetchDescriptor<Model>())) ?? -1
    }

    func testANicknameIsTrimmed() {
        XCTAssertEqual(PlaceEditing.nickname(from: "  Morning spot \n"), "Morning spot")
    }

    func testABlankNicknameIsNoNickname() {
        XCTAssertNil(PlaceEditing.nickname(from: ""))
        XCTAssertNil(PlaceEditing.nickname(from: "   "))
    }

    func testRenamingKeepsTheNameThePlaceWasFoundUnder() {
        let place = Place(name: "Blue Bottle Coffee", latitude: 37.77, longitude: -122.42)
        container.mainContext.insert(place)

        PlaceEditing.rename(place, to: " Morning spot ", in: container.mainContext)

        XCTAssertEqual(place.nickname, "Morning spot")
        XCTAssertEqual(place.name, "Blue Bottle Coffee")
        XCTAssertEqual(place.displayName, "Morning spot")
    }

    func testSavingTheNameAsItIsSetsNoNickname() {
        let place = Place(name: "Blue Bottle Coffee", latitude: 37.77, longitude: -122.42)
        container.mainContext.insert(place)

        PlaceEditing.rename(place, to: "Blue Bottle Coffee ", in: container.mainContext)

        XCTAssertNil(place.nickname)
    }

    func testRenamingBackToTheOriginalNameDropsTheNickname() {
        let place = Place(name: "Blue Bottle Coffee", latitude: 37.77, longitude: -122.42, nickname: "Morning spot")
        container.mainContext.insert(place)

        PlaceEditing.rename(place, to: "Blue Bottle Coffee", in: container.mainContext)

        XCTAssertNil(place.nickname)
        XCTAssertEqual(place.displayName, "Blue Bottle Coffee")
    }

    func testRenamingToNothingKeepsTheNickname() {
        let place = Place(name: "Blue Bottle Coffee", latitude: 37.77, longitude: -122.42, nickname: "Morning spot")
        container.mainContext.insert(place)

        PlaceEditing.rename(place, to: "   ", in: container.mainContext)

        XCTAssertEqual(place.nickname, "Morning spot")
    }

    func testResettingTheNameDropsTheNickname() {
        let place = Place(name: "Blue Bottle Coffee", latitude: 37.77, longitude: -122.42, nickname: "Morning spot")
        container.mainContext.insert(place)

        PlaceEditing.resetName(of: place, in: container.mainContext)

        XCTAssertNil(place.nickname)
        XCTAssertEqual(place.displayName, "Blue Bottle Coffee")
    }

    func testDeletingAPlaceTakesItsVisitsAndEntriesAndLeavesTheOthers() {
        let context = container.mainContext
        let doomed = Place(name: "Doomed", latitude: 37.77, longitude: -122.42)
        let kept = Place(name: "Kept", latitude: 37.78, longitude: -122.41)
        context.insert(doomed)
        context.insert(kept)
        let arrival = Date(timeIntervalSince1970: 1_780_000_000)
        for place in [doomed, doomed, kept] {
            place.visits.append(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(3600), place: place))
        }
        for place in [doomed, kept] {
            let entry = JournalEntry(title: "Note", body: "", date: arrival, photoAssetIdentifiers: [])
            context.insert(entry)
            place.journalEntries.append(entry)
        }
        try? context.save()
        XCTAssertEqual(count(Visit.self), 3)

        PlaceEditing.delete(doomed, in: context)

        XCTAssertEqual(count(Place.self), 1)
        XCTAssertEqual(count(Visit.self), 1)
        XCTAssertEqual(count(JournalEntry.self), 1)
        XCTAssertEqual((try? context.fetch(FetchDescriptor<Place>()))?.first?.name, "Kept")
    }
}
