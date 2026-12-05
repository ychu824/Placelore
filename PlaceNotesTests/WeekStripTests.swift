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
        XCTAssertEqual(levels, [.none, .few, .few, .many, .many])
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
        XCTAssertEqual(friday?.level, WeekStripDay.Level.none)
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
}
