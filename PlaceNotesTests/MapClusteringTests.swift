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

    func testGroupsMergeNeighboursEitherSideOfTheAntimeridian() {
        let result = groups([c(-17, 179.995), c(-17, -179.995), c(-17, 170)], radius: 0.05)
        XCTAssertEqual(result, [[0, 1], [2]])
    }

    func testGroupsHoldEveryElementWithinRadiusOfTheAnchor() {
        let result = groups([c(0, 0), c(0.001, 0.001), c(0.002, 0.002), c(5, 5)], radius: 0.01)
        XCTAssertEqual(result, [[0, 1, 2], [3]])
    }

    func testGroupsLookPastAnElementTooFarNorth() {
        let result = groups([c(0, 0), c(5, 0), c(0.001, 0)], radius: 0.01)
        XCTAssertEqual(result, [[0, 2], [1]])
    }

    func testGroupsLeaveOutAnElementExactlyAtTheRadius() {
        let result = groups([c(0, 0), c(0.5, 0), c(0, 0.5)], radius: 0.5)
        XCTAssertEqual(result, [[0], [1], [2]])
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
        let acrossTheGlobe = MapClustering.zoomRegion(for: [c(-80, 0), c(85, 90), c(0, 180), c(0, -90)])
        XCTAssertEqual(acrossTheGlobe.span.latitudeDelta, 180)
        XCTAssertEqual(acrossTheGlobe.span.longitudeDelta, 360)
    }

    func testARegionNeverReachesPastAPole() {
        let sydney = c(-33.87, 151.21)
        let tromso = c(69.65, 18.96)
        let cases: [[CLLocationCoordinate2D]] = [[c(90, 10)], [c(-90, 10)], [c(89.9999, 10)], [sydney, tromso]]
        for coordinates in cases {
            let region = MapClustering.zoomRegion(for: coordinates)
            let north = region.center.latitude + region.span.latitudeDelta / 2
            let south = region.center.latitude - region.span.latitudeDelta / 2
            XCTAssertLessThanOrEqual(north, 90, "\(coordinates)")
            XCTAssertGreaterThanOrEqual(south, -90, "\(coordinates)")
            XCTAssertTrue(region.span.longitudeDelta > 0 && region.span.longitudeDelta <= 360, "\(coordinates)")
            for coordinate in coordinates {
                XCTAssertTrue((south...north).contains(coordinate.latitude), "\(coordinates)")
            }
        }
    }

    func testARegionGoesTheShortWayAcrossTheAntimeridian() {
        let tokyo = c(35.68, 139.69)
        let sanFrancisco = c(37.77, -122.42)

        let region = MapClustering.zoomRegion(for: [tokyo, sanFrancisco])

        // 97.89 degrees over the Pacific, not 262.11 over Europe.
        XCTAssertEqual(region.center.longitude, -171.365, accuracy: 1e-9)
        XCTAssertEqual(region.span.longitudeDelta, 97.89 * 1.4, accuracy: 1e-9)
    }

    func testARegionIsNoCloserThanTheSpanAskedFor() {
        let region = MapClustering.region(holding: [c(0, 10)], minimumSpanMeters: 550)
        XCTAssertEqual(region.span.latitudeDelta, 550.0 / 111_320.0, accuracy: 1e-9)
    }

    // MARK: overviewRegion

    func testThereIsNoOverviewOfNoPlaces() {
        XCTAssertNil(MapClustering.overviewRegion(for: []))
    }

    func testTheOverviewHoldsThePlacesAroundTheFirst() throws {
        let sanFrancisco = c(37.77, -122.42)
        let oakland = c(37.80, -122.27)
        let tokyo = c(35.68, 139.69)

        let overview = try XCTUnwrap(MapClustering.overviewRegion(for: [sanFrancisco, tokyo, oakland]))

        XCTAssertEqual(overview.center.latitude, 37.785, accuracy: 1e-9)
        XCTAssertEqual(overview.center.longitude, -122.345, accuracy: 1e-9)
        XCTAssertEqual(overview.span.latitudeDelta, 0.03 * 1.4, accuracy: 1e-9)
        XCTAssertEqual(overview.span.longitudeDelta, 0.15 * 1.4, accuracy: 1e-9)
    }

    func testAPlaceFarFromTheFirstDoesNotWidenTheOverview() throws {
        let sanFrancisco = c(37.77, -122.42)
        let losAngeles = c(34.05, -118.24)

        let overview = try XCTUnwrap(MapClustering.overviewRegion(for: [sanFrancisco, losAngeles]))
        let alone = try XCTUnwrap(MapClustering.overviewRegion(for: [sanFrancisco]))

        XCTAssertEqual(overview.center.latitude, alone.center.latitude, accuracy: 1e-9)
        XCTAssertEqual(overview.span.latitudeDelta, alone.span.latitudeDelta, accuracy: 1e-9)
    }

    func testTheOverviewOfOnePlaceShowsItsNeighbourhood() throws {
        let overview = try XCTUnwrap(MapClustering.overviewRegion(for: [c(37.77, -122.42)]))

        XCTAssertEqual(overview.center.latitude, 37.77, accuracy: 1e-9)
        XCTAssertEqual(overview.center.longitude, -122.42, accuracy: 1e-9)
        XCTAssertEqual(overview.span.latitudeDelta, 2_000.0 / 111_320.0, accuracy: 1e-9)
    }

    // MARK: centroid

    func testTheCentroidIsTheMeanPosition() throws {
        let centroid = try XCTUnwrap(MapClustering.centroid(of: [c(10, 20), c(20, 40), c(30, 30)]))
        XCTAssertEqual(centroid.latitude, 20, accuracy: 1e-9)
        XCTAssertEqual(centroid.longitude, 30, accuracy: 1e-9)
        XCTAssertNil(MapClustering.centroid(of: []))
    }

    func testTheCentroidOfPlacesEitherSideOfTheAntimeridianLiesBetweenThem() throws {
        let centroid = try XCTUnwrap(MapClustering.centroid(of: [c(-17, 179.9), c(-17, -179.7)]))
        XCTAssertEqual(centroid.longitude, -179.9, accuracy: 1e-9)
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

    // MARK: drawn

    private let blocks = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 37.77, longitude: -122.42),
        span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.01)
    )

    private func drawn(_ coords: [CLLocationCoordinate2D], around region: MKCoordinateRegion) -> [Int] {
        MapClustering.drawn(Array(coords.indices), around: region) { coords[$0] }
    }

    /// Which of a few is drawn when there is room for one of them: places
    /// in the middle of the view take the rest of it.
    private func drawn(of candidates: [CLLocationCoordinate2D], around region: MKCoordinateRegion) -> [Int] {
        let crowd = Array(repeating: region.center, count: MapClustering.drawnLimit - 1)
        return drawn(candidates + crowd, around: region).filter { $0 < candidates.count }
    }

    func testAsManyAsTheMapTakesAreAllDrawnHoweverFarAway() {
        let tokyo = c(35.68, 139.76)
        let coords = Array(repeating: blocks.center, count: MapClustering.drawnLimit - 1) + [tokyo]

        XCTAssertEqual(drawn(coords, around: blocks), Array(coords.indices))
    }

    func testWhileAPlaceIsInSightTheCameraStays() {
        let view = region(latDelta: 0.2, lonDelta: 0.2, center: c(37.77, -122.42))

        XCTAssertNil(MapClustering.regionBringingIntoSight([c(35.68, 139.69), c(37.80, -122.40)], from: view))
        XCTAssertNil(MapClustering.regionBringingIntoSight([], from: view), "no place to go to")
    }

    func testTheCameraGoesToThePlacesNearestTheView() throws {
        let view = region(latDelta: 0.02, lonDelta: 0.02, center: c(37.77, -122.42))
        let tokyo = c(35.68, 139.69)
        let oakland = c(37.80, -122.27)

        let moved = try XCTUnwrap(MapClustering.regionBringingIntoSight([tokyo, oakland], from: view))

        XCTAssertTrue(MapClustering.isAnyVisible([oakland], in: moved))
        XCTAssertFalse(MapClustering.isAnyVisible([tokyo], in: moved))
    }

    func testTheNearestPlaceIsMeasuredAcrossTheAntimeridian() throws {
        let view = region(latDelta: 0.02, lonDelta: 0.02, center: c(-17.0, 179.9))
        let farWest = c(-17.0, 170.0)
        let justAcross = c(-17.0, -179.8)

        let moved = try XCTUnwrap(MapClustering.regionBringingIntoSight([farWest, justAcross], from: view))

        XCTAssertTrue(MapClustering.isAnyVisible([justAcross], in: moved))
        XCTAssertFalse(MapClustering.isAnyVisible([farWest], in: moved))
    }

    func testAPlaceInsideTheViewIsInSight() {
        let view = region(latDelta: 0.2, lonDelta: 0.2, center: c(37.77, -122.42))

        XCTAssertTrue(MapClustering.isAnyVisible([c(35.68, 139.69), c(37.80, -122.40)], in: view))
        XCTAssertTrue(MapClustering.isAnyVisible([c(37.86, -122.33)], in: view), "near a corner")
    }

    func testPlacesOutsideTheViewAreNotInSight() {
        let view = region(latDelta: 0.2, lonDelta: 0.2, center: c(37.77, -122.42))

        XCTAssertFalse(MapClustering.isAnyVisible([c(35.68, 139.69)], in: view))
        XCTAssertFalse(MapClustering.isAnyVisible([c(37.77, -122.30)], in: view), "east of it, at its latitude")
        XCTAssertFalse(MapClustering.isAnyVisible([c(37.90, -122.42)], in: view), "north of it, at its longitude")
        XCTAssertFalse(MapClustering.isAnyVisible([], in: view))
    }

    func testAViewAtTheAntimeridianSeesWhatLiesJustAcrossIt() {
        let view = region(latDelta: 1, lonDelta: 2, center: c(0, 179.5))

        XCTAssertTrue(MapClustering.isAnyVisible([c(0.2, -179.8)], in: view))
        XCTAssertFalse(MapClustering.isAnyVisible([c(0.2, -178)], in: view))
    }

    func testPastThatTheNearestToTheViewAreDrawnInTheirOrder() {
        let tokyo = c(35.68, 139.76)
        let oakland = c(37.80, -122.27)
        let onScreen = c(37.775, -122.418)
        let aViewAway = c(37.785, -122.428)
        let crowd = Array(repeating: blocks.center, count: MapClustering.drawnLimit - 2)

        let kept = drawn([tokyo, onScreen] + crowd + [oakland, aViewAway], around: blocks)

        XCTAssertEqual(kept, Array(1..<MapClustering.drawnLimit) + [MapClustering.drawnLimit + 1])
    }

    func testNoMoreThanTheMapTakesAreDrawnAndOfEquallyNearOnesTheFirst() {
        let crowd = Array(repeating: blocks.center, count: MapClustering.drawnLimit * 3)

        XCTAssertEqual(drawn(crowd, around: blocks), Array(0..<MapClustering.drawnLimit))
    }

    /// The screen is taller than it is wide: what is six tenths of it to
    /// the north is nearer than what is eight tenths of it to the east,
    /// though that is fewer degrees away.
    func testNearIsCountedInViewsAndNotInDegrees() {
        let center = blocks.center
        let north = c(center.latitude + 0.6 * blocks.span.latitudeDelta, center.longitude)
        let east = c(center.latitude, center.longitude + 0.8 * blocks.span.longitudeDelta)
        let lessEast = c(center.latitude, center.longitude + 0.5 * blocks.span.longitudeDelta)

        XCTAssertEqual(drawn(of: [east, north], around: blocks), [1])
        XCTAssertEqual(drawn(of: [lessEast, north], around: blocks), [0])
    }

    /// A corner of the view is no nearer than the edge it lies on.
    /// The corner is the nearer by its larger axis, and the farther by
    /// its smaller one, by the two added up and as the crow flies.
    func testNearIsTheLargerOfTheTwoAxes() {
        let center = blocks.center
        let corner = c(center.latitude + 0.6 * blocks.span.latitudeDelta, center.longitude + 0.6 * blocks.span.longitudeDelta)
        let side = c(center.latitude + 0.7 * blocks.span.latitudeDelta, center.longitude)

        XCTAssertEqual(drawn(of: [corner, side], around: blocks), [0])
    }

    func testAViewAtTheAntimeridianDrawsWhatLiesJustAcrossIt() {
        let dateLine = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 179.99),
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
        )

        XCTAssertEqual(drawn(of: [c(0, 179.0), c(0, -179.99)], around: dateLine), [1])
    }

    func testAViewWithNoSizeDrawsNoMoreEitherAndWhatIsInItsMiddle() {
        let point = MKCoordinateRegion(center: blocks.center, span: MKCoordinateSpan(latitudeDelta: 0, longitudeDelta: 0))
        let coords = (0..<MapClustering.drawnLimit * 2).map { c(37.0 + Double($0) * 0.01, -122.0) } + [blocks.center]

        let kept = drawn(coords, around: point)

        XCTAssertEqual(kept.count, MapClustering.drawnLimit)
        XCTAssertEqual(kept.last, coords.count - 1)
    }
}
