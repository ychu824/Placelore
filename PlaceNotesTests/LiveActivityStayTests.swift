import XCTest
import SwiftData
import CoreLocation
import Combine
@testable import PlaceNotes

/// The island shows what the Now-at card in Journal shows: the stay the
/// user is in, read again from the store each time it may have changed.
@MainActor
final class LiveActivityStayTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private let arrival = Date(timeIntervalSince1970: 1_780_000_000)
    private var now: Date { arrival.addingTimeInterval(3_600) }
    private var userLocation: CLLocation?

    override func setUp() {
        super.setUp()
        container = try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        userLocation = nil
    }

    override func tearDown() {
        container = nil
        super.tearDown()
    }

    @discardableResult
    private func openStay(at name: String, earlierVisits: Int = 0) throws -> Visit {
        let place = Place(name: name, latitude: 47.61, longitude: -122.33)
        context.insert(place)
        for day in 0..<earlierVisits {
            let before = arrival.addingTimeInterval(-Double(day + 1) * 86_400)
            context.insert(Visit(arrivalDate: before, departureDate: before.addingTimeInterval(3_600), place: place))
        }
        let visit = Visit(arrivalDate: arrival, departureDate: nil, place: place)
        context.insert(visit)
        try context.save()
        return visit
    }

    private let saves = PassthroughSubject<Void, Never>()

    /// Made as the app makes it.
    private func manager() -> LiveActivityManager {
        LiveActivityManager.following(
            context,
            location: { [unowned self] in self.userLocation },
            saves: saves.eraseToAnyPublisher(),
            now: { [unowned self] in self.now }
        )
    }

    /// A manager whose island already shows what there is to show.
    private func showing() -> LiveActivityManager {
        let manager = manager()
        _ = manager.change()
        return manager
    }

    func testTheIslandShowsTheStayTheUserIsIn() throws {
        let visit = try openStay(at: "Cafe Allegro", earlierVisits: 2)
        visit.place?.customEmoji = "☕️"
        try context.save()

        let state = LiveActivityManager.currentState(in: context, userLocation: nil, now: now)

        XCTAssertEqual(state.placeName, "Cafe Allegro")
        XCTAssertEqual(state.placeEmoji, "☕️")
        XCTAssertEqual(state.arrivalDate, arrival)
        XCTAssertEqual(state.priorVisitCount, 2)
    }

    /// An island started in the middle of a stay, as after a cold launch,
    /// shows it at once: no new stay is recorded for one already open.
    func testAnIslandStartedDuringAStayShowsIt() throws {
        try openStay(at: "Cafe Allegro")

        XCTAssertEqual(manager().startingState().placeName, "Cafe Allegro")
    }

    /// What a new island starts with is on show: the next save sends
    /// nothing again.
    func testAnIslandsFirstStateIsNotSentAgain() throws {
        try openStay(at: "Cafe Allegro")
        let manager = manager()
        _ = manager.startingState()

        XCTAssertNil(manager.change())
    }

    func testWithNoStayTheIslandShowsNoPlace() {
        XCTAssertNil(manager().startingState().placeName)
    }

    /// The island showed the old place's name until the next stay.
    func testAStayMovedToAnotherPlaceShowsItsNewPlace() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing()

        StayCorrection.move(visit, to: PlaceCandidate(
            name: "Bakery Nouveau", latitude: 47.6101, longitude: -122.3301,
            category: "Bakery", city: "Seattle", state: "WA", distanceMeters: 40
        ), in: context)

        XCTAssertEqual(manager.change()?.placeName, "Bakery Nouveau")
    }

    func testARenamedPlaceIsShownByItsNewName() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing()

        visit.place?.nickname = "The usual"
        try context.save()

        XCTAssertEqual(manager.change()?.placeName, "The usual")
    }

    func testANewEmojiIsShown() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing()

        visit.place?.customEmoji = "🥐"
        try context.save()

        XCTAssertEqual(manager.change()?.placeEmoji, "🥐")
    }

    /// Every save of the store asks: one that changed nothing on show sends
    /// nothing.
    func testASaveThatChangesNothingOnShowSendsNothing() throws {
        try openStay(at: "Cafe Allegro")
        let manager = showing()

        context.insert(Place(name: "Elsewhere", latitude: 0, longitude: 0))
        try context.save()

        XCTAssertNil(manager.change())
    }

    func testAChangeIsSentOnce() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing()
        visit.place?.nickname = "The usual"
        try context.save()

        XCTAssertNotNil(manager.change())
        XCTAssertNil(manager.change())
    }

    /// The island went on showing the place, and the time spent there kept
    /// growing, until the next stay; the Now-at card shows nothing.
    func testTheStayEndingTakesThePlaceOffTheIsland() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing()

        visit.departureDate = now
        try context.save()

        let cleared = try XCTUnwrap(manager.change())
        XCTAssertNil(cleared.placeName)
    }

    func testADeletedStayIsTakenOffTheIsland() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing()

        context.delete(visit)
        try context.save()

        let cleared = try XCTUnwrap(manager.change())
        XCTAssertNil(cleared.placeName)
    }

    /// A visit iOS reports late, already ended, is not where the user is:
    /// it took the island from the stay they were in.
    func testAStayReportedLateWithItsEndDoesNotReplaceTheStayTheUserIsIn() throws {
        try openStay(at: "Cafe Allegro")
        let manager = showing()

        let earlier = Place(name: "Library", latitude: 47.62, longitude: -122.31)
        context.insert(earlier)
        context.insert(Visit(arrivalDate: arrival.addingTimeInterval(-7_200), departureDate: arrival.addingTimeInterval(-3_600), place: earlier))
        try context.save()

        XCTAssertNil(manager.change())
    }

    func testTheUserAtThePlaceSeesIt() throws {
        try openStay(at: "Cafe Allegro")
        userLocation = CLLocation(latitude: 47.6102, longitude: -122.3302)

        XCTAssertEqual(manager().startingState().placeName, "Cafe Allegro")
    }

    /// Away from the place, as the Now-at card is gone, so is the place on
    /// the island.
    func testTheUserAwayFromThePlaceTakesItOffTheIsland() throws {
        try openStay(at: "Cafe Allegro")
        let manager = showing()

        userLocation = CLLocation(latitude: 47.70, longitude: -122.33)

        let cleared = try XCTUnwrap(manager.change())
        XCTAssertNil(cleared.placeName)
    }

    /// The island follows every save of the store itself: after iOS
    /// launches the app in the background there is no screen to pass them on.
    func testTheIslandFollowsTheStoresSaves() throws {
        try openStay(at: "Cafe Allegro")
        let manager = manager()

        saves.send()

        XCTAssertNil(manager.change(), "the save already sent the stay")
    }

    /// A paused tracking ends the island: what it showed is not on show on
    /// the next one.
    func testPausingForgetsWhatWasShown() throws {
        try openStay(at: "Cafe Allegro")
        let manager = showing()

        manager.sync(status: .paused)

        XCTAssertEqual(manager.change()?.placeName, "Cafe Allegro")
    }
}
