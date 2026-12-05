import XCTest
@testable import PlaceNotes

final class SettingsInputTests: XCTestCase {

    func testANumberInRangeIsTakenAsTyped() {
        XCTAssertEqual(SettingsInput.clampedValue("30", in: 1...365), 30)
        XCTAssertEqual(SettingsInput.clampedValue(" 45 ", in: 1...365), 45)
        XCTAssertEqual(SettingsInput.clampedValue("1", in: 1...365), 1)
        XCTAssertEqual(SettingsInput.clampedValue("365", in: 1...365), 365)
    }

    func testDigitsFromOtherKeyboardsAreNumbersToo() {
        XCTAssertEqual(SettingsInput.clampedValue("３０", in: 1...365), 30)
        XCTAssertEqual(SettingsInput.clampedValue("٣٠", in: 1...365), 30)
        XCTAssertEqual(SettingsInput.clampedValue("٤٠٠", in: 1...365), 365)
    }

    func testANumberOutOfRangeBecomesTheNearestAllowedValue() {
        XCTAssertEqual(SettingsInput.clampedValue("400", in: 1...365), 365)
        XCTAssertEqual(SettingsInput.clampedValue("0", in: 1...365), 1)
        XCTAssertEqual(SettingsInput.clampedValue("-5", in: 1...1440), 1)
        XCTAssertEqual(SettingsInput.clampedValue("99999999999999999999", in: 1...1440), 1440)
    }

    func testTextThatIsNotANumberChangesNothing() {
        XCTAssertNil(SettingsInput.clampedValue("", in: 1...365))
        XCTAssertNil(SettingsInput.clampedValue("   ", in: 1...365))
        XCTAssertNil(SettingsInput.clampedValue("abc", in: 1...365))
        XCTAssertNil(SettingsInput.clampedValue("12 days", in: 1...365))
    }

    func testNumeralsThatAreNotDecimalDigitsAreNotNumbers() {
        for text in ["三十", "二百", "12²", "①", "Ⅻ", "万"] {
            XCTAssertNil(SettingsInput.clampedValue(text, in: 1...365), text)
        }
    }

    func testANumberTooLargeToHoldIsStillReadToItsEnd() {
        XCTAssertNil(SettingsInput.clampedValue("99999999999999999999abc", in: 1...365))
        XCTAssertNil(SettingsInput.clampedValue("99999999999999999999 days", in: 1...365))
        XCTAssertEqual(SettingsInput.clampedValue("-99999999999999999999", in: 1...365), 1)
    }
}
