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

    private func makePlace(_ name: String, in context: ModelContext? = nil) -> Place {
        let place = Place(name: name, latitude: 10, longitude: 20)
        (context ?? self.context).insert(place)
        return place
    }

    /// What a correction made before entries moved with their stay left:
    /// the stay at `place`, its entry still filed at `filedAt`.
    private func makeEntry(of stayPlace: Place?, filedAt: Place?, in context: ModelContext? = nil) -> JournalEntry {
        let context = context ?? self.context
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

    /// An entry left at the wrong place, added to a store on disk as the
    /// store is opened: on iOS 17 an insert into a store does not save
    /// once a later store has been opened (seen on 17.2).
    private func makeStore(named name: String, in folder: URL) throws -> (container: ModelContainer, stranded: JournalEntry, corrected: Place) {
        let container = try ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(url: folder.appendingPathComponent(name))
        )
        let context = container.mainContext
        let corrected = makePlace("Bakery B", in: context)
        let stranded = makeEntry(of: corrected, filedAt: makePlace("Cafe A", in: context), in: context)
        try context.save()
        return (container, stranded, corrected)
    }

    /// Where each of the store's entries is filed, as saved.
    private func savedFilings(in container: ModelContainer) throws -> [String] {
        try ModelContext(container).fetch(FetchDescriptor<JournalEntry>()).compactMap { $0.place?.name }.sorted()
    }

    private func makeStoreFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: folder)
        }
        return folder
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
        XCTAssertTrue(defaults.bool(forKey: EntryFiling.repairedKey(for: container)))

        let later = makeEntry(of: corrected, filedAt: old)
        try context.save()
        EntryFiling.repairOnce(in: context, defaults: defaults)

        XCTAssertTrue(later.place === old)
    }

    /// The debug and the release build keep a store each in one folder,
    /// and share the defaults.
    func testARepairOfOneStoreLeavesTheOtherItsTurn() throws {
        let folder = try makeStoreFolder()
        let debug = try makeStore(named: "debug.store", in: folder)
        let release = try makeStore(named: "release.store", in: folder)

        XCTAssertEqual(try savedFilings(in: debug.container), ["Cafe A"])
        XCTAssertEqual(try savedFilings(in: release.container), ["Cafe A"])

        EntryFiling.repairOnce(in: debug.container.mainContext, defaults: defaults)

        XCTAssertEqual(try savedFilings(in: debug.container), ["Bakery B"])
        XCTAssertEqual(try savedFilings(in: release.container), ["Cafe A"])

        EntryFiling.repairOnce(in: release.container.mainContext, defaults: defaults)

        XCTAssertEqual(try savedFilings(in: release.container), ["Bakery B"])
    }

    func testAStoreOpenedAgainHasHadItsTurn() throws {
        let folder = try makeStoreFolder()
        do {
            let first = try makeStore(named: "release.store", in: folder)
            EntryFiling.repairOnce(in: first.container.mainContext, defaults: defaults)
        }

        let second = try makeStore(named: "release.store", in: folder)
        EntryFiling.repairOnce(in: second.container.mainContext, defaults: defaults)

        XCTAssertEqual(try savedFilings(in: second.container), ["Bakery B", "Cafe A"])
    }

    /// Builds before the mark named its store left one that stood for
    /// whichever store was repaired first.
    func testAMarkThatNamesNoStoreIsNotThisStoresTurn() throws {
        defaults.set(true, forKey: "entriesRefiledWithStays")
        let old = makePlace("Cafe A")
        let corrected = makePlace("Bakery B")
        let stranded = makeEntry(of: corrected, filedAt: old)
        try context.save()

        EntryFiling.repairOnce(in: context, defaults: defaults)

        XCTAssertTrue(stranded.place === corrected)
    }
}
