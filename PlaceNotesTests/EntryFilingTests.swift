import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class EntryFilingTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var defaults: UserDefaults!
    private let suiteName = "EntryFilingTests"

    override func setUp() {
        super.setUp()
        container = try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        container = nil
        super.tearDown()
    }

    private func makePlace(_ name: String) -> Place {
        let place = Place(name: name, latitude: 10, longitude: 20)
        context.insert(place)
        return place
    }

    /// What a correction made before entries moved with their stay left:
    /// the stay at `place`, its entry still filed at `filedAt`.
    private func makeEntry(of stayPlace: Place?, filedAt: Place?) -> JournalEntry {
        let entry = JournalEntry(body: "Note")
        context.insert(entry)
        entry.place = filedAt
        if let stayPlace {
            let visit = Visit(arrivalDate: Date(timeIntervalSince1970: 1_780_000_000), place: stayPlace)
            context.insert(visit)
            entry.visit = visit
        }
        return entry
    }

    func testAnEntryLeftBehindByItsStayIsFiledWhereTheStayIs() throws {
        let old = makePlace("Cafe A")
        let corrected = makePlace("Bakery B")
        let stranded = makeEntry(of: corrected, filedAt: old)
        try context.save()

        let moved = try EntryFiling.refileWithStays(in: context)

        XCTAssertEqual(moved, 1)
        XCTAssertTrue(stranded.place === corrected)
        XCTAssertTrue(old.journalEntries.isEmpty)
        XCTAssertFalse(context.hasChanges)
    }

    func testEntriesThatAreWhereTheyBelongAreLeftAlone() throws {
        let cafe = makePlace("Cafe A")
        let bakery = makePlace("Bakery B")
        let right = makeEntry(of: cafe, filedAt: cafe)
        let ofNoStay = makeEntry(of: nil, filedAt: bakery)
        try context.save()

        let moved = try EntryFiling.refileWithStays(in: context)

        XCTAssertEqual(moved, 0)
        XCTAssertTrue(right.place === cafe)
        XCTAssertTrue(ofNoStay.place === bakery)
    }

    func testTheRepairRunsOnce() throws {
        let old = makePlace("Cafe A")
        let corrected = makePlace("Bakery B")
        let first = makeEntry(of: corrected, filedAt: old)
        try context.save()

        EntryFiling.repairOnce(in: context, defaults: defaults)

        XCTAssertTrue(first.place === corrected)
        XCTAssertTrue(defaults.bool(forKey: EntryFiling.repairedKey))

        let later = makeEntry(of: corrected, filedAt: old)
        try context.save()
        EntryFiling.repairOnce(in: context, defaults: defaults)

        XCTAssertTrue(later.place === old)
    }
}
