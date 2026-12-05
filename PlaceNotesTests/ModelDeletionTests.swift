import XCTest
import SwiftData
import UIKit
@testable import PlaceNotes

/// On iOS 17 the cascade rules of the models leave journal entries in the
/// store (seen on 17.2). The row counts below only fail there when a delete
/// leaves the entries to the rules; the photo files fail on every system.
@MainActor
final class ModelDeletionTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var photos: [String: [String]] = [:]

    override func setUp() {
        super.setUp()
        container = try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            CustomCategory.self, PredictionFeedback.self, RawLocationSample.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    override func tearDown() {
        for filename in photos.values.joined() {
            PhotoStorage.deleteImage(filename: filename)
        }
        photos = [:]
        container = nil
        super.tearDown()
    }

    private func count<Model: PersistentModel>(_ type: Model.Type) -> Int {
        (try? context.fetchCount(FetchDescriptor<Model>())) ?? -1
    }

    private func entryTitles() -> [String] {
        ((try? context.fetch(FetchDescriptor<JournalEntry>())) ?? []).map(\.title).sorted()
    }

    private func makeEntry(_ title: String, photoCount: Int, date: Date = Date(timeIntervalSince1970: 1_780_000_000)) -> JournalEntry {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
        let filenames = (0..<photoCount).compactMap { _ in PhotoStorage.saveImage(image) }
        XCTAssertEqual(filenames.count, photoCount)
        photos[title] = filenames
        let entry = JournalEntry(title: title, body: "", date: date, photoAssetIdentifiers: filenames)
        context.insert(entry)
        return entry
    }

    private func photosOnDisk(of title: String) -> Int {
        (photos[title] ?? []).filter { FileManager.default.fileExists(atPath: PhotoStorage.fileURL(for: $0).path) }.count
    }

    /// A place with one stay, an entry tied to the stay (two photos) and an
    /// entry written at the place outside any stay (one photo).
    @discardableResult
    private func makePlace(_ name: String) -> (place: Place, stay: Visit) {
        let place = Place(name: name, latitude: 37.77, longitude: -122.42)
        context.insert(place)
        let arrival = Date(timeIntervalSince1970: 1_780_000_000)
        let stay = Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(3600), place: place)
        place.visits.append(stay)
        let tied = makeEntry("\(name) tied", photoCount: 2)
        let own = makeEntry("\(name) own", photoCount: 1, date: arrival.addingTimeInterval(86_400))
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
        XCTAssertEqual(photosOnDisk(of: "Cafe tied"), 0)
        XCTAssertEqual(photosOnDisk(of: "Cafe own"), 1)
    }

    /// The order the logbook's delete uses.
    func testAStayTakenOffItsPlaceFirstStillTakesItsEntries() throws {
        let (place, stay) = makePlace("Cafe")
        try context.save()

        place.visits.removeAll { $0.id == stay.id }
        ModelDeletion.delete(stay, in: context)
        try context.save()

        XCTAssertEqual(count(Visit.self), 0)
        XCTAssertEqual(entryTitles(), ["Cafe own"])
        XCTAssertEqual(photosOnDisk(of: "Cafe tied"), 0)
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
        XCTAssertEqual(photosOnDisk(of: "Doomed tied") + photosOnDisk(of: "Doomed own"), 0)
        XCTAssertEqual(photosOnDisk(of: "Kept tied") + photosOnDisk(of: "Kept own"), 3)
    }

    func testAPlaceWithEntriesAndNoStayGoesWithThem() throws {
        let place = Place(name: "Bench", latitude: 37.77, longitude: -122.42)
        context.insert(place)
        place.journalEntries.append(makeEntry("Bench own", photoCount: 1))
        try context.save()

        ModelDeletion.delete(place, in: context)
        try context.save()

        XCTAssertEqual(count(Place.self), 0)
        XCTAssertEqual(entryTitles(), [])
        XCTAssertEqual(photosOnDisk(of: "Bench own"), 0)
    }

    /// A stay moved to another place before entries moved with it
    /// (`Visit.movePlace`) left its entries listed at the old place.
    func testAnEntryOfAStayNowAtAnotherPlaceGoesOnWithTheStay() throws {
        let old = makePlace("Old").place
        let (new, stay) = makePlace("New")
        let left = makeEntry("left behind", photoCount: 1)
        old.journalEntries.append(left)
        stay.journalEntries.append(left)
        try context.save()

        ModelDeletion.delete(old, in: context)
        try context.save()

        XCTAssertEqual(entryTitles(), ["New own", "New tied", "left behind"])
        XCTAssertTrue(left.place === new)
        XCTAssertEqual(photosOnDisk(of: "left behind"), 1)
    }

    /// Undoing a capture deletes the stay and leaves it listed at its place.
    func testAPlaceGoesAfterOneOfItsStaysWent() throws {
        let (place, stay) = makePlace("Cafe")
        try context.save()
        ModelDeletion.delete(stay, in: context)
        try context.save()

        ModelDeletion.delete(place, in: context)
        try context.save()

        XCTAssertEqual(count(Place.self), 0)
        XCTAssertEqual(entryTitles(), [])
    }

    func testAPlaceGoesAfterOneOfItsEntriesWent() throws {
        let (place, _) = makePlace("Cafe")
        try context.save()
        let own = try XCTUnwrap(place.journalEntries.first { $0.title == "Cafe own" })
        JournalEntryDeletion.delete(own, in: context)
        try context.save()

        ModelDeletion.delete(place, in: context)
        try context.save()

        XCTAssertEqual(count(Place.self), 0)
        XCTAssertEqual(entryTitles(), [])
    }

    func testDeletingEverythingTakesAnEntryLeftWithoutAPlace() throws {
        let stay = makePlace("Cafe").stay
        _ = makeEntry("left by an earlier delete", photoCount: 0)
        context.insert(CustomCategory(name: "Climbing", emoji: "🧗"))
        context.insert(RawLocationSample(
            latitude: 37.77, longitude: -122.42, timestamp: Date(timeIntervalSince1970: 1_780_000_000),
            horizontalAccuracy: 10, speed: 0, filterStatus: "accepted"
        ))
        context.insert(PredictionFeedback(
            visitID: stay.id, arrivalDate: stay.arrivalDate, predictedPlaceName: "Cafe", predictedCategory: nil,
            confidenceRaw: "High", medianAccuracyMeters: nil, alternativeCount: 0,
            latitude: 37.77, longitude: -122.42, verdict: .accurate
        ))
        try context.save()

        try ModelDeletion.deleteEverything(in: context)

        XCTAssertEqual(entryTitles(), [])
        XCTAssertEqual(count(Place.self), 0)
        XCTAssertEqual(count(Visit.self), 0)
        XCTAssertEqual(count(CustomCategory.self), 0)
        XCTAssertEqual(count(PredictionFeedback.self), 0)
        XCTAssertEqual(count(RawLocationSample.self), 0)
    }
}
