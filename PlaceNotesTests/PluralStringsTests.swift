import XCTest
@testable import PlaceNotes

final class PluralStringsTests: XCTestCase {

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    func testEnglishCountsAgreeInNumber() throws {
        let en = try bundle("en")
        let locale = Locale(identifier: "en")
        func text(_ value: String.LocalizationValue) -> String {
            String(localized: value, bundle: en, locale: locale)
        }
        XCTAssertEqual(text("\(0) visits"), "0 visits")
        XCTAssertEqual(text("\(1) visits"), "1 visit")
        XCTAssertEqual(text("\(2) visits"), "2 visits")
        XCTAssertEqual(text("\(1) places"), "1 place")
        XCTAssertEqual(text("\(3) places"), "3 places")
        XCTAssertEqual(text("\(1) photos"), "1 photo")
        XCTAssertEqual(text("\(1) notes"), "1 note")
        XCTAssertEqual(text("\(1) days"), "1 day")
        XCTAssertEqual(text("\(4) days"), "4 days")
        XCTAssertEqual(text("\(1) prior visits"), "1 prior visit")
        XCTAssertEqual(text("\(22) prior visits"), "22 prior visits")
    }

    func testChineseCountsAreTranslated() throws {
        let zh = try bundle("zh-Hans")
        let locale = Locale(identifier: "zh-Hans")
        func text(_ value: String.LocalizationValue) -> String {
            String(localized: value, bundle: zh, locale: locale)
        }
        XCTAssertEqual(text("\(1) visits"), "1 次到访")
        XCTAssertEqual(text("\(3) photos"), "3 张照片")
        XCTAssertEqual(text("\(2) notes"), "2 条笔记")
        XCTAssertEqual(text("\(5) days"), "5 天")
        XCTAssertEqual(text("since \("2026年12月")"), "自 2026年12月 起")
    }

    func testStaysUsesPluralVariants() throws {
        let en = try bundle("en")
        let zh = try bundle("zh-Hans")
        func text(_ value: String.LocalizationValue, _ bundle: Bundle, _ identifier: String) -> String {
            String(localized: value, bundle: bundle, locale: Locale(identifier: identifier))
        }
        XCTAssertEqual(text("\(0) stays", en, "en"), "0 stays")
        XCTAssertEqual(text("\(1) stays", en, "en"), "1 stay")
        XCTAssertEqual(text("\(2) stays", en, "en"), "2 stays")
        XCTAssertEqual(text("\(2) stays", zh, "zh-Hans"), "2 次停留")
    }
}
