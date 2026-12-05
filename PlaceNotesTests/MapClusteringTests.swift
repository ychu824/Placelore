import XCTest
import MapKit
@testable import PlaceNotes

final class MapClusteringTests: XCTestCase {

    private func c(_ lat: Double, _ lon: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    private func groups(_ coords: [CLLocationCoordinate2D], radius: Double) -> [[Int]] {
        MapClustering.groups(of: Array(coords.indices), radius: radius) { coords[$0] }
    }

    private func region(latDelta: Double, lonDelta: Double, center: CLLocationCoordinate2D? = nil) -> MKCoordinateRegion {
        MKCoordinateRegion(
            center: center ?? c(37.775, -122.44),
            span: MKCoordinateSpan(latitudeDelta: latDelta, longitudeDelta: lonDelta)
        )
    }

    // MARK: groups

    func testGroupsMergeElementsWithinRadiusOfTheAnchor() {
        let result = groups([c(37.0, -122.0), c(37.004, -122.004), c(37.5, -122.5)], radius: 0.01)
        XCTAssertEqual(result, [[0, 1], [2]])
    }

    func testGroupsCompareAgainstTheAnchorOnly() {
        // 2 is within the radius of 1 but not of the anchor 0.
        let result = groups([c(0, 0), c(0.008, 0), c(0.016, 0)], radius: 0.01)
        XCTAssertEqual(result, [[0, 1], [2]])
    }

    func testGroupsRequireBothAxesWithinRadius() {
        let result = groups([c(0, 0), c(0.001, 0.5)], radius: 0.01)
        XCTAssertEqual(result, [[0], [1]])
    }

    func testGroupsOfNothingIsEmpty() {
        XCTAssertTrue(groups([], radius: 0.01).isEmpty)
    }

    // MARK: zoomRegion

    func testZoomRegionFitsMembersWithPadding() {
        let target = MapClustering.zoomRegion(for: [c(37.770, -122.450), c(37.780, -122.430)])
        XCTAssertEqual(target.center.latitude, 37.775, accuracy: 1e-9)
        XCTAssertEqual(target.center.longitude, -122.440, accuracy: 1e-9)
        XCTAssertEqual(target.span.latitudeDelta, 0.014, accuracy: 1e-9)
        XCTAssertEqual(target.span.longitudeDelta, 0.028, accuracy: 1e-9)
    }

    func testZoomRegionNeverCloserThanMinimumSpan() {
        let target = MapClustering.zoomRegion(for: [c(37.775, -122.44), c(37.775, -122.44)])
        let metersPerDegree = 111_320.0
        XCTAssertEqual(target.span.latitudeDelta, 300.0 / metersPerDegree, accuracy: 1e-9)
        XCTAssertEqual(
            target.span.longitudeDelta,
            300.0 / (metersPerDegree * cos(37.775 * .pi / 180)),
            accuracy: 1e-9
        )
    }

    func testZoomRegionSpanStaysValid() {
        let target = MapClustering.zoomRegion(for: [c(-80, -170), c(85, 175)])
        XCTAssertLessThanOrEqual(target.span.latitudeDelta, 180)
        XCTAssertLessThanOrEqual(target.span.longitudeDelta, 360)
    }

    func testZoomRegionStaysUsableAtThePoles() {
        for latitude in [90.0, -90.0, 89.9999, -89.9999] {
            let span = MapClustering.zoomRegion(for: [c(latitude, 10)]).span
            XCTAssertTrue(span.latitudeDelta.isFinite && span.longitudeDelta.isFinite, "\(latitude)")
            XCTAssertGreaterThan(span.latitudeDelta, 0, "\(latitude)")
            XCTAssertLessThanOrEqual(span.latitudeDelta, 180, "\(latitude)")
            XCTAssertGreaterThan(span.longitudeDelta, 0, "\(latitude)")
            XCTAssertLessThanOrEqual(span.longitudeDelta, 360, "\(latitude)")
        }
    }

    // MARK: overviewRegion

    func testThereIsNoOverviewOfNoPlaces() {
        XCTAssertNil(MapClustering.overviewRegion(for: []))
    }

    func testTheOverviewHoldsEveryPlaceWithPadding() throws {
        let sanFrancisco = c(37.77, -122.42)
        let losAngeles = c(34.05, -118.24)

        let overview = try XCTUnwrap(MapClustering.overviewRegion(for: [sanFrancisco, losAngeles]))

        XCTAssertEqual(overview.center.latitude, 35.91, accuracy: 1e-9)
        XCTAssertEqual(overview.center.longitude, -120.33, accuracy: 1e-9)
        XCTAssertEqual(overview.span.latitudeDelta, 3.72 * 1.4, accuracy: 1e-9)
        XCTAssertEqual(overview.span.longitudeDelta, 4.18 * 1.4, accuracy: 1e-9)
    }

    func testTheOverviewOfOnePlaceShowsItsNeighbourhood() throws {
        let overview = try XCTUnwrap(MapClustering.overviewRegion(for: [c(37.77, -122.42)]))

        XCTAssertEqual(overview.center.latitude, 37.77, accuracy: 1e-9)
        XCTAssertEqual(overview.center.longitude, -122.42, accuracy: 1e-9)
        XCTAssertEqual(overview.span.latitudeDelta, 2_000.0 / 111_320.0, accuracy: 1e-9)
    }

    func testTheOverviewGoesTheShortWayAcrossTheAntimeridian() throws {
        let tokyo = c(35.68, 139.69)
        let sanFrancisco = c(37.77, -122.42)

        let overview = try XCTUnwrap(MapClustering.overviewRegion(for: [tokyo, sanFrancisco]))

        // 97.89 degrees over the Pacific, not 262.11 over Europe.
        XCTAssertEqual(overview.center.longitude, -171.365, accuracy: 1e-9)
        XCTAssertEqual(overview.span.longitudeDelta, 97.89 * 1.4, accuracy: 1e-9)
    }

    // MARK: unique

    func testUniqueKeepsTheFirstOfEachKeyInOrder() {
        XCTAssertEqual(MapClustering.unique([3, 1, 3, 2, 1]) { $0 }, [3, 1, 2])
    }

    // MARK: canSeparate / hasReached

    func testCanSeparateMembersFurtherApartThanTheClusterRadius() {
        let coords = [c(37.770, -122.450), c(37.780, -122.430)]
        XCTAssertTrue(MapClustering.canSeparate(coords, in: MapClustering.zoomRegion(for: coords)))
    }

    func testCannotSeparateMembersSharingASpot() {
        let coords = [c(37.775, -122.44), c(37.775, -122.44)]
        XCTAssertFalse(MapClustering.canSeparate(coords, in: MapClustering.zoomRegion(for: coords)))
    }

    func testHasReachedWhenEitherAxisIsAtTheTarget() {
        let target = region(latDelta: 0.014, lonDelta: 0.028)
        XCTAssertTrue(MapClustering.hasReached(target, visible: target))
        // The map widens one axis to fit its own aspect ratio.
        XCTAssertTrue(MapClustering.hasReached(target, visible: region(latDelta: 0.06, lonDelta: 0.028)))
        XCTAssertTrue(MapClustering.hasReached(target, visible: region(latDelta: 0.005, lonDelta: 0.005)))
        XCTAssertFalse(MapClustering.hasReached(target, visible: region(latDelta: 0.5, lonDelta: 0.5)))
    }

    // MARK: tapAction

    func testTapZoomsToTheMembers() {
        let coords = [c(37.770, -122.450), c(37.780, -122.430)]
        guard case .zoom(let target) = MapClustering.tapAction(for: coords, visible: region(latDelta: 0.5, lonDelta: 0.5)) else {
            return XCTFail("expected a zoom")
        }
        XCTAssertEqual(target.span.latitudeDelta, 0.014, accuracy: 1e-9)
    }

    func testTapZoomsWithoutAVisibleRegion() {
        let coords = [c(37.770, -122.450), c(37.780, -122.430)]
        guard case .zoom = MapClustering.tapAction(for: coords, visible: nil) else {
            return XCTFail("expected a zoom")
        }
    }

    func testTapListsMembersSharingASpot() {
        let coords = [c(37.775, -122.44), c(37.775, -122.44)]
        guard case .list = MapClustering.tapAction(for: coords, visible: region(latDelta: 0.5, lonDelta: 0.5)) else {
            return XCTFail("expected the list")
        }
    }

    func testTapListsWhenCameraAlreadyReachedTarget() {
        // About 40 m apart: separable on paper, but the first zoom did not split them.
        let coords = [c(37.77500, -122.44), c(37.77536, -122.44)]
        let target = MapClustering.zoomRegion(for: coords)
        let afterFirstZoom = region(latDelta: target.span.latitudeDelta * 2, lonDelta: target.span.longitudeDelta)
        guard case .list = MapClustering.tapAction(for: coords, visible: afterFirstZoom) else {
            return XCTFail("expected the list")
        }
    }
}
