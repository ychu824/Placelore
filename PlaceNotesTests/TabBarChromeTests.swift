import XCTest
@testable import PlaceNotes

@MainActor
final class TabBarChromeTests: XCTestCase {

    func testTheScrimShowsUntilAScreenHidesIt() {
        let chrome = TabBarChrome()
        XCTAssertTrue(chrome.showsScrim)

        chrome.setScrimHidden(true, by: UUID())

        XCTAssertFalse(chrome.showsScrim)
    }

    func testTheScrimReturnsWhenThatScreenLeaves() {
        let chrome = TabBarChrome()
        let map = UUID()
        chrome.setScrimHidden(true, by: map)

        chrome.setScrimHidden(false, by: map)

        XCTAssertTrue(chrome.showsScrim)
    }

    func testAScreenLeavingDoesNotBringTheScrimBackOverAnotherMap() {
        let chrome = TabBarChrome()
        let placesMap = UUID()
        let dayRoute = UUID()
        chrome.setScrimHidden(true, by: placesMap)
        chrome.setScrimHidden(true, by: dayRoute)

        chrome.setScrimHidden(false, by: dayRoute)

        XCTAssertFalse(chrome.showsScrim)
    }

    func testAScreenThatNeverHidItChangesNothingByLeaving() {
        let chrome = TabBarChrome()

        chrome.setScrimHidden(false, by: UUID())

        XCTAssertTrue(chrome.showsScrim)
    }
}
