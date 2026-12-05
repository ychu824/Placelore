import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class ReportGeneratorTests: XCTestCase {

    /// iOS 17 traps when two models that are both in no context are linked:
    /// every place is inserted here before its visits are linked.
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

    // MARK: - Frequent Places

    func testFrequentPlacesFiltersShortVisits() {
        let place = makePlaceWithVisits(name: "Cafe", durations: [5, 15, 25])
        let rankings = ReportGenerator.frequentPlaces(
            from: [place],
            since: Date().addingTimeInterval(-86400),
            minStayMinutes: 10
        )
        XCTAssertEqual(rankings.count, 1)
        XCTAssertEqual(rankings.first?.qualifiedStays, 2) // 15 + 25, not the 5 min one
        XCTAssertEqual(rankings.first?.totalMinutes, 40) // 15 + 25
    }

    func testFrequentPlacesExcludesPlaceWithNoQualifiedVisits() {
        let place = makePlaceWithVisits(name: "Quick Stop", durations: [1, 2, 3])
        let rankings = ReportGenerator.frequentPlaces(
            from: [place],
            since: Date().addingTimeInterval(-86400),
            minStayMinutes: 10
        )
        XCTAssertTrue(rankings.isEmpty)
    }

    func testFrequentPlacesSortsByStaysThenMinutes() {
        let cafeVisits = makePlaceWithVisits(name: "Cafe", durations: [30, 30, 30]) // 3 stays, 90 min
        let gymVisits = makePlaceWithVisits(name: "Gym", durations: [60, 60]) // 2 stays, 120 min
        let libVisits = makePlaceWithVisits(name: "Library", durations: [20, 20]) // 2 stays, 40 min

        let rankings = ReportGenerator.frequentPlaces(
            from: [gymVisits, cafeVisits, libVisits],
            since: Date().addingTimeInterval(-86400),
            minStayMinutes: 10
        )

        XCTAssertEqual(rankings.count, 3)
        XCTAssertEqual(rankings[0].place.name, "Cafe") // 3 stays wins
        XCTAssertEqual(rankings[1].place.name, "Gym") // 2 stays, 120 min > 40 min
        XCTAssertEqual(rankings[2].place.name, "Library")
    }

    func testFrequentPlacesFiltersByDate() {
        let place = Place(name: "Office", latitude: 37.78, longitude: -122.41)
        context.insert(place)
        let now = Date()

        // Visit from 2 days ago
        let oldVisit = Visit(
            arrivalDate: now.addingTimeInterval(-2 * 86400),
            departureDate: now.addingTimeInterval(-2 * 86400 + 3600),
            place: place
        )
        // Visit from today
        let recentVisit = Visit(
            arrivalDate: now.addingTimeInterval(-3600),
            departureDate: now,
            place: place
        )
        place.visits = [oldVisit, recentVisit]

        // Only look at last 24 hours
        let rankings = ReportGenerator.frequentPlaces(
            from: [place],
            since: now.addingTimeInterval(-86400),
            minStayMinutes: 10
        )
        XCTAssertEqual(rankings.count, 1)
        XCTAssertEqual(rankings.first?.qualifiedStays, 1)
    }

    func testFrequentPlacesReturnsEmptyForNoPlaces() {
        let rankings = ReportGenerator.frequentPlaces(
            from: [],
            since: Date().addingTimeInterval(-86400),
            minStayMinutes: 10
        )
        XCTAssertTrue(rankings.isEmpty)
    }

    // MARK: - Monthly Report

    func testMonthlyReportGeneration() {
        // Mid-month: stays an hour or two before "now" belong to last month
        // in the first hours of a month.
        let referenceDate = date(2026, 11, 15)
        let place = makePlaceWithVisits(name: "Office", durations: [60, 120, 30], endingAt: referenceDate)

        let report = ReportGenerator.generateMonthlyReport(
            places: [place],
            minStayMinutes: 10,
            referenceDate: referenceDate
        )

        XCTAssertFalse(report.month.isEmpty)
        XCTAssertEqual(report.totalVisits, 3)
        XCTAssertEqual(report.totalTrackedMinutes, 210) // 60 + 120 + 30
        XCTAssertEqual(report.topPlaces.count, 1)
    }

    func testMonthlyReportCapsAt10Places() {
        var places: [Place] = []
        for i in 0..<15 {
            places.append(makePlaceWithVisits(name: "Place \(i)", durations: [30]))
        }

        let report = ReportGenerator.generateMonthlyReport(
            places: places,
            minStayMinutes: 10
        )

        XCTAssertLessThanOrEqual(report.topPlaces.count, 10)
    }

    func testMonthlyReportTimeOfDay() {
        let place = Place(name: "Work", latitude: 37.78, longitude: -122.41)
        context.insert(place)
        let now = Date()

        // Create morning visits
        for _ in 0..<5 {
            var components = Calendar.current.dateComponents([.year, .month, .day], from: now)
            components.hour = 9
            let arrival = Calendar.current.date(from: components)!
            place.visits.append(
                Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(3600), place: place)
            )
        }
        // Create 1 evening visit
        var eveningComponents = Calendar.current.dateComponents([.year, .month, .day], from: now)
        eveningComponents.hour = 19
        let eveningArrival = Calendar.current.date(from: eveningComponents)!
        place.visits.append(
            Visit(arrivalDate: eveningArrival, departureDate: eveningArrival.addingTimeInterval(3600), place: place)
        )

        let report = ReportGenerator.generateMonthlyReport(places: [place], minStayMinutes: 10)
        XCTAssertEqual(report.totalVisits, 6)
        XCTAssertEqual(report.visitsByTimeOfDay[.morning], 5)
        XCTAssertEqual(report.visitsByTimeOfDay[.evening], 1)
        XCTAssertNil(report.visitsByTimeOfDay[.night])
    }

    func testMonthlyReportEmptyPlaces() {
        let report = ReportGenerator.generateMonthlyReport(places: [], minStayMinutes: 10)
        XCTAssertEqual(report.totalVisits, 0)
        XCTAssertEqual(report.totalTrackedMinutes, 0)
        XCTAssertTrue(report.topPlaces.isEmpty)
    }

    // MARK: - Places visited

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 10))!
    }

    private func makePlace(_ name: String, visitAt arrival: Date, minutes: Int) -> Place {
        let place = Place(name: name, latitude: 37.78, longitude: -122.41)
        context.insert(place)
        place.visits.append(
            Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(TimeInterval(minutes * 60)), place: place)
        )
        return place
    }

    private func novemberReport(_ places: [Place]) -> MonthlyReport {
        ReportGenerator.generateMonthlyReport(places: places, minStayMinutes: 10, referenceDate: date(2026, 11, 15))
    }

    func testPlacesVisitedIsNotCappedAtTheTopTen() {
        let places = (0..<12).map { makePlace("Place \($0)", visitAt: date(2026, 11, 10), minutes: 30) }
        let report = novemberReport(places)
        XCTAssertEqual(report.placesVisited, 12)
        XCTAssertEqual(report.topPlaces.count, 10)
    }

    func testPlacesVisitedCountsShortVisits() {
        let report = novemberReport([makePlace("Kiosk", visitAt: date(2026, 11, 10), minutes: 2)])
        XCTAssertEqual(report.placesVisited, 1)
        XCTAssertTrue(report.topPlaces.isEmpty)
    }

    func testPlacesVisitedIgnoresEarlierMonths() {
        let report = novemberReport([makePlace("Old", visitAt: date(2026, 10, 20), minutes: 30)])
        XCTAssertEqual(report.placesVisited, 0)
    }

    func testAMonthWithoutVisitsIsEmpty() {
        let old = makePlace("Old", visitAt: date(2026, 10, 20), minutes: 30)
        XCTAssertTrue(novemberReport([old]).isEmpty)

        let recent = makePlace("New", visitAt: date(2026, 11, 3), minutes: 30)
        XCTAssertFalse(novemberReport([old, recent]).isEmpty)
    }

    func testAMonthStopsWhereTheNextOneStarts() {
        let cafe = makePlace("Cafe", visitAt: date(2026, 11, 10), minutes: 30)
        let later = Visit(arrivalDate: date(2026, 12, 2), departureDate: date(2026, 12, 2).addingTimeInterval(45 * 60), place: cafe)
        cafe.visits.append(later)
        let decemberOnly = makePlace("Market", visitAt: date(2026, 12, 4), minutes: 60)

        let report = novemberReport([cafe, decemberOnly])

        XCTAssertEqual(report.totalVisits, 1)
        XCTAssertEqual(report.totalTrackedMinutes, 30)
        XCTAssertEqual(report.placesVisited, 1)
        XCTAssertEqual(report.topPlaces.map(\.place.name), ["Cafe"])
        XCTAssertEqual(report.topPlaces.first?.qualifiedStays, 1)
        XCTAssertEqual(report.topPlaces.first?.totalMinutes, 30)
    }

    func testFrequentPlacesWithoutAnEndStillCountEverythingSinceTheStart() {
        let cafe = makePlace("Cafe", visitAt: date(2026, 11, 10), minutes: 30)
        cafe.visits.append(Visit(arrivalDate: date(2026, 12, 2), departureDate: date(2026, 12, 2).addingTimeInterval(45 * 60), place: cafe))
        let rankings = ReportGenerator.frequentPlaces(from: [cafe], since: date(2026, 11, 1), minStayMinutes: 10)
        XCTAssertEqual(rankings.first?.qualifiedStays, 2)
    }

    func testTheDataKeyChangesWhenAVisitGetsLongerOrIsAdded() {
        let cafe = makePlace("Cafe", visitAt: date(2026, 11, 10), minutes: 30)
        let before = MonthlyReport.dataKey(for: [cafe])
        XCTAssertEqual(before, MonthlyReport.dataKey(for: [cafe]))

        cafe.visits[0].departureDate = cafe.visits[0].arrivalDate.addingTimeInterval(50 * 60)
        let longer = MonthlyReport.dataKey(for: [cafe])
        XCTAssertNotEqual(longer, before)

        cafe.visits.append(Visit(arrivalDate: date(2026, 11, 12), departureDate: date(2026, 11, 12), place: cafe))
        XCTAssertNotEqual(MonthlyReport.dataKey(for: [cafe]), longer)
    }

    func testTheDataKeyChangesWhenAVisitMovesToAnotherPlace() {
        let cafe = makePlace("Cafe", visitAt: date(2026, 11, 10), minutes: 30)
        let office = makePlace("Office", visitAt: date(2026, 11, 11), minutes: 30)
        let before = MonthlyReport.dataKey(for: [cafe, office])

        office.visits.append(cafe.visits.removeLast())

        XCTAssertEqual(cafe.visits.count, 0)
        XCTAssertEqual(office.visits.count, 2)
        XCTAssertNotEqual(MonthlyReport.dataKey(for: [cafe, office]), before)
    }

    /// The report lists its places by the names they had when it was built.
    func testTheDataKeyChangesWhenAPlaceIsRenamed() {
        let cafe = makePlace("Cafe", visitAt: date(2026, 11, 10), minutes: 30)
        let office = makePlace("Office", visitAt: date(2026, 11, 11), minutes: 30)
        let before = MonthlyReport.dataKey(for: [cafe, office])

        office.nickname = "Work"
        let renamed = MonthlyReport.dataKey(for: [cafe, office])
        XCTAssertNotEqual(renamed, before)
        XCTAssertEqual(renamed, MonthlyReport.dataKey(for: [cafe, office]))

        office.nickname = nil
        XCTAssertEqual(MonthlyReport.dataKey(for: [cafe, office]), before)
    }

    func testFrequentPlacesWithAnEndBeforeTheStartAreEmpty() {
        let cafe = makePlace("Cafe", visitAt: date(2026, 11, 10), minutes: 30)

        let rankings = ReportGenerator.frequentPlaces(
            from: [cafe],
            since: date(2026, 12, 1),
            until: date(2026, 11, 1),
            minStayMinutes: 1
        )

        XCTAssertTrue(rankings.isEmpty)
    }

    // MARK: - Helpers

    private func makePlaceWithVisits(name: String, durations: [Int], endingAt now: Date = Date()) -> Place {
        let place = Place(name: name, latitude: 37.78, longitude: -122.41)
        context.insert(place)
        for (index, duration) in durations.enumerated() {
            let arrival = now.addingTimeInterval(Double(-index) * 3600) // space them 1 hour apart
            let departure = arrival.addingTimeInterval(Double(duration) * 60)
            let visit = Visit(arrivalDate: arrival, departureDate: departure, place: place)
            place.visits.append(visit)
        }
        return place
    }
}
