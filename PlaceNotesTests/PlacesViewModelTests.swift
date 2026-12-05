import XCTest
import Combine
import SwiftData
@testable import PlaceNotes

@MainActor
final class PlacesViewModelTests: XCTestCase {

    private var container: ModelContainer!
    private var viewModel: PlacesViewModel!
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    override func setUp() {
        super.setUp()
        container = try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        viewModel = PlacesViewModel()
    }

    override func tearDown() {
        viewModel = nil
        container = nil
        super.tearDown()
    }

    private var context: ModelContext { container.mainContext }

    private var names: [String] { viewModel.mapRankings.map(\.place.name) }

    /// As `LocationManager` records one: from the stay's side, and inserted.
    @discardableResult
    private func recordStay(at place: Place, daysAgo days: Double, minutes: Double? = 120) -> Visit {
        let arrival = now.addingTimeInterval(-days * 86_400)
        let stay = Visit(
            arrivalDate: arrival,
            departureDate: minutes.map { arrival.addingTimeInterval($0 * 60) },
            place: place
        )
        context.insert(stay)
        return stay
    }

    private func makePlace(_ name: String, stayedDaysAgo days: Double) throws -> Place {
        let place = Place(name: name, latitude: 37.77, longitude: -122.42)
        context.insert(place)
        recordStay(at: place, daysAgo: days)
        try context.save()
        return place
    }

    @discardableResult
    private func fileEntry(at place: Place, datedDaysAgo days: Double = 0) -> JournalEntry {
        // As a capture files one: from the entry's side.
        let entry = JournalEntry(title: "Note", body: "", date: now.addingTimeInterval(-days * 86_400), photoAssetIdentifiers: [])
        entry.place = place
        context.insert(entry)
        return entry
    }

    private func read(_ places: [Place], filters: PlaceFilters = PlaceFilters(), range: MapTimeRange = .month) {
        viewModel.refresh(places: places, filters: filters, range: range, in: context, now: now)
    }

    /// iOS 17 does not tell a place that a stay or an entry was given to
    /// it from the other side (seen on 17.2). Asked of the system itself,
    /// not of the view model.
    private func skipUnlessAPlaceIsToldOfAStayGivenToIt() async throws {
        try await skipUnlessAPlaceIsTold(of: "a stay given to it", reading: { _ = $0.visits.count }) { place in
            self.context.insert(Visit(arrivalDate: self.now, place: place))
        }
    }

    private func skipUnlessAPlaceIsToldOfAnEntryFiledAtIt() async throws {
        try await skipUnlessAPlaceIsTold(of: "an entry filed at it", reading: { _ = $0.journalEntries.count }) { place in
            self.fileEntry(at: place)
        }
    }

    private func skipUnlessAPlaceIsTold(
        of what: String,
        reading read: (Place) -> Void,
        change: (Place) -> Void
    ) async throws {
        let place = Place(name: "Probe", latitude: 0, longitude: 0)
        context.insert(place)
        try context.save()
        let told = expectation(description: "the place is told")
        told.assertForOverFulfill = false
        withObservationTracking {
            read(place)
        } onChange: {
            told.fulfill()
        }
        change(place)
        try context.save()
        let outcome = await XCTWaiter().fulfillment(of: [told], timeout: 1)
        context.delete(place)
        try context.save()
        try XCTSkipIf(outcome != .completed, "this system does not tell a place of \(what)")
    }

    private func waitUntilOutOfDate() async {
        let noticed = expectation(description: "the change is noticed")
        let watching = viewModel.$isOutOfDate.filter { $0 }.first().sink { _ in noticed.fulfill() }
        await fulfillment(of: [noticed], timeout: 10)
        watching.cancel()
    }

    private func waitAndStayUpToDate() async {
        let noticed = expectation(description: "a change is noticed")
        noticed.isInverted = true
        let watching = viewModel.$isOutOfDate.filter { $0 }.first().sink { _ in noticed.fulfill() }
        await fulfillment(of: [noticed], timeout: 0.3)
        watching.cancel()
        // A notice held up past the wait would still be on its way.
        await Task.yield()
        XCTAssertFalse(viewModel.isOutOfDate)
    }

    func testARefreshReadsTheMapsPlacesForTheRange() throws {
        let recent = try makePlace("Recent", stayedDaysAgo: 3)
        let old = try makePlace("Old", stayedDaysAgo: 200)

        read([recent, old])
        XCTAssertEqual(names, ["Recent"])
        XCTAssertFalse(viewModel.isOutOfDate)

        read([recent, old], range: .allTime)
        XCTAssertEqual(names, ["Recent", "Old"])
    }

