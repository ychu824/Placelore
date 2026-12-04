import XCTest
import CoreLocation
@testable import PlaceNotes

final class MapClusterHeatTests: XCTestCase {

    private func makeRanking(name: String, visitCount: Int) -> PlaceRanking {
        let place = Place(name: name, latitude: 47.6, longitude: -122.1)
        let now = Date()
        for index in 0..<visitCount {
            let arrival = now.addingTimeInterval(Double(-index - 1) * 86400)
            let visit = Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(3600), place: place)
            place.visits.append(visit)
        }
        return PlaceRanking(place: place, qualifiedStays: visitCount, totalMinutes: visitCount * 60)
    }

    private func makeCluster(visitCounts: [Int]) -> ClusterItem {
        ClusterItem(
            coordinate: CLLocationCoordinate2D(latitude: 47.6, longitude: -122.1),
            rankings: visitCounts.enumerated().map { makeRanking(name: "Place \($0.offset)", visitCount: $0.element) }
        )
    }

    func testFlameIntensityOrdersFromColdToBlazing() {
        XCTAssertLessThan(FlameIntensity.none, .warm)
        XCTAssertLessThan(FlameIntensity.warm, .hot)
        XCTAssertLessThan(FlameIntensity.hot, .blazing)
    }

    func testPlaceHeatFollowsTotalVisits() {
        XCTAssertEqual(makeRanking(name: "Home", visitCount: 21).mapFlameIntensity, .blazing)
        XCTAssertEqual(makeRanking(name: "Cafe", visitCount: 6).mapFlameIntensity, .warm)
        XCTAssertEqual(makeRanking(name: "Once", visitCount: 1).mapFlameIntensity, FlameIntensity.none)
    }

    /// Issue #158: a blazing place lost its heat as soon as zooming out merged
    /// it into a cluster.
    func testClusterKeepsHeatOfItsHottestPlace() {
        let cluster = makeCluster(visitCounts: [1, 21, 2, 6])
        XCTAssertEqual(cluster.flameIntensity, .blazing)
    }

    func testClusterTotalVisitsSumsItsMembers() {
        XCTAssertEqual(makeCluster(visitCounts: [1, 21, 2, 6]).totalVisits, 30)
    }

    func testClusterHeatFollowsItsTotalVisits() {
        // Four 4-visit places: the pill reads 16, so it is as hot as a single 16.
        let cluster = makeCluster(visitCounts: [4, 4, 4, 4])
        XCTAssertEqual(cluster.totalVisits, 16)
        XCTAssertEqual(cluster.flameIntensity, .hot)
    }

    func testClusterIsNeverCoolerThanItsHottestPlace() {
        XCTAssertEqual(makeCluster(visitCounts: [21, 0]).flameIntensity, .blazing)
        XCTAssertEqual(makeCluster(visitCounts: [0, 12]).flameIntensity, .hot)
    }

    func testClusterWithNoVisitsHasNoHeat() {
        let cluster = makeCluster(visitCounts: [0, 0])
        XCTAssertEqual(cluster.totalVisits, 0)
        XCTAssertEqual(cluster.flameIntensity, FlameIntensity.none)
    }

    func testLeadingRankingsAreTheTwoMostVisited() {
        let cluster = makeCluster(visitCounts: [1, 21, 2, 6])
        XCTAssertEqual(cluster.leadingRankings.map(\.place.name), ["Place 1", "Place 3"])
    }

    func testLeadingRankingsKeepRankingOrderOnTies() {
        let cluster = makeCluster(visitCounts: [3, 3, 3])
        XCTAssertEqual(cluster.leadingRankings.map(\.place.name), ["Place 0", "Place 1"])
    }

    func testClusterOfWarmAndHotPlacesIsHot() {
        let cluster = makeCluster(visitCounts: [5, 12])
        XCTAssertEqual(cluster.flameIntensity, .hot)
    }
}
