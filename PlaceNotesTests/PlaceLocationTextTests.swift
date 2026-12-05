import XCTest
@testable import PlaceNotes

final class PlaceLocationTextTests: XCTestCase {

    private func place(city: String?, state: String?) -> Place {
        Place(name: "Cafe", latitude: 37.78, longitude: -122.41, city: city, state: state)
    }

    func testCityAndStateAreJoined() throws {
        let text = try XCTUnwrap(place(city: "San Francisco", state: "CA").cityAndState)

        XCTAssertTrue(text.hasPrefix("San Francisco"))
        XCTAssertTrue(text.hasSuffix("CA"))
    }

    func testEitherOneStandsAlone() {
        XCTAssertEqual(place(city: "San Francisco", state: nil).cityAndState, "San Francisco")
        XCTAssertEqual(place(city: nil, state: "CA").cityAndState, "CA")
    }

    func testAPlaceWithNeitherHasNoLocationText() {
        XCTAssertNil(place(city: nil, state: nil).cityAndState)
    }
}
