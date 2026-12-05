import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class ReportViewModelTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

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

    private func moment(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 10) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    /// Two stays in November 2025 and one in December 2025.
    private func makeCafe() -> Place {
        let cafe = Place(name: "Cafe", latitude: 37.78, longitude: -122.41)
        context.insert(cafe)
        // A day each: long enough to rank whatever the shortest stay is set
        // to on the machine that runs this.
        for arrival in [moment(2025, 11, 3), moment(2025, 11, 20), moment(2025, 12, 2)] {
            cafe.visits.append(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(86_400), place: cafe))
        }
        return cafe
    }

    private let november = DateComponents(year: 2025, month: 11, day: 1)
    private var startOfNovember: Date { utc.date(from: november)! }
    private var startOfDecember: Date { moment(2025, 12, 1, 0) }

    func testTheReportIsOfTheCurrentMonthUntilAnotherIsChosen() {
        let model = ReportViewModel()

        model.refresh(places: [makeCafe()], now: moment(2025, 12, 5), calendar: utc)

        XCTAssertEqual(model.report?.monthStart, startOfDecember)
        XCTAssertEqual(model.report?.totalVisits, 1)
        XCTAssertEqual(model.months, [startOfDecember, startOfNovember])
    }

    func testChoosingAMonthShowsItsReport() {
        let model = ReportViewModel()
        let places = [makeCafe()]
        model.refresh(places: places, now: moment(2025, 12, 5), calendar: utc)

        model.choose(startOfNovember, places: places, now: moment(2025, 12, 5), calendar: utc)

        XCTAssertEqual(model.report?.monthStart, startOfNovember)
        XCTAssertEqual(model.report?.totalVisits, 2)
    }

    /// The report is built again when a stay changes and when the tab comes
    /// back: the month the reader chose stays.
    func testAChosenMonthIsKeptWhenTheReportIsBuiltAgain() {
        let model = ReportViewModel()
        let places = [makeCafe()]
        model.refresh(places: places, now: moment(2025, 12, 5), calendar: utc)
        model.choose(startOfNovember, places: places, now: moment(2025, 12, 5), calendar: utc)

        model.refresh(places: places, now: moment(2026, 1, 6), calendar: utc)

        XCTAssertEqual(model.report?.monthStart, startOfNovember)
        XCTAssertEqual(model.months, [moment(2026, 1, 1, 0), startOfDecember, startOfNovember])
    }

    func testTheCurrentMonthFollowsTheCalendar() {
        let model = ReportViewModel()
        let places = [makeCafe()]

        model.refresh(places: places, now: moment(2025, 11, 30), calendar: utc)
        XCTAssertEqual(model.report?.monthStart, startOfNovember)

        model.refresh(places: places, now: moment(2025, 12, 1), calendar: utc)
        XCTAssertEqual(model.report?.monthStart, startOfDecember)
    }

    /// Back on the current month, the reader is not held in it when the
    /// next one starts.
    func testChoosingTheCurrentMonthFollowsTheCalendarAgain() {
        let model = ReportViewModel()
        let places = [makeCafe()]
        model.refresh(places: places, now: moment(2025, 12, 5), calendar: utc)
        model.choose(startOfNovember, places: places, now: moment(2025, 12, 5), calendar: utc)

        model.choose(startOfDecember, places: places, now: moment(2025, 12, 5), calendar: utc)
        XCTAssertEqual(model.report?.monthStart, startOfDecember)

        model.refresh(places: places, now: moment(2026, 1, 2), calendar: utc)
        XCTAssertEqual(model.report?.monthStart, moment(2026, 1, 1, 0))
    }

    /// Its stays were deleted while it was shown: it is no longer a month
    /// to choose, and there would be no way out of it.
    func testAChosenMonthThatLostItsStaysGivesWayToTheCurrentOne() {
        let model = ReportViewModel()
        let cafe = makeCafe()
        model.refresh(places: [cafe], now: moment(2025, 12, 5), calendar: utc)
        model.choose(startOfNovember, places: [cafe], now: moment(2025, 12, 5), calendar: utc)

        cafe.visits.removeAll { $0.arrivalDate < startOfDecember }
        model.refresh(places: [cafe], now: moment(2025, 12, 5), calendar: utc)

        XCTAssertEqual(model.report?.monthStart, startOfDecember)
        XCTAssertEqual(model.months, [startOfDecember])
    }

    /// Read when the report is built, and not while the screen is drawn:
    /// the screen is drawn again before a deleted place has left the report.
    func testThePictureToShareIsOfTheMonthShown() {
        let model = ReportViewModel()
        let places = [makeCafe()]

        model.refresh(places: places, now: moment(2025, 12, 5), calendar: utc)
        XCTAssertEqual(model.shareContent?.month, model.report?.month)
        XCTAssertEqual(model.shareContent?.tiles.first?.value, "1")

        model.choose(startOfNovember, places: places, now: moment(2025, 12, 5), calendar: utc)
        XCTAssertEqual(model.shareContent?.month, model.report?.month)
        XCTAssertEqual(model.shareContent?.topPlaces.map(\.name), ["Cafe"])
    }

    func testTheTopPlacesListedAreOfTheMonthShown() {
        let model = ReportViewModel()
        let places = [makeCafe()]

        model.refresh(places: places, now: moment(2025, 12, 5), calendar: utc)
        XCTAssertEqual(model.topPlaces.map(\.stays), ["1 stay"])

        model.choose(startOfNovember, places: places, now: moment(2025, 12, 5), calendar: utc)
        XCTAssertEqual(model.topPlaces.map(\.name), ["Cafe"])
        XCTAssertEqual(model.topPlaces.map(\.stays), ["2 stays"])

        model.refresh(places: places, now: moment(2026, 1, 6), calendar: utc)
        model.choose(startOfDecember, places: places, now: moment(2026, 1, 6), calendar: utc)
        model.choose(moment(2026, 1, 1, 0), places: places, now: moment(2026, 1, 6), calendar: utc)
        XCTAssertTrue(model.topPlaces.isEmpty, "January has no stays")
    }

    func testAMonthWithoutStaysHasNoPictureToShare() {
        let model = ReportViewModel()
        let places = [makeCafe()]
        model.refresh(places: places, now: moment(2025, 12, 5), calendar: utc)
        XCTAssertNotNil(model.shareContent)

        model.refresh(places: places, now: moment(2026, 1, 6), calendar: utc)

        XCTAssertEqual(model.report?.isEmpty, true)
        XCTAssertNil(model.shareContent)
    }

    func testAMonthThatIsNotOfferedCannotBeChosen() {
        let model = ReportViewModel()
        let places = [makeCafe()]
        model.refresh(places: places, now: moment(2025, 12, 5), calendar: utc)

        model.choose(moment(2025, 10, 1, 0), places: places, now: moment(2025, 12, 5), calendar: utc)

        XCTAssertEqual(model.report?.monthStart, startOfDecember)
    }
}
