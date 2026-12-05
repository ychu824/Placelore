import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class PlaceCatalogTests: XCTestCase {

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
        category: String? = nil,
        nickname: String? = nil,
        city: String? = nil,
        state: String? = nil
    ) -> Place {
        let place = Place(
            name: name, latitude: 37.77, longitude: -122.42,
            category: category, nickname: nickname, city: city, state: state
        )
        container.mainContext.insert(place)
        return place
    }

    @discardableResult
    private func addStay(to place: Place, daysAgo: Double = 1, minutes: Double = 60) -> Visit {
        let arrival = now.addingTimeInterval(-daysAgo * 86_400)
        let stay = Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(minutes * 60), place: place)
        place.visits.append(stay)
        return stay
    }

    private func names(_ items: [PlaceListItem]) -> [String] {
        items.map(\.place.name)
    }

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    // MARK: - Which places

    func testAPlaceWithALongEnoughStayIsListed() {
        addStay(to: makePlace("Office"), minutes: 10)
        XCTAssertEqual(names(PlaceCatalog.items(from: [makePlace("Empty")] + allPlaces(), minStayMinutes: minStay)), ["Office"])
    }

    func testAPlaceWithOnlyShortStaysIsLeftOut() {
        addStay(to: makePlace("Bus stop"), minutes: 9)
        XCTAssertEqual(PlaceCatalog.items(from: allPlaces(), minStayMinutes: minStay).count, 0)
    }

    func testAPhotoCapturePlaceIsListed() {
        addStay(to: makePlace("Viewpoint"), minutes: 1).isQuickCapture = true
        XCTAssertEqual(names(PlaceCatalog.items(from: allPlaces(), minStayMinutes: minStay)), ["Viewpoint"])
    }

    func testAPlaceWhoseShortStayHoldsAnEntryIsListed() {
        let place = makePlace("Bench")
        let stay = addStay(to: place, minutes: 2)
        let entry = JournalEntry(title: "Sat a while", body: "", date: stay.arrivalDate, photoAssetIdentifiers: [])
        container.mainContext.insert(entry)
        place.journalEntries.append(entry)
        stay.journalEntries.append(entry)

        XCTAssertEqual(names(PlaceCatalog.items(from: allPlaces(), minStayMinutes: minStay)), ["Bench"])
    }

    func testARowCountsEveryVisitAndAllTheirTime() throws {
        let place = makePlace("Home")
        addStay(to: place, daysAgo: 5, minutes: 120)
        addStay(to: place, daysAgo: 2, minutes: 3)
        addStay(to: place, daysAgo: 3, minutes: 4)

        let item = try XCTUnwrap(PlaceCatalog.items(from: allPlaces(), minStayMinutes: minStay).first)

        XCTAssertEqual(item.visitCount, 3)
        XCTAssertEqual(item.totalMinutes, 127)
        XCTAssertEqual(item.lastArrival, now.addingTimeInterval(-2 * 86_400))
    }

    func testAPlaceDeletedBehindTheListIsNotListed() throws {
        let place = makePlace("Gone")
        addStay(to: place)
        try container.mainContext.save()
        ModelDeletion.delete(place, in: container.mainContext)
        try container.mainContext.save()

        XCTAssertEqual(PlaceCatalog.items(from: [place], minStayMinutes: minStay, now: now).count, 0)
    }

    func testAnOpenStayIsMeasuredUpToTheGivenTime() {
        let place = makePlace("Library")
        let open = Visit(arrivalDate: now.addingTimeInterval(-5 * 60), departureDate: nil, place: place)
        place.visits.append(open)

        XCTAssertEqual(PlaceCatalog.items(from: [place], minStayMinutes: minStay, now: now).count, 0)

        let later = PlaceCatalog.items(from: [place], minStayMinutes: minStay, now: now.addingTimeInterval(10 * 60))
        XCTAssertEqual(later.map(\.totalMinutes), [15])
    }

    func testTwoPlacesWithOneIdentifierAreTwoRows() {
        let first = makePlace("Twin")
        let second = makePlace("Twin")
        second.id = first.id
        addStay(to: first)
        addStay(to: second)

        let items = PlaceCatalog.items(from: [first, second], minStayMinutes: minStay, now: now)

        XCTAssertEqual(Set(items.map(\.id)).count, 2)
    }

    func testAStayIsLogbookVisibleWhenLongEnoughOrCapturedOrWritten() {
        let place = makePlace("Cafe")
        let long = addStay(to: place, minutes: 10)
        let short = addStay(to: place, minutes: 9)
        let captured = addStay(to: place, minutes: 0)
        captured.isQuickCapture = true
        let written = addStay(to: place, minutes: 1)
        let entry = JournalEntry(title: "Note", body: "", date: now, photoAssetIdentifiers: [])
        container.mainContext.insert(entry)
        entry.place = place
        entry.visit = written
        XCTAssertTrue(PlaceCatalog.isLogbookVisible(written, minStayMinutes: minStay))

        XCTAssertTrue(PlaceCatalog.isLogbookVisible(long, minStayMinutes: minStay))
        XCTAssertFalse(PlaceCatalog.isLogbookVisible(short, minStayMinutes: minStay))
        XCTAssertTrue(PlaceCatalog.isLogbookVisible(captured, minStayMinutes: minStay))
    }

    // MARK: - Order

    func testHottestPutsMoreVisitsFirstThenMoreTimeThenTheName() {
        let twice = makePlace("Twice")
        addStay(to: twice, daysAgo: 9)
        addStay(to: twice, daysAgo: 8)
        let onceLong = makePlace("Once, long")
        addStay(to: onceLong, daysAgo: 1, minutes: 300)
        let onceB = makePlace("Once B")
        addStay(to: onceB, daysAgo: 2)
        let onceA = makePlace("Once A")
        addStay(to: onceA, daysAgo: 3)

        let items = PlaceCatalog.items(from: [onceB, onceA, onceLong, twice], minStayMinutes: minStay)

        XCTAssertEqual(
            names(PlaceCatalog.sorted(items, by: .hottest)),
            ["Twice", "Once, long", "Once A", "Once B"]
        )
    }

    func testRecentPutsTheLatestArrivalFirst() {
        let old = makePlace("Old favourite")
        addStay(to: old, daysAgo: 30)
        addStay(to: old, daysAgo: 20)
        addStay(to: old, daysAgo: 10)
        let yesterday = makePlace("Yesterday")
        addStay(to: yesterday, daysAgo: 1)
        let lastWeek = makePlace("Last week")
        addStay(to: lastWeek, daysAgo: 7)

        let items = PlaceCatalog.items(from: [old, lastWeek, yesterday], minStayMinutes: minStay)

        XCTAssertEqual(
            names(PlaceCatalog.sorted(items, by: .recent)),
            ["Yesterday", "Last week", "Old favourite"]
        )
    }

    func testPlacesThatTieOnEverythingKeepOneOrder() {
        let first = makePlace("Starbucks")
        let second = makePlace("Starbucks")
        addStay(to: first, daysAgo: 3)
        addStay(to: second, daysAgo: 3)
        let items = PlaceCatalog.items(from: [first, second], minStayMinutes: minStay, now: now)

        for sort in PlaceSort.allCases {
            XCTAssertEqual(
                PlaceCatalog.sorted(items, by: sort).map(\.id),
                PlaceCatalog.sorted(items.reversed(), by: sort).map(\.id),
                "\(sort)"
            )
        }
    }

    func testHottestPutsTheLaterVisitFirstAmongEquals() {
        let earlier = makePlace("Starbucks", city: "Seattle")
        let later = makePlace("Starbucks", city: "Tacoma")
        addStay(to: earlier, daysAgo: 9)
        addStay(to: later, daysAgo: 2)
        let items = PlaceCatalog.items(from: [earlier, later], minStayMinutes: minStay, now: now)

        XCTAssertEqual(PlaceCatalog.sorted(items, by: .hottest).map(\.place.city), ["Tacoma", "Seattle"])
    }

    // MARK: - What the list shows

    func testTheListAppliesSearchAndFiltersTogetherThenSorts() {
        let cafe = makePlace("Blue Bottle", category: "Cafe", city: "Seattle")
        let roaster = makePlace("Blue Roaster", category: "Cafe", city: "Seattle")
        let park = makePlace("Blue Park", category: "Park", city: "Seattle")
        let other = makePlace("Red Cafe", category: "Cafe", city: "Seattle")
        addStay(to: cafe, daysAgo: 5)
        addStay(to: roaster, daysAgo: 1)
        addStay(to: roaster, daysAgo: 2)
        addStay(to: park, daysAgo: 3)
        addStay(to: other, daysAgo: 4)
        let items = PlaceCatalog.items(from: [cafe, roaster, park, other], minStayMinutes: minStay, now: now)

        // Search alone would keep the park, the filter alone the red cafe.
        let shown = PlaceCatalog.shown(items, query: "blue", filters: PlaceFilters(category: "Cafe"), sort: .hottest)

        XCTAssertEqual(names(shown), ["Blue Roaster", "Blue Bottle"])
        XCTAssertEqual(
            names(PlaceCatalog.shown(items, query: "", filters: PlaceFilters(), sort: .recent)),
            ["Blue Roaster", "Blue Park", "Red Cafe", "Blue Bottle"]
        )
    }

    // MARK: - Search

    func testSearchReadsTheNamesTheCategoryAndWhereThePlaceIs() {
        let place = makePlace("Blue Bottle Coffee", category: "Cafe", nickname: "Morning spot", city: "Seattle", state: "WA")

        for query in ["blue bottle", "MORNING", "cafe", "seattle", "wa", "  spot "] {
            XCTAssertTrue(PlaceCatalog.matches(place, query: query), query)
        }
        XCTAssertFalse(PlaceCatalog.matches(place, query: "library"))
    }

    func testABlankSearchMatchesEveryPlace() {
        let place = makePlace("Office")
        XCTAssertTrue(PlaceCatalog.matches(place, query: ""))
        XCTAssertTrue(PlaceCatalog.matches(place, query: "   "))
    }

    func testSearchIgnoresTheWidthOfLatinLetters() {
        // What a Chinese or Japanese keyboard types in full-width mode.
        XCTAssertTrue(PlaceCatalog.matches(makePlace("Blue Bottle"), query: "ｂｌｕｅ"))
    }

    func testSearchIgnoresAccents() {
        XCTAssertTrue(PlaceCatalog.matches(makePlace("Café Réveille"), query: "cafe reveille"))
    }

    func testSearchReadsTheCategoryAsItIsShown() throws {
        let place = makePlace("Blue Bottle Coffee", category: "Cafe")
        let chinese = try bundle("zh-Hans")

        XCTAssertTrue(PlaceCatalog.matches(place, query: "咖啡馆", bundle: chinese))
        XCTAssertFalse(PlaceCatalog.matches(place, query: "咖啡馆", bundle: try bundle("en")))
    }

    // MARK: - Filters

    func testEachFilterNarrowsOnItsOwnField() {
        let cafe = makePlace("Blue Bottle", category: "Cafe", city: "San Francisco", state: "CA")
        let park = makePlace("Discovery Park", category: "Park", city: "Seattle", state: "WA")

        XCTAssertTrue(PlaceFilters().matches(cafe))
        XCTAssertTrue(PlaceFilters(category: "Cafe").matches(cafe))
        XCTAssertFalse(PlaceFilters(category: "Cafe").matches(park))
        XCTAssertTrue(PlaceFilters(city: "Seattle").matches(park))
        XCTAssertFalse(PlaceFilters(city: "Seattle").matches(cafe))
        XCTAssertTrue(PlaceFilters(state: "WA").matches(park))
        XCTAssertFalse(PlaceFilters(state: "WA").matches(cafe))
    }

    func testFiltersCombine() {
        let cafe = makePlace("Blue Bottle", category: "Cafe", city: "San Francisco", state: "CA")

        XCTAssertTrue(PlaceFilters(category: "Cafe", city: "San Francisco", state: "CA").matches(cafe))
        XCTAssertFalse(PlaceFilters(category: "Cafe", city: "Oakland", state: "CA").matches(cafe))
    }

    func testFilterChoicesAreSortedOnceEachAndNeverBlank() {
        let places = [
            makePlace("A", category: "Park", city: "Seattle", state: "WA"),
            makePlace("B", category: "Cafe", city: "San Francisco", state: "CA"),
            makePlace("C", category: "Cafe", city: "Seattle", state: "WA"),
            makePlace("D", category: "", city: nil, state: nil),
        ]

        let options = PlaceFilters.options(for: places)

        XCTAssertEqual(options.categories, ["Cafe", "Park"])
        XCTAssertEqual(options.cities, ["San Francisco", "Seattle"])
        XCTAssertEqual(options.states, ["CA", "WA"])
    }

    func testCategoriesAreSortedByTheNameThatIsShown() {
        let places = [makePlace("A", category: "Bar"), makePlace("B", category: "Cafe"), makePlace("C", category: "Park")]
        let shownAs = ["Bar": "Pub", "Cafe": "Coffee", "Park": "Garden"]

        let options = PlaceFilters.options(for: places, label: { shownAs[$0] ?? $0 })

        XCTAssertEqual(options.categories, ["Cafe", "Park", "Bar"])
    }

    func testAChosenFilterStaysListedWhenNoPlaceHasItAnyMore() {
        XCTAssertEqual(PlaceFilters.listed(["Cafe", "Park"], selected: "Gym"), ["Cafe", "Park", "Gym"])
        XCTAssertEqual(PlaceFilters.listed(["Cafe", "Park"], selected: "Park"), ["Cafe", "Park"])
        XCTAssertEqual(PlaceFilters.listed(["Cafe", "Park"], selected: nil), ["Cafe", "Park"])
        XCTAssertEqual(PlaceFilters.listed([], selected: nil), [])
    }

    private func allPlaces() -> [Place] {
        (try? container.mainContext.fetch(FetchDescriptor<Place>())) ?? []
    }
}
