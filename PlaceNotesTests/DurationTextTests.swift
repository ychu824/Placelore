import XCTest
@testable import PlaceNotes

final class DurationTextTests: XCTestCase {

    override func setUpWithError() throws {
        try XCTSkipUnless(Bundle.main.preferredLocalizations.first == "en", "these expectations are the English copy")
    }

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

    /// "1h 12m" is read aloud letter by letter, or as meters.
    func testTheSpokenFormSaysTheUnitsInWords() {
        let american = Locale(identifier: "en_US")

        XCTAssertEqual(DurationText.spoken(minutes: 72, locale: american), "1 hour, 12 minutes")
        XCTAssertEqual(DurationText.spoken(minutes: 45, locale: american), "45 minutes")
        XCTAssertEqual(DurationText.spoken(minutes: 120, locale: american), "2 hours")
        XCTAssertEqual(DurationText.spoken(minutes: -5, locale: american), "0 minutes")
    }

    func testTheSpokenFormIsInThePersonsLanguage() {
        let spoken = DurationText.spoken(minutes: 72, locale: Locale(identifier: "zh_Hans_CN"))

        XCTAssertTrue(spoken.contains("小时"), spoken)
        XCTAssertTrue(spoken.contains("分钟"), spoken)
    }
}
