import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class MapPlacesTests: XCTestCase {

    private var container: ModelContainer!
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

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

    private func makePlace(_ name: String, visitedDaysAgo days: Double?, category: String? = nil, city: String? = nil) -> Place {
        let place = Place(name: name, latitude: 37.77, longitude: -122.42, category: category, city: city)
        container.mainContext.insert(place)
        if let days {
            let arrival = now.addingTimeInterval(-days * 86_400)
            place.visits.append(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(3600), place: place))
        }
        return place
    }

    private func addEntry(to place: Place) {
        let entry = JournalEntry(title: "Note", body: "", date: now, photoAssetIdentifiers: [])
        container.mainContext.insert(entry)
        place.journalEntries.append(entry)
    }

    private func names(_ rankings: [PlaceRanking]) -> [String] {
        rankings.map(\.place.name)
    }

    func testAFrequentPlaceKeepsItsFigures() throws {
        let home = makePlace("Home", visitedDaysAgo: 2)
        let monthly = [PlaceRanking(place: home, qualifiedStays: 7, totalMinutes: 420)]

        let rankings = MapPlaces.rankings(places: [home], monthly: monthly, now: now)

        XCTAssertEqual(rankings.count, 1)
        let ranking = try XCTUnwrap(rankings.first)
        XCTAssertEqual(ranking.qualifiedStays, 7)
        XCTAssertEqual(ranking.totalMinutes, 420)
    }

    func testARecentPlaceThatIsNotFrequentIsStillOnTheMap() {
        let home = makePlace("Home", visitedDaysAgo: 2)
        let busStop = makePlace("Bus stop", visitedDaysAgo: 29)
        let monthly = [PlaceRanking(place: home, qualifiedStays: 7, totalMinutes: 420)]

        let rankings = MapPlaces.rankings(places: [busStop, home], monthly: monthly, now: now)

        XCTAssertEqual(names(rankings), ["Home", "Bus stop"])
    }

    func testAnOldPlaceStaysOnTheMapOnlyWithAJournalEntry() {
        let forgotten = makePlace("Forgotten", visitedDaysAgo: 31)
        let written = makePlace("Written about", visitedDaysAgo: 400)
        addEntry(to: written)

        let rankings = MapPlaces.rankings(places: [forgotten, written], monthly: [], now: now)

        XCTAssertEqual(names(rankings), ["Written about"])
    }

    func testOnlyTheFiftyMostFrequentKeepTheirFigures() {
        let places = (0..<52).map { makePlace("Place \($0)", visitedDaysAgo: 1) }
        let monthly = places.map { PlaceRanking(place: $0, qualifiedStays: 3, totalMinutes: 180) }

        let rankings = MapPlaces.rankings(places: places, monthly: monthly, now: now)

        XCTAssertEqual(rankings.count, 52)
        XCTAssertEqual(rankings.filter { $0.qualifiedStays == 3 }.count, 50)
    }

    func testTwoPlacesWithOneIdentifierMakeOnePin() {
        let first = makePlace("First", visitedDaysAgo: 1)
        let second = makePlace("Second", visitedDaysAgo: 1)
        second.id = first.id

        let rankings = MapPlaces.rankings(places: [first, second], monthly: [], now: now)

        XCTAssertEqual(names(rankings), ["First"])
    }

    func testAVisitThirtyDaysAgoIsStillRecent() {
        let edge = makePlace("Edge", visitedDaysAgo: 30)

        XCTAssertEqual(names(MapPlaces.rankings(places: [edge], monthly: [], now: now)), ["Edge"])
    }

    func testAFilterDoesNotBringBackAPlaceTheMapLeftOut() {
        let old = makePlace("Old park", visitedDaysAgo: 90, category: "Park")
        let recent = makePlace("Discovery Park", visitedDaysAgo: 3, category: "Park")

        XCTAssertEqual(
            names(MapPlaces.rankings(places: [old, recent], monthly: [], filters: PlaceFilters(category: "Park"), now: now)),
            ["Discovery Park"]
        )
    }

    func testFiltersNarrowTheMap() {
        let cafe = makePlace("Blue Bottle", visitedDaysAgo: 1, category: "Cafe", city: "San Francisco")
        let park = makePlace("Discovery Park", visitedDaysAgo: 1, category: "Park", city: "Seattle")
        let monthly = [
            PlaceRanking(place: cafe, qualifiedStays: 2, totalMinutes: 60),
            PlaceRanking(place: park, qualifiedStays: 1, totalMinutes: 30),
        ]

        XCTAssertEqual(
            names(MapPlaces.rankings(places: [cafe, park], monthly: monthly, filters: PlaceFilters(category: "Park"), now: now)),
            ["Discovery Park"]
        )
        XCTAssertEqual(
            names(MapPlaces.rankings(places: [cafe, park], monthly: monthly, filters: PlaceFilters(city: "San Francisco"), now: now)),
            ["Blue Bottle"]
        )
        XCTAssertEqual(
            MapPlaces.rankings(places: [cafe, park], monthly: monthly, filters: PlaceFilters(category: "Cafe", city: "Seattle"), now: now).count,
            0
        )
    }
}
