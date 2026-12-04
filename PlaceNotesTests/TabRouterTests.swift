import XCTest
@testable import PlaceNotes

@MainActor
final class TabRouterTests: XCTestCase {

    func testStartsOnJournalWithOnlyJournalBuilt() {
        let router = TabRouter()
        XCTAssertEqual(router.selection, .journal)
        XCTAssertEqual(router.visited, [.journal])
        XCTAssertTrue(router.popRequests.isEmpty)
    }

    func testTappingAnotherTabSwitchesAndBuildsIt() {
        let router = TabRouter()
        router.tap(.places)
        XCTAssertEqual(router.selection, .places)
        XCTAssertEqual(router.visited, [.journal, .places])
        XCTAssertTrue(router.popRequests.isEmpty)
    }

    func testTappingTheSelectedTabAsksOnlyThatTabToPop() {
        let router = TabRouter()
        router.tap(.places)
        router.tap(.places)
        router.tap(.places)
        XCTAssertEqual(router.selection, .places)
        XCTAssertEqual(router.popRequests, [.places: 2])
    }

    func testTabsKeepTheirOrderAndDistinctSymbols() {
        XCTAssertEqual(AppTab.allCases, [.journal, .places, .insights])
        XCTAssertEqual(Set(AppTab.allCases.map(\.symbol)).count, 3)
    }
}
