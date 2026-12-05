import XCTest
@testable import PlaceNotes

/// One word per idea across every Simplified Chinese string, the catalogues
/// read from the sources next to this file.
final class ChineseWordingTests: XCTestCase {

    private struct Entry {
        let catalogue: String
        let key: String
        let english: String
        let chinese: String
        let state: String
    }

    private static let catalogues = [
        "PlaceNotes/Localizable.xcstrings",
        "PlaceNotes/InfoPlist.xcstrings",
        "PlaceCaptureWidget/Localizable.xcstrings",
    ]

    private func entries() throws -> [Entry] {
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try Self.catalogues.flatMap { path -> [Entry] in
            let file = repository.appendingPathComponent(path)
            guard FileManager.default.fileExists(atPath: file.path) else {
                throw XCTSkip("the sources are not on this machine")
            }
            let json = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
            let strings = json?["strings"] as? [String: [String: Any]] ?? [:]
            return strings.compactMap { key, value in
                let localizations = value["localizations"] as? [String: [String: Any]] ?? [:]
                guard let unit = localizations["zh-Hans"]?["stringUnit"] as? [String: String] else { return nil }
                let english = (localizations["en"]?["stringUnit"] as? [String: String])?["value"] ?? key
                return Entry(
                    catalogue: path,
                    key: key,
                    english: english,
                    chinese: unit["value"] ?? "",
                    state: unit["state"] ?? ""
                )
            }
        }
    }

    private func keys(_ entries: [Entry], where matches: (Entry) -> Bool) -> [String] {
        entries.filter(matches).map { "\($0.key) → \($0.chinese)" }.sorted()
    }

    private static func specifiers(in text: String) throws -> [String] {
        let expression = try NSRegularExpression(pattern: #"%(?:\d+\$)?[-+0#]*\d*(?:\.\d+)?(lld|ld|d|@|lf|f)"#)
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        }
        .map { ["lld": "d", "ld": "d", "lf": "f"][$0] ?? $0 }
        .sorted()
    }

    func testEveryChineseValueIsFinishedAndKeepsItsArguments() throws {
        let all = try entries()
        XCTAssertGreaterThan(all.count, 250)
        for entry in all {
            XCTAssertEqual(entry.state, "translated", entry.key)
            XCTAssertFalse(entry.chinese.isEmpty, entry.key)
            // A key that is an identifier carries its arguments in the English value.
            let reference = entry.key.contains("%") ? entry.key : entry.english
            XCTAssertEqual(try Self.specifiers(in: entry.chinese), try Self.specifiers(in: reference), entry.key)
        }
    }

    func testThePersonIsAddressedInformally() throws {
        XCTAssertEqual(keys(try entries()) { $0.chinese.contains("您") }, [])
    }

    func testAVisitIsNotCalledAccess() throws {
        // 访问 stays for access to the camera, photos and location.
        let offenders = keys(try entries()) { entry in
            entry.chinese.contains("访问") && !entry.english.lowercased().contains("access")
        }
        XCTAssertEqual(offenders, [])
    }

    func testRetiredWordingIsGone() throws {
        let retired = ["条目", "日志", "保存", "采样点", "应用图标", "点按", "磁盘", "定位追踪", "傍晚", "合格停留", "热门"]
        let all = try entries()
        for word in retired {
            XCTAssertEqual(keys(all) { $0.chinese.contains(word) }, [], word)
        }
    }

    func testChineseTextUsesFullWidthPunctuation() throws {
        let halfWidthBesideChinese = try NSRegularExpression(
            pattern: #"[一-鿿”’）][,:;()!?]|[,:;(][一-鿿“‘（]|\.\.\."#
        )
        let offenders = keys(try entries()) { entry in
            let range = NSRange(entry.chinese.startIndex..., in: entry.chinese)
            return halfWidthBesideChinese.firstMatch(in: entry.chinese, range: range) != nil
        }
        XCTAssertEqual(offenders, [])
    }
}
