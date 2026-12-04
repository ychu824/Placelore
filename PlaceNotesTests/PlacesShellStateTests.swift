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
        state.searchBecameActive()
        XCTAssertEqual(state.mode, .list)
        XCTAssertTrue(state.mapWasShown)
    }

    func testFiltersAreActiveWhenAnyOneIsSet() {
        XCTAssertFalse(PlaceFilters().isActive)
        XCTAssertTrue(PlaceFilters(category: "Cafe").isActive)
        XCTAssertTrue(PlaceFilters(city: "San Francisco").isActive)
        XCTAssertTrue(PlaceFilters(state: "CA").isActive)
    }
}
