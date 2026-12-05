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
            "4 个地点 · 30/52 个样本"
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
            "删除“Home”及其全部 3 条到访记录？此操作无法撤销。"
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
            "这将永久删除全部 4 个地点、10 次到访以及所有原始位置样本。此操作无法撤销。"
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

    func testMilestoneNotificationIsTranslated() throws {
        let en = NotificationManager.milestoneText(placeName: "Home", count: 10, bundle: try bundle("en"))
        XCTAssertEqual(en.title, "Milestone Reached!")
        XCTAssertEqual(en.body, "You've visited Home 10 times.")
        let zh = NotificationManager.milestoneText(placeName: "Home", count: 10, bundle: try bundle("zh-Hans"))
        XCTAssertEqual(zh.title, "达成里程碑！")
        XCTAssertEqual(zh.body, "你已到访“Home”10 次。")
    }

    func testTripCardDistanceAndOverflowAreTranslated() throws {
        let en = try bundle("en")
        let zh = try bundle("zh-Hans")
        let us = Locale(identifier: "en_US")
        XCTAssertEqual(TripHeroCard.distanceText(meters: 12_340, bundle: en, locale: us), "~12.3 km from home")
        XCTAssertEqual(TripHeroCard.distanceText(meters: 250_400, bundle: en, locale: us), "~250 km from home")
        XCTAssertEqual(TripHeroCard.distanceText(meters: 12_340, bundle: zh, locale: Locale(identifier: "zh_CN")), "距家约 12.3 公里")
        XCTAssertEqual(TripHeroCard.morePlacesText(2, bundle: en), "+2 more")
        XCTAssertEqual(TripHeroCard.morePlacesText(2, bundle: zh), "另外 2 个")
    }

    func testEveryBuiltInCategoryHasAChineseName() throws {
        let en = try bundle("en")
        let zh = try bundle("zh-Hans")
        for entry in PlaceCategorizer.categoryMap {
            XCTAssertEqual(PlaceCategorizer.localizedLabel(for: entry.label, bundle: en), entry.label)
            XCTAssertNotEqual(PlaceCategorizer.localizedLabel(for: entry.label, bundle: zh), entry.label, entry.label)
        }
        XCTAssertEqual(PlaceCategorizer.localizedLabel(for: "Restaurant", bundle: zh), "餐厅")
        XCTAssertEqual(PlaceCategorizer.localizedLabel(for: "Gas Station", bundle: zh), "加油站")
    }

    func testACategoryThePersonTypedIsShownAsTyped() throws {
        let zh = try bundle("zh-Hans")
        XCTAssertEqual(PlaceCategorizer.localizedLabel(for: "Climbing wall", bundle: zh), "Climbing wall")
        // "Save" is a catalogue key, but not a category the app assigns.
        XCTAssertEqual(PlaceCategorizer.localizedLabel(for: "Save", bundle: zh), "Save")
    }

    func testAPlaceWithoutACategoryReadsUncategorized() throws {
        XCTAssertEqual(PlaceCategorizer.localizedLabel(for: nil, bundle: try bundle("en")), "Uncategorized")
        XCTAssertEqual(PlaceCategorizer.localizedLabel(for: nil, bundle: try bundle("zh-Hans")), "未分类")
        XCTAssertEqual(PlaceCategorizer.localizedLabel(for: "", bundle: try bundle("zh-Hans")), "未分类")
    }

    func testPeakHourReadsNaturallyInBothLanguages() throws {
        let en = try bundle("en")
        let zh = try bundle("zh-Hans")
        XCTAssertEqual([0, 3, 9, 12, 15, 20].map { PlaceInsight.hourLabel($0, bundle: en) }, ["midnight", "3am", "9am", "noon", "3pm", "8pm"])
        XCTAssertEqual([0, 3, 9, 12, 15, 20].map { PlaceInsight.hourLabel($0, bundle: zh) }, ["午夜", "凌晨 3 点", "上午 9 点", "中午", "下午 3 点", "晚上 8 点"])
    }

    /// By the keys the code holds, so a title that is not in the catalogue
    /// shows here.
    func testEveryMapRangeHasAChineseName() throws {
        let zh = try bundle("zh-Hans")
        let names = MapTimeRange.allCases.map { zh.localizedString(forKey: $0.title.key, value: nil, table: nil) }
        XCTAssertEqual(names, ["近 30 天", "近 1 年", "全部时间"])
    }

    func testAnEmptyMapIsExplainedInChinese() throws {
        let zh = try bundle("zh-Hans")
        func said(_ key: String) -> String { zh.localizedString(forKey: key, value: nil, table: nil) }
        XCTAssertEqual(MapEmptiness.allCases.map { said($0.title.key) }, [
            "没有符合的地点",
            "近 30 天没有符合的地点",
            "近 1 年没有符合的地点",
            "近 30 天没有地点",
            "近 1 年没有地点",
            "还没有地点",
        ])
        XCTAssertEqual(MapEmptiness.allCases.map { $0.detail.map { said($0.key) } }, [
            "没有地点符合当前的筛选条件。",
            nil,
            nil,
            nil,
            nil,
            "你停留过或拍过照的地点会显示在这里。",
        ])
        XCTAssertEqual(said(MapEmptiness.Remedy.showAllTime.title.key), "显示全部时间")
        XCTAssertEqual(said(MapEmptiness.Remedy.clearFilters.title.key), "清除筛选")
    }

    func testShellAndCaptureTextIsTranslated() throws {
        let expected: [(String, String)] = [
            ("Tracking Disabled", "追踪已关闭"),
            ("Tracking Active", "追踪中"),
            ("Tracking is off", "追踪已关闭"),
            ("Turn On Tracking", "开启追踪"),
            ("Log Anyway", "仍然记录"),
            ("No Visits Yet", "还没有到访记录"),
            ("This week", "本周"),
            ("Places and notes", "地点和笔记"),
            ("In a note: %@", "笔记里写着：%@"),
            ("Time range", "时间范围"),
            ("Time range and filters", "时间范围与筛选"),
            ("Delete All Data?", "删除所有数据？"),
            ("Saving photo…", "正在存储照片…"),
            ("Mostly weekend evenings here", "多在周末晚上到访"),
            ("Trip", "旅行"),
            ("Place", "地点"),
            ("Calculating…", "正在计算…"),
            ("Weekday", "星期"),
            ("Top Places", "最常去的地点"),
            ("City", "城市"),
            ("State", "省/州"),
        ]
        let zh = try bundle("zh-Hans")
        for (key, value) in expected {
            XCTAssertEqual(zh.localizedString(forKey: key, value: nil, table: nil), value, key)
        }
    }
}
