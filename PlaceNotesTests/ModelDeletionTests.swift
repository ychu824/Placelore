import XCTest
import SwiftData
@testable import PlaceNotes

/// On iOS 17 the cascade rules of the models leave journal entries in the
/// store (seen on 17.2). These only fail there, when a delete leaves the
/// entries to the rules: run them on an iOS 17 simulator after a change.
@MainActor
final class ModelDeletionTests: XCTestCase {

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

    private func count<Model: PersistentModel>(_ type: Model.Type) -> Int {
        (try? context.fetchCount(FetchDescriptor<Model>())) ?? -1
    }

    private func entryTitles() -> [String] {
        ((try? context.fetch(FetchDescriptor<JournalEntry>())) ?? []).map(\.title).sorted()
    }

    /// A place with one stay, an entry tied to the stay and an entry written
    /// at the place outside any stay.
    @discardableResult
    private func makePlace(_ name: String) -> (place: Place, stay: Visit) {
        let place = Place(name: name, latitude: 37.77, longitude: -122.42)
        context.insert(place)
        let arrival = Date(timeIntervalSince1970: 1_780_000_000)
        let stay = Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(3600), place: place)
        place.visits.append(stay)
        let tied = JournalEntry(title: "\(name) tied", body: "", date: arrival, photoAssetIdentifiers: [])
        let own = JournalEntry(title: "\(name) own", body: "", date: arrival.addingTimeInterval(86_400), photoAssetIdentifiers: [])
        context.insert(tied)
        context.insert(own)
        place.journalEntries.append(tied)
        place.journalEntries.append(own)
        stay.journalEntries.append(tied)
        return (place, stay)
    }

    func testDeletingAStayTakesTheEntriesTiedToItAndLeavesThePlacesOwn() throws {
        let (place, stay) = makePlace("Cafe")
        try context.save()

        ModelDeletion.delete(stay, in: context)
        try context.save()

        XCTAssertEqual(count(Visit.self), 0)
        XCTAssertEqual(entryTitles(), ["Cafe own"])
        XCTAssertEqual(place.journalEntries.map(\.title), ["Cafe own"])
    }

    func testDeletingAPlaceTakesItsStaysAndAllItsEntries() throws {
        let doomed = makePlace("Doomed").place
        makePlace("Kept")
        try context.save()

        ModelDeletion.delete(doomed, in: context)
        try context.save()

        XCTAssertEqual(count(Place.self), 1)
        XCTAssertEqual(count(Visit.self), 1)
        XCTAssertEqual(entryTitles(), ["Kept own", "Kept tied"])
    }
}
