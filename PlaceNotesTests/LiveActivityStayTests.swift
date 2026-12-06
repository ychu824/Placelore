import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class LiveActivityStayTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var defaults: UserDefaults!
    private let suite = "LiveActivityStayTests"

    override func setUp() {
        super.setUp()
        container = try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = nil
        container = nil
        super.tearDown()
    }

    private let arrival = Date(timeIntervalSince1970: 1_780_000_000)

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

    private func showing(_ visit: Visit) -> LiveActivityManager {
        let manager = LiveActivityManager(defaults: defaults)
        manager.show(visit)
        return manager
    }

    func testTheIslandShowsTheStaysPlace() throws {
        let visit = try openStay(at: "Cafe Allegro", earlierVisits: 2)
        visit.place?.customEmoji = "☕️"

        let state = try XCTUnwrap(LiveActivityManager.state(for: visit))

        XCTAssertEqual(state.placeName, "Cafe Allegro")
        XCTAssertEqual(state.placeEmoji, "☕️")
        XCTAssertEqual(state.arrivalDate, arrival)
        XCTAssertEqual(state.priorVisitCount, 2)
    }

    /// The island showed the old place's name until the next stay.
    func testAStayMovedToAnotherPlaceShowsItsNewPlace() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing(visit)

        StayCorrection.move(visit, to: PlaceCandidate(
            name: "Bakery Nouveau", latitude: 47.6101, longitude: -122.3301,
            category: "Bakery", city: "Seattle", state: "WA", distanceMeters: 40
        ), in: context)

        XCTAssertEqual(manager.change(in: context)?.placeName, "Bakery Nouveau")
    }

    func testARenamedPlaceIsShownByItsNewName() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing(visit)

        visit.place?.nickname = "The usual"
        try context.save()

        XCTAssertEqual(manager.change(in: context)?.placeName, "The usual")
    }

    func testANewEmojiIsShown() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing(visit)

        visit.place?.customEmoji = "🥐"
        try context.save()

        XCTAssertEqual(manager.change(in: context)?.placeEmoji, "🥐")
    }

    /// Every save of the store asks: one that changed nothing on show sends
    /// nothing.
    func testASaveThatChangesNothingOnShowSendsNothing() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing(visit)

        context.insert(Place(name: "Elsewhere", latitude: 0, longitude: 0))
        try context.save()

        XCTAssertNil(manager.change(in: context))
    }

    /// The most common save of the stay on show: it ends. The island goes
    /// on showing where it was until the next stay, as it did.
    func testTheStayEndingSendsNothing() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing(visit)

        visit.departureDate = arrival.addingTimeInterval(3_600)
        try context.save()

        XCTAssertNil(manager.change(in: context))
    }

    /// A change is sent once: asked again, there is nothing new.
    func testAChangeIsSentOnce() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing(visit)
        visit.place?.nickname = "The usual"
        try context.save()

        XCTAssertNotNil(manager.change(in: context))
        XCTAssertNil(manager.change(in: context))
    }

    /// A deleted place has no name left to show.
    func testADeletedStayIsTakenOffTheIslandOnce() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing(visit)

        context.delete(visit)
        try context.save()

        let cleared = try XCTUnwrap(manager.change(in: context))
        XCTAssertNil(cleared.placeName)
        XCTAssertNil(manager.change(in: context))
    }

    func testNothingShownFollowsNothing() throws {
        _ = try openStay(at: "Cafe Allegro")
        XCTAssertNil(LiveActivityManager(defaults: defaults).change(in: context))
    }

    /// A paused tracking ends the island, and the one that starts again
    /// shows no place: the stay before the pause is not followed into it.
    func testPausingForgetsTheStayOnShow() throws {
        let visit = try openStay(at: "Cafe Allegro")
        let manager = showing(visit)

        manager.sync(status: .paused)
        visit.place?.nickname = "The usual"
        try context.save()

        XCTAssertNil(manager.change(in: context))
    }

    /// The island outlives the app: launched again, it still follows the
    /// stay it shows.
    func testTheStayOnShowIsFollowedAfterARelaunch() throws {
        let visit = try openStay(at: "Cafe Allegro")
        _ = showing(visit)

        let relaunched = LiveActivityManager(defaults: defaults)
        visit.place?.nickname = "The usual"
        try context.save()

        XCTAssertEqual(relaunched.change(in: context)?.placeName, "The usual")
    }
}
