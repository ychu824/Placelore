import XCTest
@testable import PlaceNotes

final class JournalModeTests: XCTestCase {

    func testStoredValuesAreStableAndUnknownOnesAreRejected() {
        XCTAssertEqual(JournalMode(rawValue: "timeline"), .timeline)
        XCTAssertEqual(JournalMode(rawValue: "photos"), .photos)
        XCTAssertNil(JournalMode(rawValue: "grid"))
        XCTAssertEqual(JournalMode.allCases, [.timeline, .photos])
    }
}
