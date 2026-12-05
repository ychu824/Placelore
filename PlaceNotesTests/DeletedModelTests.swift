import XCTest
import CoreLocation
import SwiftData
@testable import PlaceNotes

/// What was read at the last refresh can be deleted before the next one,
/// and a deleted model must not be read: its relationships still list what
/// they held, and an attribute of one of those traps.
@MainActor
final class DeletedModelTests: XCTestCase {

    private var container: ModelContainer!
    private var home: Place!
    private var savedHome: (Double?, Double?, Date?, Int)?
    private let noon = Calendar.current.date(from: DateComponents(year: 2026, month: 5, day: 26, hour: 12))!

    override func setUp() {
        super.setUp()
        container = try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        home = Place(name: "Home", latitude: 40.7128, longitude: -74.0060)
        container.mainContext.insert(home)
        let settings = AppSettings.shared
        savedHome = (settings.homeLatitude, settings.homeLongitude, settings.homeCentroidComputedAt, settings.minStayMinutes)
    }

    override func tearDown() {
        if let savedHome {
            let settings = AppSettings.shared
            settings.homeLatitude = savedHome.0
            settings.homeLongitude = savedHome.1
            settings.homeCentroidComputedAt = savedHome.2
            settings.minStayMinutes = savedHome.3
        }
        home = nil
        container = nil
        super.tearDown()
    }

    @discardableResult
    private func makeStay(hoursBeforeNoon hours: Double) -> Visit {
        let arrival = noon.addingTimeInterval(-hours * 3600)
        let stay = Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(1800), place: home)
        home.visits.append(stay)
        return stay
    }

    private func refreshedViewModel() -> LogbookViewModel {
        let settings = AppSettings.shared
        settings.homeLatitude = home.latitude
        settings.homeLongitude = home.longitude
        settings.homeCentroidComputedAt = noon
        settings.minStayMinutes = 0
        let viewModel = LogbookViewModel()
        viewModel.refresh(places: [home], settings: settings, referenceDate: noon)
        return viewModel
    }

    private func thisWeekCount(in viewModel: LogbookViewModel) -> Int? {
        for section in viewModel.sections {
            if case .thisWeek(let visits) = section { return visits.count }
        }
        return nil
    }

    func testAStayDeletedSinceTheLastRefreshIsNotUnderToday() throws {
        let kept = makeStay(hoursBeforeNoon: 4)
        let doomed = makeStay(hoursBeforeNoon: 2)
        try container.mainContext.save()
        let viewModel = refreshedViewModel()
        XCTAssertEqual(viewModel.today.count, 2)

        container.mainContext.delete(doomed)
        try container.mainContext.save()

        XCTAssertEqual(viewModel.today.count, 1)
        XCTAssertTrue(viewModel.today.first === kept)
    }

    func testASectionDropsAStayDeletedSinceTheLastRefresh() throws {
        makeStay(hoursBeforeNoon: 30)
        let doomed = makeStay(hoursBeforeNoon: 28)
        try container.mainContext.save()
        let viewModel = refreshedViewModel()
        XCTAssertEqual(thisWeekCount(in: viewModel), 2)

        container.mainContext.delete(doomed)
        try container.mainContext.save()

        XCTAssertEqual(thisWeekCount(in: viewModel), 1)
    }

    func testASectionWhoseStaysWereAllDeletedIsGone() throws {
        let doomed = makeStay(hoursBeforeNoon: 30)
        try container.mainContext.save()
        let viewModel = refreshedViewModel()
        XCTAssertFalse(viewModel.isEmpty)

        container.mainContext.delete(doomed)
        try container.mainContext.save()

        XCTAssertTrue(viewModel.sections.isEmpty)
        XCTAssertTrue(viewModel.isEmpty)
    }

    /// `model(for:)` hands out an instance for an identifier that is gone,
    /// and the first attribute read of it traps.
    func testADeletedModelIsNotFoundByItsIdentifier() throws {
        let context = container.mainContext
        let cafe = Place(name: "Cafe", latitude: 37.77, longitude: -122.42)
        context.insert(cafe)
        try context.save()
        let id = cafe.persistentModelID
        XCTAssertEqual(context.liveModel(Place.self, for: id)?.name, "Cafe")

        context.delete(cafe)
        XCTAssertNil(context.liveModel(Place.self, for: id), "deleted, not saved yet")
        try context.save()

        XCTAssertNil(context.liveModel(Place.self, for: id))
    }

    /// Runs last: without the guard this one does not fail, it traps.
    func testZAStayThatWasDeletedHasNoEntries() throws {
        let stay = makeStay(hoursBeforeNoon: 2)
        let entry = JournalEntry(title: "", body: "Gone", date: stay.arrivalDate.addingTimeInterval(60), photoAssetIdentifiers: ["a"])
        container.mainContext.insert(entry)
        home.journalEntries.append(entry)
        stay.journalEntries.append(entry)
        try container.mainContext.save()

        container.mainContext.delete(stay)
        container.mainContext.delete(home)
        try container.mainContext.save()

        XCTAssertTrue(StayEntries.belonging(to: stay).isEmpty)
        XCTAssertNil(StayEntries.note(for: stay))
        XCTAssertEqual(StayEntries.photoCount(for: stay), 0)
    }
}
