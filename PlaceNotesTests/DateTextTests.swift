import XCTest
@testable import PlaceNotes

final class DateTextTests: XCTestCase {

    private let en = Locale(identifier: "en_US")
    private let gb = Locale(identifier: "en_GB")
    private let zh = Locale(identifier: "zh_Hans_CN")
    private let utc = TimeZone(identifier: "UTC")!

    /// Wednesday 2 December 2026, 14:05 UTC.
    private var date: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 14, minute: 5))!
    }

    func testMonthDay() {
        XCTAssertEqual(DateText.monthDay(date, locale: en, timeZone: utc), "Dec 2")
        XCTAssertEqual(DateText.monthDay(date, locale: zh, timeZone: utc), "12月2日")
    }

    func testDayAndTime() {
        let english = DateText.dayAndTime(date, locale: en, timeZone: utc)
        XCTAssertTrue(english.contains("Dec 2"), english)
        XCTAssertTrue(english.contains("2:05"), english)
        let british = DateText.dayAndTime(date, locale: gb, timeZone: utc)
        XCTAssertTrue(british.contains("14:05"), british)
        let chinese = DateText.dayAndTime(date, locale: zh, timeZone: utc)
        XCTAssertTrue(chinese.contains("12月2日"), chinese)
    }

    func testWeekdayAndDay() {
        let english = DateText.weekdayAndDay(date, locale: en, timeZone: utc)
        XCTAssertTrue(english.contains("Wednesday"), english)
        XCTAssertTrue(english.contains("Dec 2"), english)
        XCTAssertTrue(DateText.weekdayAndDay(date, locale: zh, timeZone: utc).contains("星期三"))
    }

    func testSpokenDayNamesTheWeekdayAndTheMonthInFull() {
        XCTAssertEqual(DateText.spokenDay(date, locale: en, timeZone: utc), "Wednesday, December 2")
        let chinese = DateText.spokenDay(date, locale: zh, timeZone: utc)
        XCTAssertTrue(chinese.hasPrefix("12月2日"), chinese)
        XCTAssertTrue(chinese.hasSuffix("星期三"), chinese)
    }

    /// The strip writes a day as two texts. They have to be the same day.
    func testTheWeekdayAndTheDayNumberAgreeAwayFromUTC() {
        let auckland = TimeZone(identifier: "Pacific/Auckland")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = auckland
        XCTAssertEqual(DateText.shortWeekday(date, locale: en, timeZone: auckland), "Thu")
        XCTAssertEqual(DateText.narrowWeekday(date, locale: en, timeZone: auckland), "T")
        XCTAssertEqual(DateText.dayNumber(date, locale: en, calendar: calendar), "3")
    }

    func testShortWeekday() {
        XCTAssertEqual(DateText.shortWeekday(date, locale: en, timeZone: utc), "Wed")
        XCTAssertEqual(DateText.shortWeekday(date, locale: zh, timeZone: utc), "周三")
    }

    func testNarrowWeekday() {
        XCTAssertEqual(DateText.narrowWeekday(date, locale: en, timeZone: utc), "W")
        XCTAssertEqual(DateText.narrowWeekday(date, locale: zh, timeZone: utc), "三")
    }

    func testDayNumberIsTheDayInTheGivenCalendar() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        XCTAssertEqual(DateText.dayNumber(date, locale: en, calendar: calendar), "2")
        XCTAssertEqual(DateText.dayNumber(date, locale: zh, calendar: calendar), "2")
        XCTAssertEqual(DateText.dayNumber(date, locale: Locale(identifier: "ar_EG"), calendar: calendar), "٢")

        // 14:05 UTC is already the 3rd in Auckland.
        calendar.timeZone = TimeZone(identifier: "Pacific/Auckland")!
        XCTAssertEqual(DateText.dayNumber(date, locale: en, calendar: calendar), "3")
    }

    func testMonthYear() {
        XCTAssertEqual(DateText.monthYear(date, locale: en, timeZone: utc), "Dec 2026")
        XCTAssertEqual(DateText.monthYear(date, locale: zh, timeZone: utc), "2026年12月")
    }

    func testFullMonthYear() {
        XCTAssertEqual(DateText.fullMonthYear(date, locale: en, timeZone: utc), "December 2026")
        XCTAssertEqual(DateText.fullMonthYear(date, locale: zh, timeZone: utc), "2026年12月")
    }

    func testTimeFollowsTheLocaleClock() {
        let english = DateText.time(date, locale: en, timeZone: utc)
        XCTAssertTrue(english.contains("2:05"), english)
        XCTAssertTrue(english.contains("PM"), english)
        XCTAssertEqual(DateText.time(date, locale: gb, timeZone: utc), "14:05")
    }

    func testMonth() {
        XCTAssertEqual(DateText.month(date, locale: en, timeZone: utc), "Dec")
        XCTAssertEqual(DateText.month(date, locale: zh, timeZone: utc), "12月")
    }

    func testTimeZoneIsHonoured() {
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!
        XCTAssertEqual(DateText.time(date, locale: gb, timeZone: tokyo), "23:05")
    }
}
