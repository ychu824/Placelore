import XCTest
import CoreLocation
import SwiftData
@testable import PlaceNotes

@MainActor
final class LogbookViewModelTests: XCTestCase {

    private var savedSettings: (Double?, Double?, Date?, Int, Double, Int)?

    /// `makeSettings` writes to the shared settings, which outlive the test.
    override func setUp() {
        super.setUp()
        let settings = AppSettings.shared
        savedSettings = (
            settings.homeLatitude, settings.homeLongitude, settings.homeCentroidComputedAt,
            settings.tripMinDays, settings.tripMinDistanceKm, settings.minStayMinutes
        )
    }

    override func tearDown() {
        if let savedSettings {
            let settings = AppSettings.shared
            settings.homeLatitude = savedSettings.0
            settings.homeLongitude = savedSettings.1
            settings.homeCentroidComputedAt = savedSettings.2
            settings.tripMinDays = savedSettings.3
            settings.tripMinDistanceKm = savedSettings.4
            settings.minStayMinutes = savedSettings.5
        }
        super.tearDown()
    }

    private func makeContainer() -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: config
        )
    }

    private func makePlace(in container: ModelContainer, name: String, lat: Double, lon: Double) -> Place {
        let p = Place(name: name, latitude: lat, longitude: lon)
        container.mainContext.insert(p)
        return p
    }

    @discardableResult
    private func makeVisit(arrival: Date, departure: Date?, place: Place) -> Visit {
        let v = Visit(arrivalDate: arrival, departureDate: departure, place: place)
        place.visits.append(v)
        return v
    }

    private func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 12) -> Date {
        var c = DateComponents(); c.year = y; c.month = mo; c.day = d; c.hour = h
        return Calendar.current.date(from: c)!
    }

    private func makeSettings(home: CLLocationCoordinate2D? = nil, computedAt: Date? = nil, minStay: Int = 0) -> AppSettings {
        let s = AppSettings.shared
        s.homeLatitude = home?.latitude
        s.homeLongitude = home?.longitude
        s.homeCentroidComputedAt = computedAt
        s.tripMinDays = 2
        s.tripMinDistanceKm = 50
        s.minStayMinutes = minStay
        return s
    }

    func testRefreshWithEmptyPlacesYieldsEmptySections() {
        let vm = LogbookViewModel()
        let settings = makeSettings()
        vm.refresh(places: [], settings: settings, referenceDate: date(2026, 5, 26))
        XCTAssertTrue(vm.sections.isEmpty)
    }

    func testRefreshAssemblesTripPlusThisWeekPlusEarlierInDescendingOrder() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        let hotel = makePlace(in: container, name: "Hotel", lat: 47.6062, lon: -122.3321)

        _ = makeVisit(arrival: date(2026, 5, 1, 10), departure: date(2026, 5, 1, 11), place: home)
        _ = makeVisit(arrival: date(2026, 5, 10, 10), departure: date(2026, 5, 10, 18), place: hotel)
        _ = makeVisit(arrival: date(2026, 5, 11, 10), departure: date(2026, 5, 11, 18), place: hotel)
        _ = makeVisit(arrival: date(2026, 5, 25, 10), departure: date(2026, 5, 25, 11), place: home)

        let settings = makeSettings(home: home.coordinate, computedAt: date(2026, 5, 26))
        let vm = LogbookViewModel()
        vm.refresh(places: [home, hotel], settings: settings, referenceDate: date(2026, 5, 26))

        XCTAssertEqual(vm.sections.count, 3)
        if case .thisWeek = vm.sections[0] {} else { XCTFail("expected thisWeek first") }
        if case .trip = vm.sections[1] {} else { XCTFail("expected trip second") }
        if case .earlier = vm.sections[2] {} else { XCTFail("expected earlier last") }
    }

    func testRefreshSkipsHomeRecomputeWhenCacheFresh() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        _ = makeVisit(arrival: date(2026, 5, 25, 23), departure: date(2026, 5, 26, 6), place: home)

        let cached = CLLocationCoordinate2D(latitude: 1.0, longitude: 2.0)
        let settings = makeSettings(home: cached, computedAt: date(2026, 5, 25))

        let vm = LogbookViewModel()
        vm.refresh(places: [home], settings: settings, referenceDate: date(2026, 5, 26))

        XCTAssertEqual(settings.homeLatitude, 1.0)
        XCTAssertEqual(settings.homeLongitude, 2.0)
    }

    func testRefreshRecomputesHomeWhenCacheStale() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        for offset in 1...3 {
            _ = makeVisit(
                arrival: date(2026, 5, 26 - offset, 23),
                departure: date(2026, 5, 27 - offset, 6),
                place: home
            )
        }

        let stale = date(2026, 5, 1)
        let settings = makeSettings(home: CLLocationCoordinate2D(latitude: 1.0, longitude: 2.0), computedAt: stale)

        let vm = LogbookViewModel()
        vm.refresh(places: [home], settings: settings, referenceDate: date(2026, 5, 26))

        XCTAssertEqual(settings.homeLatitude!, 40.7128, accuracy: 0.001)
        XCTAssertEqual(settings.homeLongitude!, -74.0060, accuracy: 0.001)
    }

    func testRefreshRespondsToMinDistanceChange() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        let nearby = makePlace(in: container, name: "Newark", lat: 40.7357, lon: -74.1724)
        _ = makeVisit(arrival: date(2026, 5, 10, 10), departure: date(2026, 5, 10, 18), place: nearby)
        _ = makeVisit(arrival: date(2026, 5, 11, 10), departure: date(2026, 5, 11, 18), place: nearby)

        let settings = makeSettings(home: home.coordinate, computedAt: date(2026, 5, 26))
        let vm = LogbookViewModel()
        vm.refresh(places: [home, nearby], settings: settings, referenceDate: date(2026, 5, 26))
        XCTAssertFalse(vm.sections.contains { if case .trip = $0 { return true }; return false })

        settings.tripMinDistanceKm = 5
        vm.refresh(places: [home, nearby], settings: settings, referenceDate: date(2026, 5, 26))
        XCTAssertTrue(vm.sections.contains { if case .trip = $0 { return true }; return false })
    }

    // MARK: - Today

    private func refreshed(_ places: [Place], home: Place, minStay: Int = 0, at reference: Date) -> LogbookViewModel {
        let viewModel = LogbookViewModel()
        viewModel.refresh(
            places: places,
            settings: makeSettings(home: home.coordinate, computedAt: reference, minStay: minStay),
            referenceDate: reference
        )
        return viewModel
    }

    private func thisWeek(in viewModel: LogbookViewModel) -> [Visit]? {
        for section in viewModel.sections {
            if case .thisWeek(let visits) = section { return visits }
        }
        return nil
    }

    func testTodaysStaysAreListedNewestFirst() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        let cafe = makePlace(in: container, name: "Cafe", lat: 40.7130, lon: -74.0050)
        let morning = makeVisit(arrival: date(2026, 5, 26, 8), departure: date(2026, 5, 26, 9), place: home)
        let noon = makeVisit(arrival: date(2026, 5, 26, 12), departure: date(2026, 5, 26, 13), place: cafe)
        makeVisit(arrival: date(2026, 5, 25, 10), departure: date(2026, 5, 25, 11), place: home)

        let viewModel = refreshed([home, cafe], home: home, at: date(2026, 5, 26, 18))

        XCTAssertEqual(viewModel.today.map(\.id), [noon.id, morning.id])
        XCTAssertFalse(viewModel.isEmpty)
    }

    func testTodaysStaysLeaveThisWeek() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        makeVisit(arrival: date(2026, 5, 26, 8), departure: date(2026, 5, 26, 9), place: home)
        let yesterday = makeVisit(arrival: date(2026, 5, 25, 10), departure: date(2026, 5, 25, 11), place: home)

        let viewModel = refreshed([home], home: home, at: date(2026, 5, 26, 18))

        XCTAssertEqual(thisWeek(in: viewModel)?.map(\.id), [yesterday.id])
    }

    func testThereIsNoThisWeekWhenAllItsStaysAreToday() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        makeVisit(arrival: date(2026, 5, 26, 8), departure: date(2026, 5, 26, 9), place: home)

        let viewModel = refreshed([home], home: home, at: date(2026, 5, 26, 18))

        XCTAssertNil(thisWeek(in: viewModel))
        XCTAssertEqual(viewModel.today.count, 1)
        XCTAssertFalse(viewModel.isEmpty)
    }

    func testAStayOnATripStillShowsUnderToday() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        let hotel = makePlace(in: container, name: "Hotel", lat: 47.6062, lon: -122.3321)
        makeVisit(arrival: date(2026, 5, 1, 10), departure: date(2026, 5, 1, 11), place: home)
        makeVisit(arrival: date(2026, 5, 24, 10), departure: date(2026, 5, 24, 18), place: hotel)
        makeVisit(arrival: date(2026, 5, 25, 10), departure: date(2026, 5, 25, 18), place: hotel)
        let onTheTrip = makeVisit(arrival: date(2026, 5, 26, 10), departure: date(2026, 5, 26, 12), place: hotel)

        let viewModel = refreshed([home, hotel], home: home, at: date(2026, 5, 26, 18))

        XCTAssertEqual(viewModel.today.map(\.id), [onTheTrip.id])
        XCTAssertTrue(viewModel.sections.contains { if case .trip = $0 { return true } else { return false } })
    }

    func testAStayTooShortForTheLogbookIsNotUnderToday() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        makeVisit(arrival: date(2026, 5, 26, 8), departure: date(2026, 5, 26, 8).addingTimeInterval(300), place: home)
        let longEnough = makeVisit(arrival: date(2026, 5, 26, 12), departure: date(2026, 5, 26, 13), place: home)

        let viewModel = refreshed([home], home: home, minStay: 10, at: date(2026, 5, 26, 18))

        XCTAssertEqual(viewModel.today.map(\.id), [longEnough.id])
    }

    func testNothingIsLoadedUntilTheFirstRefresh() {
        let viewModel = LogbookViewModel()
        XCTAssertFalse(viewModel.hasLoaded)

        viewModel.refresh(places: [], settings: makeSettings(), referenceDate: date(2026, 5, 26))

        XCTAssertTrue(viewModel.hasLoaded)
    }

    /// Arrived in the evening and still there in the morning: it is where
    /// the person is, so it cannot drop out of the logbook at midnight.
    func testAStayStillOpenFromLastNightStaysInTheLogbook() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        let lastNight = makeVisit(arrival: date(2026, 5, 25, 18), departure: nil, place: home)

        let viewModel = refreshed([home], home: home, minStay: 10, at: date(2026, 5, 26, 7))

        XCTAssertTrue(viewModel.today.isEmpty)
        XCTAssertEqual(thisWeek(in: viewModel)?.map(\.id), [lastNight.id])
    }

    func testAStayLeftOpenForDaysIsNotInTheLogbook() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        makeVisit(arrival: date(2026, 5, 23, 18), departure: nil, place: home)

        let viewModel = refreshed([home], home: home, minStay: 10, at: date(2026, 5, 26, 7))

        XCTAssertTrue(viewModel.isEmpty)
    }

    /// A rolling 24 hours would put both of these under Today.
    func testTodayStartsAtMidnight() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: date(2026, 5, 26))
        let lateLastNight = makeVisit(
            arrival: midnight.addingTimeInterval(-3600), departure: midnight.addingTimeInterval(-1200), place: home
        )
        let afterMidnight = makeVisit(
            arrival: midnight.addingTimeInterval(300), departure: midnight.addingTimeInterval(1200), place: home
        )

        let viewModel = refreshed([home], home: home, at: midnight.addingTimeInterval(1800))

        XCTAssertEqual(viewModel.today.map(\.id), [afterMidnight.id])
        XCTAssertEqual(thisWeek(in: viewModel)?.map(\.id), [lateLastNight.id])
    }

    // MARK: - The week strip. May 26, 2026 is a Tuesday.

    private func weekCounts(_ viewModel: LogbookViewModel) -> [Int: Int] {
        Dictionary(
            viewModel.week.map { (Calendar.current.component(.day, from: $0.date), $0.stayCount) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    func testTheWeekCountsTheStaysOfEachOfItsDays() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        makeVisit(arrival: date(2026, 5, 20, 10), departure: date(2026, 5, 20, 11), place: home)
        makeVisit(arrival: date(2026, 5, 25, 10), departure: date(2026, 5, 25, 11), place: home)
        makeVisit(arrival: date(2026, 5, 26, 8), departure: date(2026, 5, 26, 9), place: home)
        makeVisit(arrival: date(2026, 5, 26, 12), departure: date(2026, 5, 26, 13), place: home)

        let viewModel = refreshed([home], home: home, at: date(2026, 5, 26, 18))

        XCTAssertEqual(viewModel.week.count, 7)
        XCTAssertEqual(weekCounts(viewModel)[25], 1)
        XCTAssertEqual(weekCounts(viewModel)[26], 2)
        XCTAssertEqual(viewModel.week.reduce(0) { $0 + $1.stayCount }, 3)
        XCTAssertEqual(viewModel.week.filter(\.isToday).map { Calendar.current.component(.day, from: $0.date) }, [26])
    }

    func testAStayTooShortForTheLogbookIsNotInTheWeek() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        makeVisit(arrival: date(2026, 5, 26, 8), departure: date(2026, 5, 26, 8).addingTimeInterval(300), place: home)
        makeVisit(arrival: date(2026, 5, 26, 12), departure: date(2026, 5, 26, 13), place: home)

        let viewModel = refreshed([home], home: home, minStay: 10, at: date(2026, 5, 26, 18))

        XCTAssertEqual(weekCounts(viewModel)[26], 1)
    }

    func testAStayOnATripCountsInTheWeek() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        let hotel = makePlace(in: container, name: "Hotel", lat: 47.6062, lon: -122.3321)
        makeVisit(arrival: date(2026, 5, 1, 10), departure: date(2026, 5, 1, 11), place: home)
        makeVisit(arrival: date(2026, 5, 24, 10), departure: date(2026, 5, 24, 18), place: hotel)
        makeVisit(arrival: date(2026, 5, 25, 10), departure: date(2026, 5, 25, 18), place: hotel)
        makeVisit(arrival: date(2026, 5, 26, 10), departure: date(2026, 5, 26, 12), place: hotel)

        let viewModel = refreshed([home, hotel], home: home, at: date(2026, 5, 26, 18))

        XCTAssertTrue(viewModel.sections.contains { if case .trip = $0 { return true } else { return false } })
        XCTAssertEqual(weekCounts(viewModel)[25], 1)
        XCTAssertEqual(weekCounts(viewModel)[26], 1)
    }

    /// Without a stay there is no home to find, and the refresh ends early.
    func testTheWeekIsSetWhenNoHomeCanBeFound() {
        let viewModel = LogbookViewModel()

        viewModel.refresh(places: [], settings: makeSettings(), referenceDate: date(2026, 5, 26, 18))

        XCTAssertEqual(viewModel.week.count, 7)
        XCTAssertEqual(viewModel.week.map(\.stayCount), [0, 0, 0, 0, 0, 0, 0])
    }

    func testAShortStayTheLogbookStillListsCountsInTheWeek() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        let capture = makeVisit(
            arrival: date(2026, 5, 26, 8), departure: date(2026, 5, 26, 8).addingTimeInterval(60), place: home
        )
        capture.isQuickCapture = true
        let noted = makeVisit(
            arrival: date(2026, 5, 26, 12), departure: date(2026, 5, 26, 12).addingTimeInterval(60), place: home
        )
        let entry = JournalEntry(body: "Note")
        container.mainContext.insert(entry)
        entry.place = home
        entry.visit = noted

        let viewModel = refreshed([home], home: home, minStay: 10, at: date(2026, 5, 26, 18))

        XCTAssertEqual(weekCounts(viewModel)[26], 2)
    }

    func testTheStayOfAnEarlierYearIsPickedForItsDay() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        makeVisit(arrival: date(2026, 5, 25, 12), departure: date(2026, 5, 25, 13), place: home)
        let lastYear = makeVisit(arrival: date(2025, 5, 26, 12), departure: date(2025, 5, 26, 13), place: home)
        let viewModel = LogbookViewModel()

        viewModel.refresh(places: [home], settings: makeSettings(), referenceDate: date(2026, 5, 26, 18))

        XCTAssertEqual(viewModel.onThisDay, OnThisDayPick(visit: lastYear, yearsAgo: 1))
    }

    func testAStayTooShortForTheLogbookIsNotPickedForItsDay() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        makeVisit(
            arrival: date(2025, 5, 26, 12), departure: date(2025, 5, 26, 12).addingTimeInterval(5 * 60), place: home
        )
        let viewModel = LogbookViewModel()

        viewModel.refresh(places: [home], settings: makeSettings(minStay: 10), referenceDate: date(2026, 5, 26, 18))

        XCTAssertNil(viewModel.onThisDay)
    }

    func testThePickGoesWithItsStay() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        let lastYear = makeVisit(arrival: date(2025, 5, 26, 12), departure: date(2025, 5, 26, 13), place: home)
        let viewModel = LogbookViewModel()
        viewModel.refresh(places: [home], settings: makeSettings(), referenceDate: date(2026, 5, 26, 18))
        XCTAssertNotNil(viewModel.onThisDay)

        ModelDeletion.delete(lastYear, in: container.mainContext)

        XCTAssertNil(viewModel.onThisDay)
    }

    func testThePickGoesWithItsPlace() {
        let container = makeContainer()
        let park = makePlace(in: container, name: "Park", lat: 40.7128, lon: -74.0060)
        makeVisit(arrival: date(2025, 5, 26, 12), departure: date(2025, 5, 26, 13), place: park)
        let viewModel = LogbookViewModel()
        viewModel.refresh(places: [park], settings: makeSettings(), referenceDate: date(2026, 5, 26, 18))
        XCTAssertNotNil(viewModel.onThisDay)

        // The place alone: its stay is still there, and opens nothing.
        container.mainContext.delete(park)

        XCTAssertNil(viewModel.onThisDay)
    }

    func testTheStripIsNotShownBeforeTheFirstRefresh() {
        XCTAssertFalse(LogbookViewModel().showsWeek)
    }

    func testTheStripIsNotShownOverAnEmptyLogbook() {
        let viewModel = LogbookViewModel()

        viewModel.refresh(places: [], settings: makeSettings(), referenceDate: date(2026, 5, 26, 18))

        XCTAssertEqual(viewModel.week.count, 7)
        XCTAssertFalse(viewModel.showsWeek)
    }

    func testTheStripIsShownOnceTheLogbookHoldsAStay() {
        let container = makeContainer()
        let home = makePlace(in: container, name: "Home", lat: 40.7128, lon: -74.0060)
        makeVisit(arrival: date(2026, 5, 2, 10), departure: date(2026, 5, 2, 11), place: home)

        let viewModel = refreshed([home], home: home, at: date(2026, 5, 26, 18))

        XCTAssertEqual(viewModel.week.reduce(0) { $0 + $1.stayCount }, 0)
        XCTAssertTrue(viewModel.showsWeek)
    }

    func testALogbookWithNothingInItIsEmpty() {
        let viewModel = LogbookViewModel()
        viewModel.refresh(places: [], settings: makeSettings(), referenceDate: date(2026, 5, 26, 18))

        XCTAssertTrue(viewModel.isEmpty)
    }
}
