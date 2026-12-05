import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class MapPlacesTests: XCTestCase {

    private var container: ModelContainer!
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let minStay = 10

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

    private func makePlace(
        _ name: String,
        visitedDaysAgo days: Double?,
        minutes: Double = 60,
        category: String? = nil,
        city: String? = nil
    ) -> Place {
        let place = Place(name: name, latitude: 37.77, longitude: -122.42, category: category, city: city)
        container.mainContext.insert(place)
        if let days {
            let arrival = now.addingTimeInterval(-days * 86_400)
            place.visits.append(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(minutes * 60), place: place))
        }
        return place
    }

    private func rankings(
        _ places: [Place],
        monthly: [PlaceRanking] = [],
        filters: PlaceFilters = PlaceFilters(),
        range: MapTimeRange
    ) -> [PlaceRanking] {
        MapPlaces.rankings(places: places, monthly: monthly, filters: filters, range: range, minStayMinutes: minStay, now: now)
    }

    @discardableResult
    private func addEntry(to place: Place, datedDaysAgo days: Double = 0) -> JournalEntry {
        addEntry(to: place, dated: now.addingTimeInterval(-days * 86_400))
    }

    @discardableResult
    private func addEntry(to place: Place, dated date: Date) -> JournalEntry {
        let entry = JournalEntry(title: "Note", body: "", date: date, photoAssetIdentifiers: [])
        container.mainContext.insert(entry)
        place.journalEntries.append(entry)
        return entry
    }

    private func hasPlaceOfAnyTime(
        _ places: [Place],
        monthly: [PlaceRanking] = [],
        filters: PlaceFilters = PlaceFilters()
    ) -> Bool {
        MapPlaces.hasPlaceOfAnyTime(places, monthly: monthly, filters: filters, minStayMinutes: minStay, now: now)
    }

    /// The first moment of the day a range begins on.
    private func firstDay(of range: MapTimeRange) throws -> Date {
        Calendar.current.startOfDay(for: try XCTUnwrap(range.start(before: now)))
    }

    private func names(_ rankings: [PlaceRanking]) -> [String] {
        rankings.map(\.place.name)
    }

    func testAnOldStayLongEnoughToListIsAPlaceOfAnyTime() {
        let old = makePlace("Old", visitedDaysAgo: 900)

        XCTAssertTrue(hasPlaceOfAnyTime([old]))
    }

    func testAnOldEntryIsAPlaceOfAnyTime() {
        let noted = makePlace("Noted", visitedDaysAgo: nil)
        addEntry(to: noted, datedDaysAgo: 900)

        XCTAssertTrue(hasPlaceOfAnyTime([noted]))
    }

    func testAStayTooShortToListAndLongAgoIsNoPlaceOfAnyTime() {
        let passedBy = makePlace("Passed by", visitedDaysAgo: 200, minutes: 3)
        let unvisited = makePlace("Unvisited", visitedDaysAgo: nil)

        XCTAssertFalse(hasPlaceOfAnyTime([passedBy, unvisited]))
        XCTAssertFalse(hasPlaceOfAnyTime([]))
    }

    func testThePlacesOfAnyTimeAreNarrowedByTheFilters() {
        let cafe = makePlace("Cafe", visitedDaysAgo: 200, category: "Café", city: "Tokyo")

        XCTAssertTrue(hasPlaceOfAnyTime([cafe], filters: PlaceFilters(category: "Café")))
        XCTAssertTrue(hasPlaceOfAnyTime([cafe], filters: PlaceFilters(city: "Tokyo")))
        XCTAssertFalse(hasPlaceOfAnyTime([cafe], filters: PlaceFilters(category: "Park")))
        XCTAssertFalse(hasPlaceOfAnyTime([cafe], filters: PlaceFilters(category: "Café", city: "Osaka")))
    }

    /// The map keeps the first of two places with one identifier, whatever
    /// the filters say of it.
    func testOfTwoPlacesWithOneIdentifierTheFirstIsThePlaceOfAnyTime() {
        let first = makePlace("First", visitedDaysAgo: 200, category: "Museum")
        let second = makePlace("Second", visitedDaysAgo: 200, category: "Park")
        second.id = first.id
        let park = PlaceFilters(category: "Park")

        XCTAssertEqual(names(rankings([first, second], filters: park, range: .allTime)), [])
        XCTAssertFalse(hasPlaceOfAnyTime([first, second], filters: park))
    }

    func testAFrequentPlaceKeepsItsIdentifierFromAnOlderOne() {
        let home = makePlace("Home", visitedDaysAgo: 1, category: "Museum")
        let old = makePlace("Old", visitedDaysAgo: 200, category: "Park")
        old.id = home.id
        let monthly = [PlaceRanking(place: home, qualifiedStays: 7, totalMinutes: 420)]
        let park = PlaceFilters(category: "Park")

        XCTAssertEqual(names(rankings([old, home], monthly: monthly, filters: park, range: .allTime)), [])
        XCTAssertFalse(hasPlaceOfAnyTime([old, home], monthly: monthly, filters: park))
        XCTAssertTrue(hasPlaceOfAnyTime([old, home], monthly: monthly), "the frequent one, unfiltered")
    }

    func testOfTwoFrequentPlacesWithOneIdentifierTheFirstCounts() {
        let first = makePlace("First", visitedDaysAgo: 1, category: "Museum")
        let second = makePlace("Second", visitedDaysAgo: 1, category: "Park")
        second.id = first.id
        let monthly = [
            PlaceRanking(place: first, qualifiedStays: 7, totalMinutes: 420),
            PlaceRanking(place: second, qualifiedStays: 3, totalMinutes: 180),
        ]
        let park = PlaceFilters(category: "Park")

        XCTAssertEqual(names(rankings([first, second], monthly: monthly, filters: park, range: .allTime)), [])
        XCTAssertFalse(hasPlaceOfAnyTime([first, second], monthly: monthly, filters: park))
    }

    func testAPlaceBeingDeletedIsNoPlaceOfAnyTime() throws {
        let old = makePlace("Old", visitedDaysAgo: 200)
        try container.mainContext.save()
        container.mainContext.delete(old)

        XCTAssertFalse(hasPlaceOfAnyTime([old]))
    }

    /// The card's button leads to the all-time map: what is said of any
    /// time has to be what that map then shows.
    func testWhereARangeIsEmptyAnyTimeAgreesWithTheAllTimeMap() {
        let long = makePlace("Long", visitedDaysAgo: 500, category: "Park")
        let short = makePlace("Short", visitedDaysAgo: 500, minutes: 3, category: "Café")
        let noted = makePlace("Noted", visitedDaysAgo: nil, category: "Museum")
        addEntry(to: noted, datedDaysAgo: 400)
        let unvisited = makePlace("Unvisited", visitedDaysAgo: nil, category: "Bar")

        for category in ["Park", "Café", "Museum", "Bar", nil] {
            let filters = PlaceFilters(category: category)
            for places in [[long, short, noted, unvisited], [short, unvisited], [noted], []] {
                let about = "\(category ?? "no filter"), \(places.map(\.name))"
                XCTAssertEqual(names(rankings(places, filters: filters, range: .year)), [], about)
                XCTAssertEqual(
                    hasPlaceOfAnyTime(places, filters: filters),
                    !rankings(places, filters: filters, range: .allTime).isEmpty,
                    about
                )
            }
        }
    }

    func testAFrequentPlaceKeepsItsFigures() throws {
        let home = makePlace("Home", visitedDaysAgo: 2)
        let monthly = [PlaceRanking(place: home, qualifiedStays: 7, totalMinutes: 420)]

        let rankings = MapPlaces.rankings(places: [home], monthly: monthly, range: .month, minStayMinutes: minStay, now: now)

        XCTAssertEqual(rankings.count, 1)
        let ranking = try XCTUnwrap(rankings.first)
        XCTAssertEqual(ranking.qualifiedStays, 7)
        XCTAssertEqual(ranking.totalMinutes, 420)
    }

    func testARecentPlaceThatIsNotFrequentIsStillOnTheMap() {
        let home = makePlace("Home", visitedDaysAgo: 2)
        let busStop = makePlace("Bus stop", visitedDaysAgo: 29)
        let monthly = [PlaceRanking(place: home, qualifiedStays: 7, totalMinutes: 420)]

        let rankings = MapPlaces.rankings(places: [busStop, home], monthly: monthly, range: .month, minStayMinutes: minStay, now: now)

        XCTAssertEqual(names(rankings), ["Home", "Bus stop"])
    }

    func testAnOldPlaceIsOnTheMapForAnEntryOfTheLast30Days() {
        let forgotten = makePlace("Forgotten", visitedDaysAgo: 31)
        let written = makePlace("Written about", visitedDaysAgo: 400)
        addEntry(to: written, datedDaysAgo: 5)

        let rankings = MapPlaces.rankings(places: [forgotten, written], monthly: [], range: .month, minStayMinutes: minStay, now: now)

        XCTAssertEqual(names(rankings), ["Written about"])
    }

    // MARK: - Entries and the range

    /// The range is the entry's too: an old note does not keep its place on
    /// a map of the last 30 days.
    func testAnEntryPutsItsPlaceOnTheRangesThatReachItsDate() {
        let viewpoint = makePlace("Viewpoint", visitedDaysAgo: 600, minutes: 3)
        addEntry(to: viewpoint, datedDaysAgo: 200)

        XCTAssertEqual(names(rankings([viewpoint], range: .month)), [])
        XCTAssertEqual(names(rankings([viewpoint], range: .year)), ["Viewpoint"])
        XCTAssertEqual(names(rankings([viewpoint], range: .allTime)), ["Viewpoint"])
    }

    func testAnEntryOlderThanAYearIsOnAllTimeAlone() {
        let attic = makePlace("Attic", visitedDaysAgo: 800, minutes: 3)
        addEntry(to: attic, datedDaysAgo: 500)

        XCTAssertEqual(names(rankings([attic], range: .month)), [])
        XCTAssertEqual(names(rankings([attic], range: .year)), [])
        XCTAssertEqual(names(rankings([attic], range: .allTime)), ["Attic"])
    }

    /// The editor's picker shows a day and no time: an entry is of its day,
    /// whatever the time it happens to carry.
    func testAnEntryIsOfTheLast30DaysFromTheFirstMomentOfTheirFirstDay() throws {
        let firstDay = try firstDay(of: .month)
        let edge = makePlace("Edge", visitedDaysAgo: nil)
        addEntry(to: edge, dated: firstDay)
        let before = makePlace("Before", visitedDaysAgo: nil)
        addEntry(to: before, dated: firstDay.addingTimeInterval(-1))

        XCTAssertEqual(names(rankings([edge, before], range: .month)), ["Edge"])
    }

    func testAnEntryIsOfTheYearFromTheFirstMomentOfItsFirstDay() throws {
        let firstDay = try firstDay(of: .year)
        let edge = makePlace("Edge", visitedDaysAgo: nil)
        addEntry(to: edge, dated: firstDay)
        let before = makePlace("Before", visitedDaysAgo: nil)
        addEntry(to: before, dated: firstDay.addingTimeInterval(-1))

        XCTAssertEqual(names(rankings([edge, before], range: .year)), ["Edge"])
    }

    /// The picker has no last day. A place with nothing but such an entry
    /// has no other way onto the map.
    func testAnEntryDatedAheadIsOnEveryRange() {
        let plan = makePlace("Plan", visitedDaysAgo: nil)
        addEntry(to: plan, datedDaysAgo: -3)

        for range in MapTimeRange.allCases {
            XCTAssertEqual(names(rankings([plan], range: range)), ["Plan"], "\(range)")
        }
    }

    func testAnEntryBeingDeletedPutsNoPlaceOnTheMap() {
        let cafe = makePlace("Cafe", visitedDaysAgo: nil)
        let entry = addEntry(to: cafe, datedDaysAgo: 5)

        container.mainContext.delete(entry)

        XCTAssertEqual(names(rankings([cafe], range: .month)), [])
    }

    func testADeletedEntryPutsNoPlaceOnTheMap() throws {
        let cafe = makePlace("Cafe", visitedDaysAgo: nil)
        let entry = addEntry(to: cafe, datedDaysAgo: 5)
        try container.mainContext.save()
        XCTAssertEqual(names(rankings([cafe], range: .month)), ["Cafe"])

        container.mainContext.delete(entry)
        try container.mainContext.save()

        XCTAssertEqual(names(rankings([cafe], range: .month)), [])
    }

    func testFiltersNarrowThePlacesThatAreOnTheMapForAnEntry() {
        let park = makePlace("Park", visitedDaysAgo: nil, category: "Park")
        addEntry(to: park, datedDaysAgo: 5)
        let cafe = makePlace("Cafe", visitedDaysAgo: nil, category: "Cafe")
        addEntry(to: cafe, datedDaysAgo: 5)

        XCTAssertEqual(names(rankings([park, cafe], filters: PlaceFilters(category: "Park"), range: .month)), ["Park"])
    }

    func testAFrequentPlaceWithAnEntryIsOnTheMapOnceWithItsFigures() {
        let home = makePlace("Home", visitedDaysAgo: 2)
        addEntry(to: home, datedDaysAgo: 5)
        let monthly = [PlaceRanking(place: home, qualifiedStays: 7, totalMinutes: 420)]

        let onMap = rankings([home], monthly: monthly, range: .month)

        XCTAssertEqual(onMap.count, 1)
        XCTAssertEqual(onMap.first?.qualifiedStays, 7)
    }

    func testOneEntryOfTheRangeIsEnoughAmongOlderOnes() {
        let cafe = makePlace("Cafe", visitedDaysAgo: nil)
        addEntry(to: cafe, datedDaysAgo: 700)
        addEntry(to: cafe, datedDaysAgo: 10)
        addEntry(to: cafe, datedDaysAgo: 400)

        XCTAssertEqual(names(rankings([cafe], range: .month)), ["Cafe"])
    }

    /// A stay of the last 30 days is on every range however short: its old
    /// entries change nothing.
    func testARecentStayKeepsItsPlaceOnTheMapWhateverItsEntriesDates() {
        let busStop = makePlace("Bus stop", visitedDaysAgo: 5, minutes: 3)
        addEntry(to: busStop, datedDaysAgo: 900)

        XCTAssertEqual(names(rankings([busStop], range: .month)), ["Bus stop"])
    }

    func testOnlyTheFiftyMostFrequentKeepTheirFigures() {
        let places = (0..<52).map { makePlace("Place \($0)", visitedDaysAgo: 1) }
        let monthly = places.map { PlaceRanking(place: $0, qualifiedStays: 3, totalMinutes: 180) }

        let rankings = MapPlaces.rankings(places: places, monthly: monthly, range: .month, minStayMinutes: minStay, now: now)

        XCTAssertEqual(rankings.count, 52)
        XCTAssertEqual(rankings.filter { $0.qualifiedStays == 3 }.count, 50)
    }

    func testTwoPlacesWithOneIdentifierMakeOnePin() {
        let first = makePlace("First", visitedDaysAgo: 1)
        let second = makePlace("Second", visitedDaysAgo: 1)
        second.id = first.id

        let rankings = MapPlaces.rankings(places: [first, second], monthly: [], range: .month, minStayMinutes: minStay, now: now)

        XCTAssertEqual(names(rankings), ["First"])
    }

    func testAVisitThirtyDaysAgoIsStillRecent() {
        let edge = makePlace("Edge", visitedDaysAgo: 30)

        XCTAssertEqual(names(MapPlaces.rankings(places: [edge], monthly: [], range: .month, minStayMinutes: minStay, now: now)), ["Edge"])
    }

    func testAFilterDoesNotBringBackAPlaceTheMapLeftOut() {
        let old = makePlace("Old park", visitedDaysAgo: 90, category: "Park")
        let recent = makePlace("Discovery Park", visitedDaysAgo: 3, category: "Park")

        XCTAssertEqual(
            names(MapPlaces.rankings(places: [old, recent], monthly: [], filters: PlaceFilters(category: "Park"), range: .month, minStayMinutes: minStay, now: now)),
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
            names(MapPlaces.rankings(places: [cafe, park], monthly: monthly, filters: PlaceFilters(category: "Park"), range: .month, minStayMinutes: minStay, now: now)),
            ["Discovery Park"]
        )
        XCTAssertEqual(
            names(MapPlaces.rankings(places: [cafe, park], monthly: monthly, filters: PlaceFilters(city: "San Francisco"), range: .month, minStayMinutes: minStay, now: now)),
            ["Blue Bottle"]
        )
        XCTAssertEqual(
            MapPlaces.rankings(places: [cafe, park], monthly: monthly, filters: PlaceFilters(category: "Cafe", city: "Seattle"), range: .month, minStayMinutes: minStay, now: now).count,
            0
        )
    }

    // MARK: - The longer ranges

    func testAYearShowsAPlaceStayedAtWithinIt() {
        let summer = makePlace("Summer house", visitedDaysAgo: 200)

        XCTAssertEqual(names(rankings([summer], range: .month)), [])
        XCTAssertEqual(names(rankings([summer], range: .year)), ["Summer house"])
        XCTAssertEqual(names(rankings([summer], range: .allTime)), ["Summer house"])
    }

    func testAYearLeavesOutAPlaceLastStayedAtBeforeIt() {
        let old = makePlace("Old flat", visitedDaysAgo: 400)

        XCTAssertEqual(names(rankings([old], range: .year)), [])
        XCTAssertEqual(names(rankings([old], range: .allTime)), ["Old flat"])
    }

    func testAStayThatBeganAYearAgoToTheMinuteIsInTheYear() throws {
        let edge = makePlace("Edge", visitedDaysAgo: nil)
        let arrival = try XCTUnwrap(Calendar.current.date(byAdding: .year, value: -1, to: now))
        edge.visits.append(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(3600), place: edge))
        let before = makePlace("Before", visitedDaysAgo: nil)
        let earlier = arrival.addingTimeInterval(-60)
        before.visits.append(Visit(arrivalDate: earlier, departureDate: earlier.addingTimeInterval(3600), place: before))

        XCTAssertEqual(names(rankings([edge, before], range: .year)), ["Edge"])
    }

    /// The list leaves such a place out as well.
    func testAnOldStayTooShortForTheLogbookPutsNoPlaceOnTheMap() {
        let corner = makePlace("Corner", visitedDaysAgo: 200, minutes: 3)

        XCTAssertEqual(names(rankings([corner], range: .year)), [])
        XCTAssertEqual(names(rankings([corner], range: .allTime)), [])
    }

    func testAnOldPhotoCapturePutsItsPlaceOnTheMapHoweverShort() {
        let viewpoint = makePlace("Viewpoint", visitedDaysAgo: 200, minutes: 1)
        viewpoint.visits.first?.isQuickCapture = true

        XCTAssertEqual(names(rankings([viewpoint], range: .year)), ["Viewpoint"])
        XCTAssertEqual(names(rankings([viewpoint], range: .allTime)), ["Viewpoint"])
    }

    /// A stay of the year that is long enough counts, whatever came after it.
    func testOneStayOfTheRangeIsEnoughAmongOthersThatAreNot() {
        let cafe = makePlace("Cafe", visitedDaysAgo: 100, minutes: 2)
        let longAgo = now.addingTimeInterval(-300 * 86_400)
        cafe.visits.append(Visit(arrivalDate: longAgo, departureDate: longAgo.addingTimeInterval(3600), place: cafe))
        let tooOld = now.addingTimeInterval(-500 * 86_400)
        let flat = makePlace("Flat", visitedDaysAgo: 100, minutes: 2)
        flat.visits.append(Visit(arrivalDate: tooOld, departureDate: tooOld.addingTimeInterval(3600), place: flat))

        XCTAssertEqual(names(rankings([cafe, flat], range: .year)), ["Cafe"])
        XCTAssertEqual(Set(names(rankings([cafe, flat], range: .allTime))), ["Cafe", "Flat"])
    }

    /// What the map shows of the last thirty days it shows on every range.
    func testALongerRangeTakesNoPinAway() {
        let busStop = makePlace("Bus stop", visitedDaysAgo: 5, minutes: 3)
        let written = makePlace("Written about", visitedDaysAgo: 800, minutes: 3)
        addEntry(to: written, datedDaysAgo: 20)

        for range in MapTimeRange.allCases {
            XCTAssertEqual(
                Set(names(rankings([busStop, written], range: range))),
                ["Bus stop", "Written about"],
                "\(range)"
            )
        }
    }

    func testAPlaceThatIsOnTheMapForTwoReasonsIsOnItOnceWithItsFigures() {
        let home = makePlace("Home", visitedDaysAgo: 2)
        let monthly = [PlaceRanking(place: home, qualifiedStays: 7, totalMinutes: 420)]

        let all = rankings([home], monthly: monthly, range: .allTime)

        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.qualifiedStays, 7)
    }

    /// The map opens around the first place, on every range.
    func testTheMostFrequentOfTheMonthStaysFirst() {
        let old = makePlace("Old flat", visitedDaysAgo: 400)
        let home = makePlace("Home", visitedDaysAgo: 2)
        let monthly = [PlaceRanking(place: home, qualifiedStays: 7, totalMinutes: 420)]

        XCTAssertEqual(names(rankings([old, home], monthly: monthly, range: .allTime)), ["Home", "Old flat"])
    }

    func testFiltersNarrowTheLongerRangesToo() {
        let park = makePlace("Old park", visitedDaysAgo: 90, category: "Park")
        let cafe = makePlace("Old cafe", visitedDaysAgo: 90, category: "Cafe")

        XCTAssertEqual(
            names(rankings([park, cafe], filters: PlaceFilters(category: "Park"), range: .year)),
            ["Old park"]
        )
    }

    /// The map can be built between a delete and the query's update.
    func testAPlaceBeingDeletedIsNotPutOnTheMap() throws {
        let old = makePlace("Old flat", visitedDaysAgo: 400)
        try container.mainContext.save()

        container.mainContext.delete(old)

        XCTAssertEqual(names(rankings([old], range: .allTime)), [])
    }

    func testAPlaceBeingDeletedIsNotPutOnTheMapForItsRecentStayOrItsEntry() throws {
        let recent = makePlace("Cafe", visitedDaysAgo: 3)
        let written = makePlace("Viewpoint", visitedDaysAgo: nil)
        addEntry(to: written)
        try container.mainContext.save()

        container.mainContext.delete(recent)
        container.mainContext.delete(written)

        XCTAssertEqual(names(rankings([recent, written], range: .month)), [])
    }

    func testAFrequentPlaceBeingDeletedIsNotPutOnTheMap() throws {
        let home = makePlace("Home", visitedDaysAgo: 2)
        let work = makePlace("Work", visitedDaysAgo: 2)
        try container.mainContext.save()
        let monthly = [
            PlaceRanking(place: home, qualifiedStays: 7, totalMinutes: 420),
            PlaceRanking(place: work, qualifiedStays: 5, totalMinutes: 300),
        ]

        container.mainContext.delete(home)

        XCTAssertEqual(names(rankings([home, work], monthly: monthly, range: .month)), ["Work"])
    }

    // MARK: opening order

    func testTheMapOpensOnItsMostFrequentPlace() {
        let home = makePlace("Home", visitedDaysAgo: 20)
        let cafe = makePlace("Cafe", visitedDaysAgo: 1)
        let monthly = [PlaceRanking(place: home, qualifiedStays: 7, totalMinutes: 420)]

        let order = MapPlaces.openingOrder(rankings([home, cafe], monthly: monthly, range: .month))

        XCTAssertEqual(names(order), ["Home", "Cafe"])
    }

    /// The store's order says nothing about where to look.
    func testWithoutAFrequentPlaceTheMapOpensOnThePlaceVisitedLast() {
        let first = makePlace("Old flat", visitedDaysAgo: 400)
        let second = makePlace("Old office", visitedDaysAgo: 300)
        let last = makePlace("Summer house", visitedDaysAgo: 90)
        let earlier = makePlace("Harbour", visitedDaysAgo: 200)

        let order = MapPlaces.openingOrder(rankings([first, second, last, earlier], range: .allTime))

        XCTAssertEqual(names(order), ["Summer house", "Old flat", "Old office", "Harbour"])
    }

    func testPlacesNeverVisitedOpenTheMapInTheOrderTheyCame() {
        let viewpoint = makePlace("Viewpoint", visitedDaysAgo: nil)
        addEntry(to: viewpoint)
        let bridge = makePlace("Bridge", visitedDaysAgo: nil)
        addEntry(to: bridge)

        let order = MapPlaces.openingOrder(rankings([viewpoint, bridge], range: .month))

        XCTAssertEqual(names(order), ["Viewpoint", "Bridge"])
    }
}
