import XCTest
@testable import PlaceNotes

final class FloatingTabBarMetricsTests: XCTestCase {

    func testTheBarLiftsOffTheEdgeOnlyWithoutAHomeIndicator() {
        XCTAssertEqual(FloatingTabBar.lift(homeIndicator: 0), 8)
        XCTAssertEqual(FloatingTabBar.lift(homeIndicator: 34), 0)
    }

    func testContentClearsTheBarAndItsLift() {
        XCTAssertEqual(FloatingTabBar.contentInset(homeIndicator: 34), 72)
        XCTAssertEqual(FloatingTabBar.contentInset(homeIndicator: 0), 80)
    }
}
