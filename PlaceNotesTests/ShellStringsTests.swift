import XCTest
@testable import PlaceNotes

final class ShellStringsTests: XCTestCase {

    private let expected: [(key: String, en: String, zh: String)] = [
        ("tab.journal", "Journal", "手帐"),
        ("Timeline", "Timeline", "时间线"),
        ("Photos", "Photos", "照片"),
        ("Capture photo", "Capture photo", "拍照"),
        ("tab.places", "Places", "地点"),
        ("List", "List", "列表"),
        ("Map", "Map", "地图"),
        ("Filters", "Filters", "筛选"),
    ]

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    func testShellStringsExistInBothLanguages() throws {
        let en = try bundle("en")
        let zh = try bundle("zh-Hans")
        for row in expected {
            XCTAssertEqual(en.localizedString(forKey: row.key, value: nil, table: nil), row.en, "en: \(row.key)")
            XCTAssertEqual(zh.localizedString(forKey: row.key, value: nil, table: nil), row.zh, "zh-Hans: \(row.key)")
        }
    }
}