    func testARefreshNarrowsTheMapsPlacesByTheFilters() throws {
        let park = try makePlace("Park", stayedDaysAgo: 3)
        park.category = "Park"
        let cafe = try makePlace("Cafe", stayedDaysAgo: 3)
        cafe.category = "Cafe"

        read([park, cafe], filters: PlaceFilters(category: "Park"))

        XCTAssertEqual(names, ["Park"])
    }

    func testAStayTooShortToListIsNotOnTheLongerRanges() throws {
        let glimpsed = Place(name: "Glimpsed", latitude: 37.77, longitude: -122.42)
        context.insert(glimpsed)
        recordStay(at: glimpsed, daysAgo: 90, minutes: Double(viewModel.minStayMinutes) - 1)
        let stayed = Place(name: "Stayed", latitude: 37.77, longitude: -122.42)
        context.insert(stayed)
        recordStay(at: stayed, daysAgo: 90, minutes: Double(viewModel.minStayMinutes))
        try context.save()

        read([glimpsed, stayed], range: .year)

        XCTAssertEqual(names, ["Stayed"])
    }

    func testARefreshRanksThePlacesStayedAtInTheLast30Days() throws {
        let minutes = Double(viewModel.minStayMinutes)
        let inside = Place(name: "Inside", latitude: 37.77, longitude: -122.42)
        context.insert(inside)
        recordStay(at: inside, daysAgo: 29.5, minutes: minutes)
        let outside = Place(name: "Outside", latitude: 37.77, longitude: -122.42)
        context.insert(outside)
        recordStay(at: outside, daysAgo: 30.5, minutes: minutes)
        try context.save()

        read([inside, outside], range: .allTime)

        XCTAssertEqual(viewModel.monthlyPlaces.map(\.place.name), ["Inside"])
    }

    func testAStayRecordedAfterTheReadIsNoticed() async throws {
        try await skipUnlessAPlaceIsToldOfAStayGivenToIt()
        let old = try makePlace("Old", stayedDaysAgo: 200)
        read([old])
        XCTAssertEqual(names, [])

        recordStay(at: old, daysAgo: 0.01, minutes: nil)
        try context.save()

        await waitUntilOutOfDate()
        XCTAssertEqual(names, [], "nothing is read again until it is asked for")
        read([old])
        XCTAssertEqual(names, ["Old"])
        XCTAssertFalse(viewModel.isOutOfDate)
    }

    func testAnEntryFiledAfterTheReadIsNoticed() async throws {
        try await skipUnlessAPlaceIsToldOfAnEntryFiledAtIt()
        let old = try makePlace("Old", stayedDaysAgo: 200)
        read([old])

        fileEntry(at: old)
        try context.save()

        await waitUntilOutOfDate()
        read([old])
        XCTAssertEqual(names, ["Old"])
    }

    /// The date is the writer's to set, in the editor.
    func testAnEntryDatedOutOfTheRangeIsNoticed() async throws {
        let viewpoint = try makePlace("Viewpoint", stayedDaysAgo: 400)
        let entry = fileEntry(at: viewpoint, datedDaysAgo: 2)
        try context.save()
        read([viewpoint])
        XCTAssertEqual(names, ["Viewpoint"])

        entry.date = now.addingTimeInterval(-200 * 86_400)
        await waitUntilOutOfDate()
        XCTAssertEqual(names, ["Viewpoint"], "the view model reads when it is told to")

        read([viewpoint])
        XCTAssertEqual(names, [])
        XCTAssertFalse(viewModel.isOutOfDate)
    }

    func testAnEntryDatedIntoTheRangeIsNoticed() async throws {
        let viewpoint = try makePlace("Viewpoint", stayedDaysAgo: 400)
        let entry = fileEntry(at: viewpoint, datedDaysAgo: 200)
        try context.save()
        read([viewpoint])
        XCTAssertEqual(names, [])

        entry.date = now
        await waitUntilOutOfDate()
        XCTAssertEqual(names, [], "the view model reads when it is told to")

        read([viewpoint])
        XCTAssertEqual(names, ["Viewpoint"])
        XCTAssertFalse(viewModel.isOutOfDate)
    }

    func testAStayThatClosesAfterTheReadIsNoticed() async throws {
        let place = Place(name: "Cafe", latitude: 37.77, longitude: -122.42)
        context.insert(place)
        let stay = recordStay(at: place, daysAgo: 0.1, minutes: nil)
        try context.save()
        read([place])

        stay.departureDate = now
        try context.save()

        await waitUntilOutOfDate()
    }

    func testAStayDeletedAfterTheReadIsNoticed() async throws {
        let place = try makePlace("Cafe", stayedDaysAgo: 3)
        read([place])
        XCTAssertEqual(names, ["Cafe"])
        let stay = try XCTUnwrap(place.visits.first)

        // As the logbook deletes one.
        place.visits.removeAll { $0.id == stay.id }
        ModelDeletion.delete(stay, in: context)
        try context.save()

        await waitUntilOutOfDate()
        read([place])
        XCTAssertEqual(names, [])
    }

