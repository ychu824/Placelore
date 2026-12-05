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
}
