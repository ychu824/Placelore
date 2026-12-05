import XCTest
@testable import PlaceNotes

final class LocalizedTextTests: XCTestCase {

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    private func text(_ value: String.LocalizationValue, _ language: String) throws -> String {
        String(localized: value, bundle: try bundle(language), locale: Locale(identifier: language))
    }

    func testDurationsUseChineseUnits() throws {
        let zh = try bundle("zh-Hans")
        XCTAssertEqual(DurationText.short(minutes: 45, bundle: zh), "45 分钟")
        XCTAssertEqual(DurationText.short(minutes: 60, bundle: zh), "1 小时")
        XCTAssertEqual(DurationText.short(minutes: 121, bundle: zh), "2 小时 1 分")
        XCTAssertEqual(DurationText.short(minutes: 121, bundle: try bundle("en")), "2h 1m")
    }

    func testPauseCountdownIsTranslatedAndKeepsItsLeadingZero() throws {
        let en = try bundle("en")
        let zh = try bundle("zh-Hans")
        XCTAssertEqual(TrackingViewModel.remainingText(3_900, bundle: en), "Resumes in 1h 05m")
        XCTAssertEqual(TrackingViewModel.remainingText(249, bundle: en), "Resumes in 4m 09s")
        XCTAssertEqual(TrackingViewModel.remainingText(3_900, bundle: zh), "1 小时 05 分后恢复")
        XCTAssertEqual(TrackingViewModel.remainingText(249, bundle: zh), "4 分 09 秒后恢复")
    }

    func testDayRouteSummaryAgreesInNumberAndIsTranslated() throws {
        XCTAssertEqual(
            TrajectoryHeaderCard.summary(places: 1, drawn: 3, raw: 5, bundle: try bundle("en")),
            "1 place · 3/5 samples"
        )
        XCTAssertEqual(
            TrajectoryHeaderCard.summary(places: 4, drawn: 30, raw: 52, bundle: try bundle("zh-Hans")),
            "4 个地点 · 30/52 个采样点"
        )
    }

    func testDeletePlaceQuestionCountsItsVisits() throws {
        let name = "Home"
        XCTAssertEqual(
            try text("Delete \"\(name)\" and all \(1) recorded visits? This cannot be undone.", "en"),
            "Delete \"Home\" and all 1 recorded visit? This cannot be undone."
        )
        XCTAssertEqual(
            try text("Delete \"\(name)\" and all \(3) recorded visits? This cannot be undone.", "en"),
            "Delete \"Home\" and all 3 recorded visits? This cannot be undone."
        )
        XCTAssertEqual(
            try text("Delete \"\(name)\" and all \(3) recorded visits? This cannot be undone.", "zh-Hans"),
            "删除“Home”及其 3 次记录的访问？此操作无法撤销。"
        )
    }

    func testDeleteEverythingQuestionCountsPlacesAndVisits() throws {
        XCTAssertEqual(
            try text("This will permanently delete all \(1) places, \(1) visits, and every raw location sample. This cannot be undone.", "en"),
            "This will permanently delete all 1 place, 1 visit, and every raw location sample. This cannot be undone."
        )
        XCTAssertEqual(
            try text("This will permanently delete all \(4) places, \(10) visits, and every raw location sample. This cannot be undone.", "en"),
            "This will permanently delete all 4 places, 10 visits, and every raw location sample. This cannot be undone."
        )
        XCTAssertEqual(
            try text("This will permanently delete all \(4) places, \(10) visits, and every raw location sample. This cannot be undone.", "zh-Hans"),
            "这将永久删除全部 4 个地点、10 次访问以及所有原始位置样本。此操作无法撤销。"
        )
    }

    func testSettingsPromptsShowTheCurrentValueInChinese() throws {
        XCTAssertTrue(
            try text("Enter the minimum number of minutes a visit must last to be recorded (1–1440).\n\nCurrently set to \(5) min.", "zh-Hans")
                .hasSuffix("当前设置为 5 分钟。")
        )
        XCTAssertTrue(
            try text("Raw GPS samples older than this many days will be deleted automatically (1–365).\n\nCurrently set to \(30) days.", "zh-Hans")
                .hasSuffix("当前设置为 30 天。")
        )
    }

    func testShellAndCaptureTextIsTranslated() throws {
        let expected: [(String, String)] = [
            ("Tracking Disabled", "定位追踪已关闭"),
            ("Tracking is off", "追踪已关闭"),
            ("Turn On Tracking", "开启追踪"),
            ("Log Anyway", "仍然记录"),
            ("No Visits Yet", "还没有到访记录"),
            ("This week", "本周"),
            ("Name, category, city, or state", "名称、类别、城市或省/州"),
            ("Delete All Data?", "删除所有数据？"),
            ("Saving photo…", "正在保存照片…"),
            ("Mostly weekend evenings here", "多在周末傍晚到访"),
            ("City", "城市"),
            ("State", "省/州"),
        ]
        let zh = try bundle("zh-Hans")
        for (key, value) in expected {
            XCTAssertEqual(zh.localizedString(forKey: key, value: nil, table: nil), value, key)
        }
    }
}
