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
        ("tab.insights", "Insights", "回顾"),
        ("Settings", "Settings", "设置"),
        ("Places visited", "Places visited", "去过的地点"),
        ("Time tracked", "Time tracked", "记录时长"),
        ("New places", "New places", "新地点"),
        ("Longest streak", "Longest streak", "最长连续"),
        ("Share", "Share", "分享"),
        ("Total Time", "Total Time", "总时长"),
        ("Visits by Time of Day", "Visits by Time of Day", "各时段到访"),
        ("No visits this month", "No visits this month", "本月还没有到访"),
        (
            "Your month in review appears here once you have visited a place.",
            "Your month in review appears here once you have visited a place.",
            "到访地点后，这里会显示本月回顾。"
        ),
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
