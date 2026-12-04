import XCTest
@testable import PlaceNotes

final class PluralStringsTests: XCTestCase {

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    func testEnglishVisitCountsAgreeInNumber() throws {
        let en = try bundle("en")
        let locale = Locale(identifier: "en")
        func text(_ value: String.LocalizationValue) -> String {
            String(localized: value, bundle: en, locale: locale)
        }
        XCTAssertEqual(text("\(0) visits"), "0 visits")
        XCTAssertEqual(text("\(1) visits"), "1 visit")
        XCTAssertEqual(text("\(2) visits"), "2 visits")
    }

    func testChineseVisitCountsAreTranslated() throws {
        let zh = try bundle("zh-Hans")
        let locale = Locale(identifier: "zh-Hans")
        XCTAssertEqual(String(localized: "\(1) visits", bundle: zh, locale: locale), "1 次访问")
        XCTAssertEqual(String(localized: "\(12) visits", bundle: zh, locale: locale), "12 次访问")
    }
}
