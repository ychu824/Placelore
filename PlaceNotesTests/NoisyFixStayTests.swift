import XCTest
import SwiftData
import CoreLocation
@testable import PlaceNotes

/// One noisy fix ended the stay the user was in: the Now-at card went, the
/// logbook split the stay in two and gave the second half a new arrival.
@MainActor
final class NoisyFixStayTests: XCTestCase {
    // Kept to the end of the run, not released in tearDown: the manager
    // keeps the store's context, and a test class that released its store
    // under a location manager ended the test process in a later test.
    private var container: ModelContainer!
    private var manager: LocationManager!

    private let placeLatitude = 47.61
    private let placeLongitude = -122.33

    private func fix(northOfThePlace meters: Double, accuracy: CLLocationAccuracy) -> CLLocation {
        CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: placeLatitude + meters / 111_200, longitude: placeLongitude),
            altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: -1, timestamp: Date()
        )
    }

    private func stayAtThePlace() throws -> Visit {
        container = try ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self, RawLocationSample.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let place = Place(name: "Cafe Allegro", latitude: placeLatitude, longitude: placeLongitude)
        context.insert(place)
        let visit = Visit(arrivalDate: Date().addingTimeInterval(-3_600), departureDate: nil, place: place)
        context.insert(visit)
        try context.save()
        manager = LocationManager()
        manager.configure(modelContext: context)
        manager.locationManager(CLLocationManager(), didUpdateLocations: [fix(northOfThePlace: 0, accuracy: 10)])
        return visit
    }

    /// Lets the reads the fixes queued on the main actor run.
    private func settle() async throws {
        try await Task.sleep(nanoseconds: 300_000_000)
    }

    func testANoisyFixLeavesTheStayOpen() async throws {
        let visit = try stayAtThePlace()

        manager.locationManager(CLLocationManager(), didUpdateLocations: [fix(northOfThePlace: 200, accuracy: 300)])
        try await settle()

        XCTAssertNil(visit.departureDate)
    }

    /// A building where no fix is better than 65 m.
    func testNoisyFixesThatKeepLandingOutsideEndTheStay() async throws {
        let visit = try stayAtThePlace()

        for _ in 0..<3 {
            manager.locationManager(CLLocationManager(), didUpdateLocations: [fix(northOfThePlace: 200, accuracy: 300)])
        }
        try await settle()

        XCTAssertNotNil(visit.departureDate)
    }

    func testAGoodFixInsideKeepsTheStayThroughNoisyOnes() async throws {
        let visit = try stayAtThePlace()

        for meters in [200.0, 200, 5, 200] {
            let accuracy: CLLocationAccuracy = meters == 5 ? 10 : 300
            manager.locationManager(CLLocationManager(), didUpdateLocations: [fix(northOfThePlace: meters, accuracy: accuracy)])
        }
        try await settle()

        XCTAssertNil(visit.departureDate)
    }

    /// Noisy fixes from before tracking was stopped do not count against
    /// the next stay.
    func testStoppingForgetsTheNoisyFixes() async throws {
        _ = try stayAtThePlace()
        for _ in 0..<2 {
            manager.locationManager(CLLocationManager(), didUpdateLocations: [fix(northOfThePlace: 200, accuracy: 300)])
        }
        manager.stopMonitoring()
        try await settle()
        let context = container.mainContext
        let place = try XCTUnwrap(context.fetch(FetchDescriptor<Place>()).first)
        let next = Visit(arrivalDate: Date().addingTimeInterval(-600), departureDate: nil, place: place)
        context.insert(next)
        try context.save()

        manager.locationManager(CLLocationManager(), didUpdateLocations: [fix(northOfThePlace: 0, accuracy: 10)])
        manager.locationManager(CLLocationManager(), didUpdateLocations: [fix(northOfThePlace: 200, accuracy: 300)])
        try await settle()

        XCTAssertNil(next.departureDate)
    }

    /// A shop 100 m away, indoors: the first fix there as good as the
    /// dwell's own samples ends the stay at the corner.
    func testAGoodFixJustOutsideEndsTheStay() async throws {
        let visit = try stayAtThePlace()

        manager.locationManager(CLLocationManager(), didUpdateLocations: [fix(northOfThePlace: 100, accuracy: 40)])
        try await settle()

        XCTAssertNotNil(visit.departureDate)
    }

    func testAnAccurateFixAwayEndsTheStay() async throws {
        let visit = try stayAtThePlace()

        manager.locationManager(CLLocationManager(), didUpdateLocations: [fix(northOfThePlace: 200, accuracy: 10)])
        try await settle()

        XCTAssertNotNil(visit.departureDate)
    }
}
