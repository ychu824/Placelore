import XCTest
import SwiftData
import CoreLocation
@testable import PlaceNotes

@MainActor
final class PlaceTests: XCTestCase {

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

    // MARK: - Initialization

    func testInitSetsProperties() {
        let place = Place(name: "Test Cafe", latitude: 37.78, longitude: -122.41, category: "Cafe")
        context.insert(place)
        XCTAssertEqual(place.name, "Test Cafe")
        XCTAssertEqual(place.latitude, 37.78)
        XCTAssertEqual(place.longitude, -122.41)
        XCTAssertEqual(place.category, "Cafe")
        XCTAssertTrue(place.visits.isEmpty)
    }

    func testInitCategoryDefaultsToNil() {
        let place = Place(name: "Unknown", latitude: 0, longitude: 0)
        context.insert(place)
        XCTAssertNil(place.category)
    }

    // MARK: - Coordinate

    func testCoordinate() {
        let place = Place(name: "Test", latitude: 37.78, longitude: -122.41)
        context.insert(place)
        let coord = place.coordinate
        XCTAssertEqual(coord.latitude, 37.78, accuracy: 0.001)
        XCTAssertEqual(coord.longitude, -122.41, accuracy: 0.001)
    }

    // MARK: - Qualified Stays

    func testQualifiedStaysFiltersCorrectly() {
        let place = Place(name: "Gym", latitude: 37.78, longitude: -122.41, category: "Gym")
        context.insert(place)
        let now = Date()

        // 5 min visit — below threshold of 10
        let shortVisit = Visit(arrivalDate: now, departureDate: now.addingTimeInterval(5 * 60), place: place)
        // 30 min visit — above threshold
        let longVisit = Visit(arrivalDate: now, departureDate: now.addingTimeInterval(30 * 60), place: place)
        // 10 min visit — exactly at threshold
        let exactVisit = Visit(arrivalDate: now, departureDate: now.addingTimeInterval(10 * 60), place: place)

        place.visits = [shortVisit, longVisit, exactVisit]

        let qualified = place.qualifiedStays(minMinutes: 10)
        XCTAssertEqual(qualified.count, 2)
    }

    func testQualifiedStayCount() {
        let place = Place(name: "Cafe", latitude: 37.78, longitude: -122.41)
        context.insert(place)
        let now = Date()

        place.visits = [
            Visit(arrivalDate: now, departureDate: now.addingTimeInterval(15 * 60), place: place),
            Visit(arrivalDate: now, departureDate: now.addingTimeInterval(3 * 60), place: place),
            Visit(arrivalDate: now, departureDate: now.addingTimeInterval(60 * 60), place: place),
        ]

        XCTAssertEqual(place.qualifiedStayCount(minMinutes: 10), 2)
        XCTAssertEqual(place.qualifiedStayCount(minMinutes: 1), 3)
        XCTAssertEqual(place.qualifiedStayCount(minMinutes: 120), 0)
    }

    func testTotalQualifiedMinutes() {
        let place = Place(name: "Library", latitude: 37.78, longitude: -122.41)
        context.insert(place)
        let now = Date()

        place.visits = [
            Visit(arrivalDate: now, departureDate: now.addingTimeInterval(20 * 60), place: place), // 20 min
            Visit(arrivalDate: now, departureDate: now.addingTimeInterval(5 * 60), place: place),  // 5 min
            Visit(arrivalDate: now, departureDate: now.addingTimeInterval(45 * 60), place: place), // 45 min
        ]

        // min 10: only 20 + 45 = 65
        XCTAssertEqual(place.totalQualifiedMinutes(minMinutes: 10), 65)
    }

    // MARK: - Total Tracked Minutes

    func testTotalTrackedMinutesEmpty() {
        let place = Place(name: "Empty", latitude: 0, longitude: 0)
        context.insert(place)
        XCTAssertEqual(place.totalTrackedMinutes, 0)
    }

    func testTotalTrackedMinutesSumsAll() {
        let place = Place(name: "Office", latitude: 37.78, longitude: -122.41)
        context.insert(place)
        let now = Date()

        place.visits = [
            Visit(arrivalDate: now, departureDate: now.addingTimeInterval(10 * 60), place: place),
            Visit(arrivalDate: now, departureDate: now.addingTimeInterval(20 * 60), place: place),
        ]

        XCTAssertEqual(place.totalTrackedMinutes, 30)
    }

    // MARK: - Emoji

    func testEmojiReturnsCategoryDefault() {
        let place = Place(name: "Cafe", latitude: 37.78, longitude: -122.41, category: "Cafe")
        context.insert(place)
        XCTAssertEqual(place.emoji, PlaceCategorizer.emoji(for: "Cafe"))
    }

    func testEmojiReturnsCustomEmojiWhenSet() {
        let place = Place(name: "My Spot", latitude: 37.78, longitude: -122.41, category: "Cafe")
        context.insert(place)
        place.customEmoji = "\u{1F3E0}" // house
        XCTAssertEqual(place.emoji, "\u{1F3E0}")
    }

    func testEmojiIgnoresEmptyCustomEmoji() {
        let place = Place(name: "My Spot", latitude: 37.78, longitude: -122.41, category: "Cafe")
        context.insert(place)
        place.customEmoji = ""
        XCTAssertEqual(place.emoji, PlaceCategorizer.emoji(for: "Cafe"))
    }

    func testEmojiFallbackForNilCategory() {
        let place = Place(name: "Unknown", latitude: 0, longitude: 0)
        context.insert(place)
        XCTAssertEqual(place.emoji, PlaceCategorizer.emoji(for: nil))
    }

    // MARK: - Prior Visit Count

    func testPriorVisitCountWhenOnlyActiveVisit() {
        let place = Place(name: "Cafe", latitude: 0, longitude: 0)
        context.insert(place)
        let active = Visit(arrivalDate: .now, departureDate: nil, place: place)
        place.visits = [active]
        XCTAssertEqual(place.priorVisitCount, 0)
    }

    func testPriorVisitCountWithMultipleVisits() {
        let place = Place(name: "Cafe", latitude: 0, longitude: 0)
        context.insert(place)
        let visits = (0..<5).map { idx in
            Visit(arrivalDate: Date(timeIntervalSince1970: TimeInterval(idx)), departureDate: nil, place: place)
        }
        place.visits = visits
        XCTAssertEqual(place.priorVisitCount, 4)
    }

    func testPriorVisitCountClampsAtZero() {
        let place = Place(name: "Empty", latitude: 0, longitude: 0)
        context.insert(place)
        place.visits = []
        XCTAssertEqual(place.priorVisitCount, 0)
    }
}
