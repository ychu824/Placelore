import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class InsightsMonthTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUp() {
        super.setUp()
        container = try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    override func tearDown() {
        container = nil
        super.tearDown()
    }

    private func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private var utc: Calendar { calendar("UTC") }
    private var pacific: Calendar { calendar("America/Los_Angeles") }

    private func moment(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 10, _ minute: Int = 0, in calendar: Calendar? = nil) -> Date {
        (calendar ?? utc).date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// The place is inserted before its stays are linked: iOS 17 traps when
    /// two models that are both in no context are linked.
    @discardableResult
    private func place(_ name: String, at arrivals: [Date]) -> Place {
        let place = Place(name: name, latitude: 37.78, longitude: -122.41)
        context.insert(place)
        for arrival in arrivals {
            place.visits.append(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(1800), place: place))
        }
        return place
    }

    private func report(_ places: [Place], for month: Date, in calendar: Calendar? = nil, now: Date? = nil) -> MonthlyReport {
        ReportGenerator.generateMonthlyReport(
            places: places, minStayMinutes: 10, referenceDate: month, now: now ?? month, calendar: calendar ?? utc
        )
    }

    @discardableResult
    private func stay(at place: Place, from arrival: Date, to departure: Date?) -> Visit {
        let visit = Visit(arrivalDate: arrival, departureDate: departure, place: place)
        place.visits.append(visit)
        return visit
    }

    // MARK: - A streak is of days with a stay, not of days on which one began

    /// Friday evening to Monday morning in one place is four days there.
    func testAStayOverSeveralDaysCountsForEachOfThem() {
        let home = place("Home", at: [])
        stay(at: home, from: moment(2026, 11, 6, 18), to: moment(2026, 11, 9, 8))

        XCTAssertEqual(report([home], for: moment(2026, 11, 15)).longestStreakDays, 4)
    }

    func testAStayThatEndsAtMidnightDoesNotReachTheNextDay() {
        let cafe = place("Cafe", at: [moment(2026, 11, 5)])
        stay(at: cafe, from: moment(2026, 11, 3, 20), to: moment(2026, 11, 4, 0))

        XCTAssertEqual(report([cafe], for: moment(2026, 11, 15)).longestStreakDays, 1)
    }

    func testAStayBegunTheMonthBeforeCountsForItsDaysInEachMonth() {
        let hotel = place("Hotel", at: [moment(2026, 11, 3)])
        stay(at: hotel, from: moment(2026, 10, 30, 15), to: moment(2026, 11, 2, 11))

        XCTAssertEqual(report([hotel], for: moment(2026, 11, 15)).longestStreakDays, 3, "the 1st, the 2nd and the 3rd")
        XCTAssertEqual(report([hotel], for: moment(2026, 10, 15)).longestStreakDays, 2, "the 30th and the 31st")
    }

    /// Left on the last day of October: nothing of it is in November.
    func testAStayOverBeforeTheMonthBeganCountsForNoneOfItsDays() {
        let hotel = place("Hotel", at: [moment(2026, 11, 2)])
        stay(at: hotel, from: moment(2026, 10, 30, 15), to: moment(2026, 11, 1, 0))

        XCTAssertEqual(report([hotel], for: moment(2026, 11, 15)).longestStreakDays, 1)
    }

    func testAStayOfTheMonthAfterCountsForNoneOfThisMonthsDays() {
        let cafe = place("Cafe", at: [moment(2026, 11, 3), moment(2026, 11, 5), moment(2026, 12, 4)])

        XCTAssertEqual(report([cafe], for: moment(2026, 11, 15)).longestStreakDays, 1)
    }

    func testAStayStillOpenCountsUpToNow() {
        let home = place("Home", at: [])
        stay(at: home, from: moment(2026, 11, 10, 9), to: nil)

        XCTAssertEqual(report([home], for: moment(2026, 11, 15), now: moment(2026, 11, 11, 20)).longestStreakDays, 2)
    }

    /// Open for ten days: the tracker lost it, and nobody knows when it ended.
    func testAStayTheTrackerLostCountsForTheDayItBegan() {
        let home = place("Home", at: [])
        stay(at: home, from: moment(2026, 11, 10, 9), to: nil)

        XCTAssertEqual(report([home], for: moment(2026, 11, 15), now: moment(2026, 11, 20, 9)).longestStreakDays, 1)
    }

    // MARK: - The month

    /// A month begins a day earlier everywhere to the west of the line: read
    /// there, the first instant of March is still in February.
    func testTheMonthIsNamedInTheCalendarsTimeZone() {
        let kiritimati = calendar("Pacific/Kiritimati")
        let zone = kiritimati.timeZone
        let midMarch = moment(2025, 3, 15, in: kiritimati)

        let name = report([], for: midMarch, in: kiritimati).month

        XCTAssertEqual(name, DateText.fullMonthYear(midMarch, timeZone: zone))
        XCTAssertNotEqual(name, DateText.fullMonthYear(moment(2025, 2, 15, in: kiritimati), timeZone: zone))
    }

    func testTheReportKnowsWhereItsMonthStarts() {
        let cafe = place("Cafe", at: [moment(2026, 11, 10)])

        XCTAssertEqual(report([cafe], for: moment(2026, 11, 15)).monthStart, moment(2026, 11, 1, 0))
        XCTAssertEqual(
            report([cafe], for: moment(2026, 11, 15), in: pacific).monthStart,
            moment(2026, 11, 1, 0, in: pacific)
        )
    }

    func testTheMonthOfAStayIsReadInTheCalendarsTimeZone() {
        // December 1, 05:00 UTC is still November 30 in Los Angeles.
        let cafe = place("Cafe", at: [moment(2026, 12, 1, 5)])

        XCTAssertEqual(report([cafe], for: moment(2026, 11, 15)).totalVisits, 0)
        XCTAssertEqual(report([cafe], for: moment(2026, 11, 15), in: pacific).totalVisits, 1)
        XCTAssertEqual(report([cafe], for: moment(2026, 11, 15), in: pacific).placesVisited, 1)
    }

    // MARK: - New places

    func testAPlaceFirstVisitedInTheMonthIsNew() {
        let known = place("Office", at: [moment(2026, 10, 20), moment(2026, 11, 5)])
        let new = place("Market", at: [moment(2026, 11, 9), moment(2026, 11, 3)])
        let later = place("Museum", at: [moment(2026, 12, 2)])

        XCTAssertEqual(report([known, new, later], for: moment(2026, 11, 15)).newPlaces, 1)
    }

    func testAPlaceIsNewInTheMonthOfItsFirstStayAlone() {
        let market = place("Market", at: [moment(2026, 12, 2), moment(2026, 11, 3)])

        XCTAssertEqual(report([market], for: moment(2026, 11, 15)).newPlaces, 1)
        XCTAssertEqual(report([market], for: moment(2026, 12, 15)).newPlaces, 0)
    }

    func testAPlaceWithoutStaysIsNotNew() {
        let pinned = place("Pinned", at: [])
        let market = place("Market", at: [moment(2026, 11, 3)])

        XCTAssertEqual(report([pinned, market], for: moment(2026, 11, 15)).newPlaces, 1)
        XCTAssertEqual(report([pinned], for: moment(2026, 11, 15)).newPlaces, 0)
    }

    func testAFirstStayAtTheFirstInstantOfAMonthBelongsToIt() {
        let market = place("Market", at: [moment(2026, 11, 1, 0)])

        XCTAssertEqual(report([market], for: moment(2026, 11, 15)).newPlaces, 1)
        XCTAssertEqual(report([market], for: moment(2026, 10, 15)).newPlaces, 0)
    }

    // MARK: - The longest streak

    func testTheLongestStreakIsTheLongestRunOfDaysWithAStay() {
        let cafe = place("Cafe", at: [
            moment(2026, 11, 9), moment(2026, 11, 10),
            moment(2026, 11, 3), moment(2026, 11, 4), moment(2026, 11, 4, 18), moment(2026, 11, 5),
            moment(2026, 11, 20),
        ])

        XCTAssertEqual(report([cafe], for: moment(2026, 11, 15)).longestStreakDays, 3)
    }

    func testTwoStaysOnOneDayAreOneDay() {
        let cafe = place("Cafe", at: [moment(2026, 11, 10, 9), moment(2026, 11, 10, 18)])

        XCTAssertEqual(report([cafe], for: moment(2026, 11, 15)).longestStreakDays, 1)
    }

    func testAStreakRunsAcrossPlaces() {
        let cafe = place("Cafe", at: [moment(2026, 11, 3), moment(2026, 11, 5)])
        let office = place("Office", at: [moment(2026, 11, 4)])

        XCTAssertEqual(report([cafe, office], for: moment(2026, 11, 15)).longestStreakDays, 3)
    }

    func testAStreakIsCutAtTheEdgesOfTheMonth() {
        let cafe = place("Cafe", at: [
            moment(2026, 10, 29), moment(2026, 10, 30), moment(2026, 10, 31),
            moment(2026, 11, 1), moment(2026, 11, 2),
        ])

        XCTAssertEqual(report([cafe], for: moment(2026, 11, 15)).longestStreakDays, 2)
        XCTAssertEqual(report([cafe], for: moment(2026, 10, 15)).longestStreakDays, 3)
    }

    func testAMonthWithoutStaysHasNoStreakAndNoNewPlace() {
        let cafe = place("Cafe", at: [moment(2026, 10, 20)])
        let empty = report([cafe], for: moment(2026, 11, 15))

        XCTAssertEqual(empty.longestStreakDays, 0)
        XCTAssertEqual(empty.newPlaces, 0)
        XCTAssertTrue(empty.isEmpty)
    }

    func testTheDaysOfAStreakAreReadInTheCalendarsTimeZone() {
        // November 10, 23:30 and November 11, 00:30 UTC: one evening in Los
        // Angeles.
        let cafe = place("Cafe", at: [moment(2026, 11, 10, 23, 30), moment(2026, 11, 11, 0, 30)])

        XCTAssertEqual(report([cafe], for: moment(2026, 11, 15)).longestStreakDays, 2)
        XCTAssertEqual(report([cafe], for: moment(2026, 11, 15), in: pacific).longestStreakDays, 1)
    }

    /// In Cairo, April 25, 2025 began at one o'clock: midnight was skipped.
    func testAStreakRunsAcrossADayWithoutAMidnight() {
        let cairo = calendar("Africa/Cairo")
        let cafe = place("Cafe", at: [24, 25, 26].map { moment(2025, 4, $0, 10, in: cairo) })

        XCTAssertEqual(report([cafe], for: moment(2025, 4, 15, in: cairo), in: cairo).longestStreakDays, 3)
    }

    // MARK: - The months to choose from

    func testWithoutStaysThereIsOnlyTheCurrentMonth() {
        XCTAssertEqual(
            ReportGenerator.months(of: [place("Pinned", at: [])], now: moment(2026, 12, 5), calendar: utc),
            [moment(2026, 12, 1, 0)]
        )
    }

    func testMonthsWithStaysRunNewestFirstAfterTheCurrentOne() {
        let cafe = place("Cafe", at: [moment(2026, 9, 3), moment(2026, 11, 20)])
        let office = place("Office", at: [moment(2026, 9, 28)])

        XCTAssertEqual(
            ReportGenerator.months(of: [cafe, office], now: moment(2026, 12, 5), calendar: utc),
            [moment(2026, 12, 1, 0), moment(2026, 11, 1, 0), moment(2026, 9, 1, 0)]
        )
    }

    func testTheCurrentMonthIsListedOnce() {
        let cafe = place("Cafe", at: [moment(2026, 12, 2), moment(2026, 12, 4)])

        XCTAssertEqual(
            ReportGenerator.months(of: [cafe], now: moment(2026, 12, 5), calendar: utc),
            [moment(2026, 12, 1, 0)]
        )
    }

    func testMonthsRunAcrossYears() {
        let cafe = place("Cafe", at: [moment(2025, 12, 30), moment(2026, 1, 2)])

        XCTAssertEqual(
            ReportGenerator.months(of: [cafe], now: moment(2026, 2, 5), calendar: utc),
            [moment(2026, 2, 1, 0), moment(2026, 1, 1, 0), moment(2025, 12, 1, 0)]
        )
    }

    func testMonthsAreReadInTheCalendarsTimeZone() {
        // December 1, 05:00 UTC is still November 30 in Los Angeles.
        let cafe = place("Cafe", at: [moment(2026, 12, 1, 5)])
        let now = moment(2026, 12, 15)

        XCTAssertEqual(ReportGenerator.months(of: [cafe], now: now, calendar: utc), [moment(2026, 12, 1, 0)])
        XCTAssertEqual(
            ReportGenerator.months(of: [cafe], now: now, calendar: pacific),
            [moment(2026, 12, 1, 0, in: pacific), moment(2026, 11, 1, 0, in: pacific)]
        )
    }
}
