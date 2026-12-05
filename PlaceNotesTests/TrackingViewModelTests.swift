import Combine
import XCTest
@testable import PlaceNotes

@MainActor
final class TrackingViewModelTests: XCTestCase {

    func testALocationDenialReachesTheViewModelsObservers() {
        let manager = TrackingManager(locationManager: LocationManager())
        let viewModel = TrackingViewModel(trackingManager: manager)
        var changes = 0
        let observation = viewModel.objectWillChange.sink { changes += 1 }
        defer { observation.cancel() }

        manager.isPermissionDenied = true

        XCTAssertTrue(viewModel.isLocationDenied)
        XCTAssertGreaterThan(changes, 0, "a view that observes the view model has to hear about it")
    }

    func testDismissingTheDenialClearsItAtTheSource() {
        let manager = TrackingManager(locationManager: LocationManager())
        let viewModel = TrackingViewModel(trackingManager: manager)
        manager.isPermissionDenied = true

        viewModel.dismissLocationDenied()

        XCTAssertFalse(manager.isPermissionDenied)
        XCTAssertFalse(viewModel.isLocationDenied)
    }
}
