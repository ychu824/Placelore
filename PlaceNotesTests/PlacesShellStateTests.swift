import XCTest
@testable import PlaceNotes

final class PlacesShellStateTests: XCTestCase {

    func testStartsOnTheListWithoutBuildingTheMap() {
        let state = PlacesShellState()
        XCTAssertEqual(state.mode, .list)
        XCTAssertFalse(state.mapWasShown)
    }

    func testTheMapStaysBuiltAfterGoingBackToTheList() {
        var state = PlacesShellState()
        state.select(.map)
        XCTAssertEqual(state.mode, .map)
        state.select(.list)
        XCTAssertEqual(state.mode, .list)
        XCTAssertTrue(state.mapWasShown)
    }

    func testSearchingFromTheMapSwitchesToTheList() {
        var state = PlacesShellState()
        state.select(.map)
        state.setSearching(true)
        XCTAssertEqual(state.mode, .list)
        XCTAssertTrue(state.isSearching)
        XCTAssertTrue(state.mapWasShown)
    }

    /// The map ignores search text; left in the field it would claim the
    /// pins were narrowed by it.
    func testChoosingTheMapEndsTheSearchAndClearsItsText() {
        var state = PlacesShellState()
        state.setSearching(true)
        state.searchText = "coffee"

        state.select(.map)

        XCTAssertEqual(state.mode, .map)
        XCTAssertFalse(state.isSearching)
        XCTAssertEqual(state.searchText, "")
    }

    func testChoosingTheListKeepsTheSearch() {
        var state = PlacesShellState()
        state.setSearching(true)
        state.searchText = "coffee"

        state.select(.list)

        XCTAssertTrue(state.isSearching)
        XCTAssertEqual(state.searchText, "coffee")
    }

    func testEndingTheSearchStaysOnTheList() {
        var state = PlacesShellState()
        state.select(.map)
        state.setSearching(true)

        state.setSearching(false)

        XCTAssertEqual(state.mode, .list)
        XCTAssertFalse(state.isSearching)
    }

    func testSortAndFiltersSurviveTheModeSwitch() {
        var state = PlacesShellState()
        XCTAssertEqual(state.sort, .hottest)
        state.sort = .recent
        state.filters.category = "Cafe"

        state.select(.map)
        state.select(.list)

        XCTAssertEqual(state.sort, .recent)
        XCTAssertEqual(state.filters, PlaceFilters(category: "Cafe"))
    }

    func testFiltersAreActiveWhenAnyOneIsSet() {
        XCTAssertFalse(PlaceFilters().isActive)
        XCTAssertTrue(PlaceFilters(category: "Cafe").isActive)
        XCTAssertTrue(PlaceFilters(city: "San Francisco").isActive)
        XCTAssertTrue(PlaceFilters(state: "CA").isActive)
    }

    // MARK: - The range of the map

    func testTheMapStartsOnTheLastThirtyDays() {
        XCTAssertEqual(PlacesShellState().mapRange, .month)
    }

    func testTheRangeOfTheMapSurvivesTheModeSwitch() {
        var state = PlacesShellState()
        state.select(.map)
        state.mapRange = .year

        state.select(.list)
        state.select(.map)

        XCTAssertEqual(state.mapRange, .year)
    }

    /// A month back from the middle of August is the middle of July, 31
    /// days before.
    func testTheMonthIs30DaysWhateverTheMonth() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 8, day: 15, hour: 12)))

        XCTAssertEqual(
            MapTimeRange.month.start(before: now, calendar: calendar),
            calendar.date(from: DateComponents(year: 2026, month: 7, day: 16, hour: 12))
        )
    }

    func testEachRangeBeginsWhereItsNameSays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let now = Date(timeIntervalSince1970: 1_780_000_000)

        XCTAssertEqual(MapTimeRange.month.start(before: now, calendar: calendar), now.addingTimeInterval(-30 * 86_400))
        XCTAssertEqual(MapTimeRange.year.start(before: now, calendar: calendar), now.addingTimeInterval(-365 * 86_400))
        XCTAssertNil(MapTimeRange.allTime.start(before: now, calendar: calendar))
    }

    /// A year is a date on the calendar, not a count of days.
    func testAYearAcrossALeapDayIsOneDayLonger() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let firstOfMarch2028 = Date(timeIntervalSince1970: 1835524800)

        XCTAssertEqual(
            MapTimeRange.year.start(before: firstOfMarch2028, calendar: calendar),
            firstOfMarch2028.addingTimeInterval(-366 * 86_400)
        )
    }
}
