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

    func testClusterHeatDoesNotExceedHottestMember() {
        // Four 4-visit places sum to 16, but zooming in would reveal no heat at
        // all — the cluster must not promise more than its members show.
        let cluster = makeCluster(visitCounts: [4, 4, 4, 4])
        XCTAssertEqual(cluster.flameIntensity, FlameIntensity.none)
    }

    func testClusterOfWarmAndHotPlacesIsHot() {
        let cluster = makeCluster(visitCounts: [5, 12])
        XCTAssertEqual(cluster.flameIntensity, .hot)
    }
}
