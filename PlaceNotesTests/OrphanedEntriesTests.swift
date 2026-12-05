import XCTest
import SwiftData
import UIKit
@testable import PlaceNotes

/// What the sweep takes is gone for good. Each test that ends with an entry
/// still in the store names one kind it must never take.
@MainActor
final class OrphanedEntriesTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var defaults: UserDefaults!
    private let suiteName = "OrphanedEntriesTests"
    private var savedPhotos: [String] = []

    private let nothingOnDisk: (String) -> Bool = { _ in false }
    private let arrival = Date(timeIntervalSince1970: 1_780_000_000)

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
        for filename in savedPhotos {
            PhotoStorage.deleteImage(filename: filename)
        }
        savedPhotos = []
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        container = nil
        super.tearDown()
    }

    private var isMarkedAsSwept: Bool {
        defaults.bool(forKey: OrphanedEntries.sweptKey)
    }

    private func makePlace(in context: ModelContext? = nil) -> Place {
        let place = Place(name: "Cafe A", latitude: 10, longitude: 20)
        (context ?? self.context).insert(place)
        return place
    }

    @discardableResult
    private func makeEntry(
        _ title: String,
        body: String = "",
        photos: [String] = [],
        at place: Place? = nil,
        in context: ModelContext? = nil
    ) -> JournalEntry {
        let entry = JournalEntry(title: title, body: body, photoAssetIdentifiers: photos)
        (context ?? self.context).insert(entry)
        entry.place = place
        return entry
    }

    /// The rows as saved: a context of its own sees none of what is
    /// pending in the one the sweep ran in.
    private func savedTitles(in container: ModelContainer? = nil) throws -> [String] {
        try ModelContext(container ?? self.container).fetch(FetchDescriptor<JournalEntry>()).map(\.title).sorted()
    }

    /// Fetched and not kept from before the sweep: an entry it took by
    /// mistake cannot be read any more.
    private func stored() throws -> [JournalEntry] {
        try context.fetch(FetchDescriptor<JournalEntry>())
    }

    private func savePhoto() throws -> String {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
        let filename = try XCTUnwrap(PhotoStorage.saveImage(image))
        savedPhotos.append(filename)
        return filename
    }

    /// A store on disk, removed once the test and its containers are done.
    private func makeStoreURL() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: folder)
        }
        return folder.appendingPathComponent("places.store")
    }

    private func openStore(at url: URL, allowsSave: Bool = true) throws -> ModelContainer {
        try ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(url: url, allowsSave: allowsSave)
        )
    }

    // MARK: taken

    func testAnEntryWithNoPlaceWhosePhotosAreGoneIsDeleted() throws {
        makeEntry("Ghost", photos: ["gone.jpg", "gone-too.jpg"])
        try context.save()

        let outcome = try OrphanedEntries.sweep(in: context, photoExists: nothingOnDisk)

        XCTAssertEqual(outcome, OrphanedEntries.Outcome(deleted: 1, kept: 0))
        XCTAssertEqual(try savedTitles(), [])
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try OrphanedEntries.sweep(in: context, photoExists: nothingOnDisk), OrphanedEntries.Outcome())
    }

    func testANoteWithNoPlaceGoesWithItsText() throws {
        makeEntry("Note", body: "Written at a place that was deleted since")
        try context.save()

        let outcome = try OrphanedEntries.sweep(in: context, photoExists: nothingOnDisk)

        XCTAssertEqual(outcome, OrphanedEntries.Outcome(deleted: 1, kept: 0))
        XCTAssertEqual(try savedTitles(), [])
    }

    // MARK: never taken

    func testAnEntryFiledAtAPlaceIsLeftWhateverIsMissing() throws {
        makeEntry("Filed", photos: ["gone.jpg"], at: makePlace())
        makeEntry("Empty and filed", at: makePlace())
        try context.save()

        let outcome = try OrphanedEntries.sweep(in: context, photoExists: nothingOnDisk)

        XCTAssertEqual(outcome.deleted, 0)
        XCTAssertEqual(try savedTitles(), ["Empty and filed", "Filed"])
    }

    func testAnEntryWithNoPlaceIsLeftWhileOneOfItsPhotosIsOnDisk() throws {
        makeEntry("Has a photo", photos: ["gone.jpg", "here.jpg"])
        makeEntry("Ghost", photos: ["gone.jpg"])
        try context.save()

        let outcome = try OrphanedEntries.sweep(in: context) { $0 == "here.jpg" }

        XCTAssertEqual(outcome, OrphanedEntries.Outcome(deleted: 1, kept: 1))
        XCTAssertEqual(try savedTitles(), ["Has a photo"])
        XCTAssertEqual(try stored().first?.photoAssetIdentifiers, ["gone.jpg", "here.jpg"])
    }

    func testAnEntryTiedToAStayIsLeftThoughItHasNoPlace() throws {
        let entry = makeEntry("Of a stay", photos: ["gone.jpg"])
        let stay = Visit(arrivalDate: arrival, place: makePlace())
        context.insert(stay)
        entry.visit = stay
        try context.save()

        let outcome = try OrphanedEntries.sweep(in: context, photoExists: nothingOnDisk)

        XCTAssertEqual(outcome.deleted, 0)
        XCTAssertEqual(try savedTitles(), ["Of a stay"])
        XCTAssertTrue(try stored().first?.visit === stay)
    }

    func testAnEntryOfAStayThatHasNoPlaceEitherIsLeftToo() throws {
        let entry = makeEntry("Of a stay with no place")
        let stay = Visit(arrivalDate: arrival)
        context.insert(stay)
        entry.visit = stay
        try context.save()

        let outcome = try OrphanedEntries.sweep(in: context, photoExists: nothingOnDisk)

        XCTAssertEqual(outcome.deleted, 0)
        XCTAssertEqual(try savedTitles(), ["Of a stay with no place"])
    }

    // MARK: the disk

    func testPhotosAreLookedForInThePhotoFolderAndNoneIsRemoved() throws {
        let filename = try savePhoto()
        makeEntry("Has a photo", photos: [filename])
        try context.save()

        OrphanedEntries.sweepOnce(in: container, defaults: defaults)

        XCTAssertEqual(try savedTitles(), ["Has a photo"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: PhotoStorage.fileURL(for: filename).path))

        PhotoStorage.deleteImage(filename: filename)
        defaults.removeObject(forKey: OrphanedEntries.sweptKey)
        OrphanedEntries.sweepOnce(in: container, defaults: defaults)

        XCTAssertEqual(try savedTitles(), [])
    }

    func testWhenThePhotoFolderCannotBeReadNothingIsTakenAndTheSweepIsTriedAgain() throws {
        struct Unreadable: Error {}
        makeEntry("Ghost", photos: ["gone.jpg"])
        try context.save()

        OrphanedEntries.sweepOnce(in: container, defaults: defaults, photosOnDisk: { throw Unreadable() })

        XCTAssertEqual(try savedTitles(), ["Ghost"])
        XCTAssertFalse(context.hasChanges)
        XCTAssertFalse(isMarkedAsSwept)
    }

    // MARK: once

    func testTheSweepRunsOnce() throws {
        makeEntry("Ghost")
        try context.save()

        OrphanedEntries.sweepOnce(in: container, defaults: defaults, photosOnDisk: { [] })

        XCTAssertEqual(try savedTitles(), [])
        XCTAssertEqual(try stored().map(\.title), [], "the context the app reads from sees it too")
        XCTAssertTrue(isMarkedAsSwept)

        makeEntry("Later")
        try context.save()
        OrphanedEntries.sweepOnce(in: container, defaults: defaults, photosOnDisk: { [] })

        XCTAssertEqual(try savedTitles(), ["Later"])
    }

    func testAStoreWithNothingToTakeIsDoneWithTheSweepToo() throws {
        makeEntry("Filed", at: makePlace())
        try context.save()

        OrphanedEntries.sweepOnce(in: container, defaults: defaults, photosOnDisk: { [] })

        XCTAssertTrue(isMarkedAsSwept)
        XCTAssertEqual(try savedTitles(), ["Filed"])
    }

    // MARK: a store on disk, opened again

    func testRowsSavedWithNoPlaceAreTakenFromAStoreOpenedAgain() throws {
        let url = try makeStoreURL()
        do {
            let first = try openStore(at: url)
            let context = first.mainContext
            let place = makePlace(in: context)
            let stay = Visit(arrivalDate: arrival, place: place)
            context.insert(stay)
            let plain = makeEntry("Left behind", body: "Words", at: place, in: context)
            let ofTheStay = makeEntry("Left behind, of a stay there", photos: ["gone.jpg"], at: place, in: context)
            ofTheStay.visit = stay
            makeEntry("Elsewhere", at: makePlace(in: context), in: context)
            try context.save()

            // As iOS 17 left them when their place was deleted.
            plain.place = nil
            ofTheStay.place = nil
            ofTheStay.visit = nil
            try context.save()
        }

        let second = try openStore(at: url)
        let outcome = try OrphanedEntries.sweep(in: second.mainContext, photoExists: nothingOnDisk)

        XCTAssertEqual(outcome, OrphanedEntries.Outcome(deleted: 2, kept: 0))
        XCTAssertEqual(try savedTitles(in: second), ["Elsewhere"])
    }

    /// Deletes a place the way the app did before `ModelDeletion`. Only on
    /// iOS 17 are the entries still there when the store is opened again:
    /// later systems take them with the place, and the sweep finds nothing.
    func testWhatDeletingAPlaceLeftBehindIsTakenFromAStoreOpenedAgain() throws {
        let url = try makeStoreURL()
        do {
            let first = try openStore(at: url)
            let context = first.mainContext
            let place = makePlace(in: context)
            let stay = Visit(arrivalDate: arrival, place: place)
            context.insert(stay)
            makeEntry("Left behind", body: "Words", at: place, in: context)
            makeEntry("Left behind, of a stay there", photos: ["gone.jpg"], at: place, in: context).visit = stay
            makeEntry("Elsewhere", at: makePlace(in: context), in: context)
            try context.save()

            for visit in place.visits {
                context.delete(visit)
            }
            context.delete(place)
            try context.save()
        }

        let second = try openStore(at: url)
        try OrphanedEntries.sweep(in: second.mainContext, photoExists: nothingOnDisk)

        XCTAssertEqual(try savedTitles(in: second), ["Elsewhere"])
    }

    func testASweepThatCannotBeSavedLeavesNothingPendingAndIsTriedAgain() throws {
        let url = try makeStoreURL()
        do {
            let first = try openStore(at: url)
            makeEntry("Ghost", in: first.mainContext)
            try first.mainContext.save()
        }
        do {
            let readOnly = try openStore(at: url, allowsSave: false)

            OrphanedEntries.sweepOnce(in: readOnly, defaults: defaults, photosOnDisk: { [] })

            XCTAssertFalse(isMarkedAsSwept)
            XCTAssertFalse(readOnly.mainContext.hasChanges)
            XCTAssertEqual(try readOnly.mainContext.fetch(FetchDescriptor<JournalEntry>()).map(\.title), ["Ghost"])
        }

        let writable = try openStore(at: url)
        OrphanedEntries.sweepOnce(in: writable, defaults: defaults, photosOnDisk: { [] })

        XCTAssertTrue(isMarkedAsSwept)
        XCTAssertEqual(try savedTitles(in: writable), [])
    }
}
