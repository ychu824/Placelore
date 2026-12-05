import XCTest
import Combine
import SwiftData
@testable import PlaceNotes

@MainActor
final class StoreSavesTests: XCTestCase {

    /// iOS 17 never posts `ModelContext.didSave` (seen on 17.2): a map
    /// that waited for it alone would not hear of a stay saved there.
    func testASaveOfTheStoreIsHeardOnThisSystem() async throws {
        let container = try ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let heard = expectation(description: "the save is heard")
        heard.assertForOverFulfill = false
        let listening = StoreSaves.publisher.sink { heard.fulfill() }

        container.mainContext.insert(Place(name: "Saved", latitude: 0, longitude: 0))
        try container.mainContext.save()

        await fulfillment(of: [heard], timeout: 2)
        listening.cancel()
    }

    /// SwiftUI cannot tell a publisher made again at each drawing from the
    /// last one, and subscribes again: a save heard just before is lost on
    /// its way to the main thread (seen on 17.2 and 26.2).
    func testTheSavesAreOnePublisherForTheAppsLife() {
        let first = box(of: StoreSaves.publisher)
        let second = box(of: StoreSaves.publisher)
        XCTAssertNotNil(first)
        XCTAssertTrue(first === second)
    }

    private func box(of publisher: AnyPublisher<Void, Never>) -> AnyObject? {
        Mirror(reflecting: publisher).children.first { $0.label == "box" }.map { $0.value as AnyObject }
    }

    /// Heard on the main thread, where the map asks the store, whichever
    /// thread saved.
    func testASaveOffTheMainThreadIsHeardOnIt() async throws {
        let container = try ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let heard = expectation(description: "the save is heard")
        heard.assertForOverFulfill = false
        var onMain = true
        let listening = StoreSaves.publisher.sink {
            onMain = onMain && Thread.isMainThread
            heard.fulfill()
        }

        try await Task.detached {
            XCTAssertFalse(Thread.isMainThread)
            let context = ModelContext(container)
            context.insert(Place(name: "Saved", latitude: 0, longitude: 0))
            try context.save()
        }.value

        await fulfillment(of: [heard], timeout: 2)
        listening.cancel()
        XCTAssertTrue(onMain)
    }
}