    func testAChangeAfterTheNextReadIsNoticedAgain() async throws {
        let place = Place(name: "Cafe", latitude: 37.77, longitude: -122.42)
        context.insert(place)
        let stay = recordStay(at: place, daysAgo: 0.1, minutes: nil)
        try context.save()
        read([place])
        stay.departureDate = now.addingTimeInterval(-600)
        await waitUntilOutOfDate()
        read([place])
        XCTAssertFalse(viewModel.isOutOfDate)

        stay.departureDate = now

        await waitUntilOutOfDate()
    }

    func testAChangeThatARefreshHasAlreadyReadDoesNotOutdateIt() async throws {
        let place = Place(name: "Cafe", latitude: 37.77, longitude: -122.42)
        context.insert(place)
        let stay = recordStay(at: place, daysAgo: 0.1, minutes: nil)
        try context.save()
        read([place])
        stay.departureDate = now
        // Before the notice of the first read's change has come in.
        read([place])

        await waitAndStayUpToDate()
    }

    // MARK: - What is not announced

    /// Each read ends the listening of the one before it, and that is not
    /// a change of the places.
    func testAReadAgainDoesNotOutdateTheRead() async throws {
        let recent = try makePlace("Recent", stayedDaysAgo: 3)
        read([recent])
        read([recent], range: .allTime)
        read([recent])

        await waitAndStayUpToDate()
    }

    func testARefreshIsNotBehindTheStore() throws {
        let recent = try makePlace("Recent", stayedDaysAgo: 3)
        fileEntry(at: recent)
        try context.save()

        read([recent])

        XCTAssertFalse(viewModel.isBehind(context, now: now))
    }

    /// Not known to be empty yet: saying so would flash by.
    func testBeforeTheFirstReadNothingIsSaidOfAnEmptyMap() {
        XCTAssertNil(viewModel.emptiness)
    }

    func testAnEmptyRangeWithOlderPlacesSaysWhichRange() throws {
        let old = try makePlace("Old", stayedDaysAgo: 500)

        read([old])
        XCTAssertEqual(viewModel.emptiness, .noneInMonth)

        read([old], range: .year)
        XCTAssertEqual(viewModel.emptiness, .noneInYear)

        read([old], range: .allTime)
        XCTAssertEqual(names, ["Old"])
        XCTAssertNil(viewModel.emptiness)
    }

    /// Naming the range would say there are older places, and offer a
    /// second empty map.
    func testWithNoPlaceOfAnyTimeTheMapSaysThereAreNone() throws {
        read([])
        XCTAssertEqual(viewModel.emptiness, .noPlaces)

        read([], range: .year)
        XCTAssertEqual(viewModel.emptiness, .noPlaces)

        read([], range: .allTime)
        XCTAssertEqual(viewModel.emptiness, .noPlaces)
    }

    /// The list shows them under the same filters.
    func testFiltersThatOnlyOlderPlacesMatchSayTheRange() throws {
        let recent = try makePlace("Recent", stayedDaysAgo: 3)
        let tower = try makePlace("Tower", stayedDaysAgo: 250)
        tower.city = "Tokyo"
        let tokyo = PlaceFilters(city: "Tokyo")

        read([recent, tower], filters: tokyo)
        XCTAssertEqual(names, [])
        XCTAssertEqual(viewModel.emptiness, .noMatchInMonth)

        read([recent, tower], filters: tokyo, range: .allTime)
        XCTAssertEqual(names, ["Tower"])
        XCTAssertNil(viewModel.emptiness)
    }

    func testFiltersThatNoPlaceOfAnyTimeMatchesSaySo() throws {
        let recent = try makePlace("Recent", stayedDaysAgo: 3)

        read([recent], filters: PlaceFilters(category: "Park"))

        XCTAssertEqual(names, [])
        XCTAssertEqual(viewModel.emptiness, .noMatch)
    }

    /// Clusters are gathered around the place their pill leads with, the
    /// most visited; the map's own order stays this month's.
    func testTheMapsPlacesAreAlsoGivenMostVisitedFirst() throws {
        let office = try makePlace("Office", stayedDaysAgo: 2)
        recordStay(at: office, daysAgo: 3)
        recordStay(at: office, daysAgo: 4)
        let home = try makePlace("Home", stayedDaysAgo: 5)
        for daysAgo in 100...108 { recordStay(at: home, daysAgo: Double(daysAgo)) }
        let shop = try makePlace("Shop", stayedDaysAgo: 200)
        let park = try makePlace("Park", stayedDaysAgo: 300)
        try context.save()

        read([shop, office, park, home], range: .allTime)

        XCTAssertEqual(Array(names.prefix(2)), ["Office", "Home"])
        let theRest = names.filter { $0 == "Shop" || $0 == "Park" }
        XCTAssertEqual(viewModel.mapClusterOrder.map(\.place.name), ["Home", "Office"] + theRest)
    }

