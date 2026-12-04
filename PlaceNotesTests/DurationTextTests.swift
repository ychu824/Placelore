import XCTest
@testable import PlaceNotes

final class DurationTextTests: XCTestCase {

    func testShortFormat() {
        let cases: [(Int, String)] = [
            (0, "0m"), (45, "45m"), (59, "59m"), (60, "1h"), (75, "1h 15m"), (121, "2h 1m"), (1500, "25h"),
        ]
        for (minutes, expected) in cases {
            XCTAssertEqual(DurationText.short(minutes: minutes), expected)
        }
    }

    func testNegativeMinutesReadAsZero() {
        XCTAssertEqual(DurationText.short(minutes: -5), "0m")
    }
}
