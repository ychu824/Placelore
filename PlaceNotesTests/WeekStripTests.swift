import XCTest
@testable import PlaceNotes

final class WeekStripTests: XCTestCase {

    private func calendar(firstWeekday: Int = 2, timeZone: String = "America/Los_Angeles") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZone)!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func dayNumbers(_ days: [WeekStripDay], in calendar: Calendar) -> [Int] {
        days.map { calendar.component(.day, from: $0.date) }
    }

    // Thursday, December 3, 2026.

    func testAWeekThatStartsOnMondayRunsMondayToSunday() {
        let cal = calendar(firstWeekday: 2)
        let days = WeekStrip.days(around: date(2026, 12, 3, in: cal), arrivals: [], calendar: cal)
        XCTAssertEqual(dayNumbers(days, in: cal), [30, 1, 2, 3, 4, 5, 6])
        XCTAssertEqual(days.first.map { cal.component(.weekday, from: $0.date) }, 2)
    }

    func testAWeekThatStartsOnSundayRunsSundayToSaturday() {
        let cal = calendar(firstWeekday: 1)
        let days = WeekStrip.days(around: date(2026, 12, 3, in: cal), arrivals: [], calendar: cal)
        XCTAssertEqual(dayNumbers(days, in: cal), [29, 30, 1, 2, 3, 4, 5])
    }

    func testEachDayIsTheStartOfItsDay() {
        let cal = calendar()
        let days = WeekStrip.days(around: date(2026, 12, 3, 23, in: cal), arrivals: [], calendar: cal)
        XCTAssertEqual(days.count, 7)
        for day in days {
            XCTAssertEqual(day.date, cal.startOfDay(for: day.date))
        }
    }

    func testOnlyTheReferenceDayIsToday() {
        let cal = calendar()
        let days = WeekStrip.days(around: date(2026, 12, 3, in: cal), arrivals: [], calendar: cal)
        XCTAssertEqual(days.map(\.isToday), [false, false, false, true, false, false, false])
    }

    func testTheDaysAfterTodayAreFuture() {
        let cal = calendar()
        let days = WeekStrip.days(around: date(2026, 12, 3, in: cal), arrivals: [], calendar: cal)
        XCTAssertEqual(days.map(\.isFuture), [false, false, false, false, true, true, true])
    }

    func testADayCountsTheStaysThatArrivedOnIt() {
        let cal = calendar()
        let arrivals = [
            date(2026, 11, 30, 0, in: cal),
            date(2026, 11, 30, 23, in: cal),
            date(2026, 12, 2, 9, in: cal),
            date(2026, 12, 3, 7, in: cal),
            date(2026, 12, 3, 8, in: cal),
            date(2026, 12, 3, 9, in: cal),
        ]
        let days = WeekStrip.days(around: date(2026, 12, 3, in: cal), arrivals: arrivals, calendar: cal)
        XCTAssertEqual(days.map(\.stayCount), [2, 0, 1, 3, 0, 0, 0])
    }

    func testStaysOutsideTheWeekAreNotCounted() {
        let cal = calendar()
        let arrivals = [
            date(2026, 11, 29, 23, in: cal),
            date(2026, 12, 7, 0, in: cal),
            date(2025, 12, 3, 12, in: cal),
        ]
        let days = WeekStrip.days(around: date(2026, 12, 3, in: cal), arrivals: arrivals, calendar: cal)
        XCTAssertEqual(days.map(\.stayCount), [0, 0, 0, 0, 0, 0, 0])
    }

    func testTheDotGrowsWithTheCount() {
        let levels = [0, 1, 2, 3, 12].map {
            WeekStripDay(date: Date(timeIntervalSince1970: 0), stayCount: $0, isToday: false, isFuture: false).level
        }
        XCTAssertEqual(levels, [.empty, .few, .few, .many, .many])
    }

    func testAFutureDayShowsNoDotWhateverItsCount() {
        let cal = calendar()
        // A stay dated tomorrow: the clock was changed, or the reference is stale.
        let days = WeekStrip.days(
            around: date(2026, 12, 3, in: cal),
            arrivals: [date(2026, 12, 4, 9, in: cal)],
            calendar: cal
        )
        let friday = days.dropFirst(4).first
        XCTAssertEqual(friday?.stayCount, 1)
        XCTAssertEqual(friday?.level, .empty)
    }

    func testAWeekWithAClockChangeStillHasSevenDays() {
        let cal = calendar()
        // Daylight saving time ends on Sunday, November 1, 2026: a 25-hour day.
        let days = WeekStrip.days(
            around: date(2026, 10, 28, in: cal),
            arrivals: [date(2026, 11, 1, 1, in: cal), date(2026, 11, 1, 23, in: cal)],
            calendar: cal
        )
        XCTAssertEqual(dayNumbers(days, in: cal), [26, 27, 28, 29, 30, 31, 1])
        XCTAssertEqual(days.last?.stayCount, 2)
    }

    /// The long day has to come before the week's last: counted in 24-hour
    /// steps, every day after it lands an hour short of its midnight.
    func testAWeekThatBeginsWithA25HourDayKeepsItsCalendarDays() {
        let cal = calendar(firstWeekday: 1)
        let days = WeekStrip.days(
            around: date(2026, 11, 3, in: cal),
            arrivals: [date(2026, 11, 1, 23, in: cal), date(2026, 11, 2, 9, in: cal)],
            calendar: cal
        )
        XCTAssertEqual(dayNumbers(days, in: cal), [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(Set(days.map(\.date)).count, 7)
        XCTAssertEqual(days.map(\.stayCount), [1, 1, 0, 0, 0, 0, 0])
        XCTAssertEqual(days.map(\.isToday), [false, false, true, false, false, false, false])
    }

    func testAWeekThatBeginsWithA23HourDayKeepsItsCalendarDays() {
        let cal = calendar(firstWeekday: 1)
        // Daylight saving time starts on Sunday, March 8, 2026.
        let days = WeekStrip.days(
            around: date(2026, 3, 10, in: cal),
            arrivals: [date(2026, 3, 8, 23, in: cal), date(2026, 3, 9, 0, in: cal)],
            calendar: cal
        )
        XCTAssertEqual(dayNumbers(days, in: cal), [8, 9, 10, 11, 12, 13, 14])
        XCTAssertEqual(days.map(\.stayCount), [1, 1, 0, 0, 0, 0, 0])
        for day in days {
            XCTAssertEqual(day.date, cal.startOfDay(for: day.date))
        }
    }

    func testOnTheLastDayOfTheWeekNoDayIsFuture() {
        let cal = calendar()
        let days = WeekStrip.days(around: date(2026, 12, 6, 23, in: cal), arrivals: [], calendar: cal)
        XCTAssertEqual(dayNumbers(days, in: cal), [30, 1, 2, 3, 4, 5, 6])
        XCTAssertEqual(days.map(\.isToday), [false, false, false, false, false, false, true])
        XCTAssertFalse(days.contains(where: \.isFuture))
    }

    func testAtTheFirstMidnightOfTheWeekTheFirstDayIsToday() {
        let cal = calendar()
        let days = WeekStrip.days(around: date(2026, 11, 30, 0, in: cal), arrivals: [], calendar: cal)
        XCTAssertEqual(dayNumbers(days, in: cal), [30, 1, 2, 3, 4, 5, 6])
        XCTAssertEqual(days.first?.isToday, true)
        XCTAssertEqual(days.filter(\.isFuture).count, 6)
    }

    func testAWeekAcrossTheNewYear() {
        let cal = calendar()
        let days = WeekStrip.days(
            around: date(2026, 12, 31, in: cal),
            arrivals: [date(2027, 1, 1, 9, in: cal), date(2026, 12, 28, 9, in: cal)],
            calendar: cal
        )
        XCTAssertEqual(dayNumbers(days, in: cal), [28, 29, 30, 31, 1, 2, 3])
        XCTAssertEqual(days.map(\.stayCount), [1, 0, 0, 0, 1, 0, 0])
    }

    func testAWeekInACalendarThatIsNotGregorian() {
        var cal = Calendar(identifier: .islamicUmmAlQura)
        cal.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        cal.firstWeekday = 7
        let reference = Date(timeIntervalSince1970: 1_796_300_000)
        let days = WeekStrip.days(around: reference, arrivals: [reference], calendar: cal)
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days.first.map { cal.component(.weekday, from: $0.date) }, 7)
        XCTAssertEqual(days.filter(\.isToday).map(\.stayCount), [1])
        for (earlier, later) in zip(days, days.dropFirst()) {
            XCTAssertEqual(cal.dateComponents([.day], from: earlier.date, to: later.date).day, 1)
        }
    }

    // MARK: - What VoiceOver says of a day

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    private func spokenDays(_ language: String, _ locale: String) throws -> [String] {
        let cal = calendar()
        let days = WeekStrip.days(around: date(2026, 12, 3, in: cal), arrivals: [], calendar: cal)
        return try days.map {
            WeekStrip.spokenLabel(
                for: $0, locale: Locale(identifier: locale), timeZone: cal.timeZone, bundle: try bundle(language)
            )
        }
    }

    func testADayIsSpokenWithItsWeekdayAndItsMonthInFull() throws {
        let spoken = try spokenDays("en", "en_US")
        XCTAssertEqual(spoken[0], "Monday, November 30")
        XCTAssertEqual(spoken[4], "Friday, December 4")
    }

    func testTodayIsSpokenAsToday() throws {
        XCTAssertEqual(try spokenDays("en", "en_US")[3], "Today, Thursday, December 3")
        // The system decides whether a space parts the date from the weekday.
        let chinese = try spokenDays("zh-Hans", "zh_Hans_CN")[3]
        XCTAssertTrue(chinese.hasPrefix("今天，12月3日"), chinese)
        XCTAssertTrue(chinese.hasSuffix("星期四"), chinese)
    }
}