    /// What is said is of the places as they were read, like the pins.
    /// The map keeps the frequent place of an identifier, whatever the
    /// filters say of it, and so does what is said of any time.
    func testOfTwoPlacesWithOneIdentifierTheFrequentOneIsAskedFirst() throws {
        let old = try makePlace("Old", stayedDaysAgo: 200)
        let home = try makePlace("Home", stayedDaysAgo: 1)
        old.id = home.id
        old.category = "Park"
        home.category = "Museum"

        read([old, home], filters: PlaceFilters(category: "Park"))

        XCTAssertEqual(names, [])
        XCTAssertEqual(viewModel.emptiness, .noMatch)
    }

    func testTheFiltersOfTheLastReadAreKept() throws {
        XCTAssertNil(viewModel.readFilters)
        let park = PlaceFilters(category: "Park")

        read([], filters: park)
        XCTAssertEqual(viewModel.readFilters, park)

        read([])
        XCTAssertEqual(viewModel.readFilters, PlaceFilters())
    }

    func testAReadWithAPlaceTakesBackWhatWasSaid() throws {
        let old = try makePlace("Old", stayedDaysAgo: 200)
        read([old])
        XCTAssertEqual(viewModel.emptiness, .noneInMonth)

        read([old], range: .year)

        XCTAssertEqual(names, ["Old"])
        XCTAssertNil(viewModel.emptiness)
    }

    func testBeforeAnyRefreshTheMapIsBehind() {
        XCTAssertTrue(viewModel.isBehind(context, now: now))
    }

    func testAStayRecordedSinceLeavesTheMapBehindOnEverySystem() throws {
        let old = try makePlace("Old", stayedDaysAgo: 200)
        read([old])

        recordStay(at: old, daysAgo: 0.01, minutes: nil)
        try context.save()

        XCTAssertTrue(viewModel.isBehind(context, now: now))
        read([old])
        XCTAssertFalse(viewModel.isBehind(context, now: now))
        XCTAssertEqual(names, ["Old"])
    }

    func testAnEntryFiledSinceLeavesTheMapBehindOnEverySystem() throws {
        let old = try makePlace("Old", stayedDaysAgo: 200)
        read([old])

        fileEntry(at: old)
        try context.save()

        XCTAssertTrue(viewModel.isBehind(context, now: now))
        read([old])
        XCTAssertEqual(names, ["Old"])
    }

    func testAStayDeletedSinceLeavesTheMapBehind() throws {
        let place = try makePlace("Cafe", stayedDaysAgo: 3)
        read([place])
        let stay = try XCTUnwrap(place.visits.first)

        place.visits.removeAll { $0.id == stay.id }
        ModelDeletion.delete(stay, in: context)
        try context.save()

        XCTAssertTrue(viewModel.isBehind(context, now: now))
    }

    /// As the undo of a capture deletes one: without taking it from its
    /// place first.
    func testAStayDeletedWhereItStandsLeavesTheMapBehind() throws {
        let place = try makePlace("Cafe", stayedDaysAgo: 3)
        read([place])
        let stay = try XCTUnwrap(place.visits.first)

        ModelDeletion.delete(stay, in: context)
        try context.save()

        XCTAssertTrue(viewModel.isBehind(context, now: now))
    }

    /// The last 30 days are other days after a night.
    func testOnAnotherDayTheMapIsBehind() throws {
        let place = try makePlace("Cafe", stayedDaysAgo: 3)
        read([place])

        let midnight = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)))
        XCTAssertFalse(viewModel.isBehind(context, now: now))
        XCTAssertFalse(viewModel.isBehind(context, now: midnight.addingTimeInterval(-60)))
        XCTAssertTrue(viewModel.isBehind(context, now: midnight.addingTimeInterval(60)))
        XCTAssertTrue(viewModel.isBehind(context, now: now.addingTimeInterval(86_400)))
        XCTAssertTrue(viewModel.isBehind(context, now: now.addingTimeInterval(40 * 86_400)))
    }

    func testANoticedChangeLeavesTheMapBehindToo() async throws {
        let place = Place(name: "Cafe", latitude: 37.77, longitude: -122.42)
        context.insert(place)
        let stay = recordStay(at: place, daysAgo: 0.1, minutes: nil)
        try context.save()
        read([place])
        XCTAssertFalse(viewModel.isBehind(context, now: now))

        stay.departureDate = now

        await waitUntilOutOfDate()
        XCTAssertTrue(viewModel.isBehind(context, now: now))
    }

    func testNothingIsNoticedWhileNothingChanges() async throws {
        let recent = try makePlace("Recent", stayedDaysAgo: 3)
        read([recent])

        await waitAndStayUpToDate()
    }
}
