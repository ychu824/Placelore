import XCTest
import SwiftData
import CoreLocation
@testable import PlaceNotes

@MainActor
final class MapClusterHeatTests: XCTestCase {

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

    private func makeRanking(name: String, visitCount: Int) -> PlaceRanking {
        let place = Place(name: name, latitude: 47.6, longitude: -122.1)
        context.insert(place)
        let now = Date()
        for index in 0..<visitCount {
            let arrival = now.addingTimeInterval(Double(-index - 1) * 86400)
            let visit = Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(3600), place: place)
            place.visits.append(visit)
        }
        return PlaceRanking(place: place, qualifiedStays: visitCount, totalMinutes: visitCount * 60)
    }

    func testASummaryCarriesWhatThePillDraws() {
        let quiet = makeRanking(name: "Quiet", visitCount: 2)
        let busiest = makeRanking(name: "Busiest", visitCount: 9)
        let busy = makeRanking(name: "Busy", visitCount: 5)
        quiet.place.customEmoji = "🌙"
        busiest.place.customEmoji = "🔥"
        busy.place.customEmoji = "⭐️"
        let cluster = ClusterItem(
            coordinate: CLLocationCoordinate2D(latitude: 47.6, longitude: -122.1),
            rankings: [quiet, busiest, busy]
        )

        let summary = cluster.summary

        XCTAssertEqual(summary.placeCount, 3)
        XCTAssertEqual(summary.totalVisits, 16)
        XCTAssertEqual(summary.leadingEmojis, "🔥⭐️")
        XCTAssertEqual(summary.intensity, FlameIntensity(visitCount: 16))
    }

    /// Each place's emoji is its index, so a test can say which ones lead.
    private func makeCluster(visitCounts: [Int]) -> ClusterItem {
        ClusterItem(
            coordinate: CLLocationCoordinate2D(latitude: 47.6, longitude: -122.1),
            rankings: visitCounts.enumerated().map { index, count in
                let ranking = makeRanking(name: "Place \(index)", visitCount: count)
                ranking.place.customEmoji = String(index)
                return ranking
            }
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
        XCTAssertEqual(cluster.summary.intensity, .blazing)
    }

    func testClusterTotalVisitsSumsItsMembers() {
        XCTAssertEqual(makeCluster(visitCounts: [1, 21, 2, 6]).summary.totalVisits, 30)
    }

    func testClusterHeatFollowsItsTotalVisits() {
        // Four 4-visit places: the pill reads 16, so it is as hot as a single 16.
        let cluster = makeCluster(visitCounts: [4, 4, 4, 4])
        XCTAssertEqual(cluster.summary.totalVisits, 16)
        XCTAssertEqual(cluster.summary.intensity, .hot)
    }

    func testClusterIsNeverCoolerThanItsHottestPlace() {
        XCTAssertEqual(makeCluster(visitCounts: [21, 0]).summary.intensity, .blazing)
        XCTAssertEqual(makeCluster(visitCounts: [0, 12]).summary.intensity, .hot)
    }

    func testClusterWithNoVisitsHasNoHeat() {
        let cluster = makeCluster(visitCounts: [0, 0])
        XCTAssertEqual(cluster.summary.totalVisits, 0)
        XCTAssertEqual(cluster.summary.intensity, FlameIntensity.none)
    }

    func testThePillLeadsWithItsTwoMostVisitedPlaces() {
        let cluster = makeCluster(visitCounts: [1, 21, 2, 6])
        XCTAssertEqual(cluster.summary.leadingEmojis, "13")
    }

    func testTheListOfAClusterIsInTheOrderThePillLeadsWith() {
        let cluster = makeCluster(visitCounts: [1, 21, 2, 6])
        XCTAssertEqual(cluster.rankings.mostVisitedFirst.map(\.place.emoji), ["1", "3", "2", "0"])
    }

    func testLeadingPlacesKeepTheirOrderOnTies() {
        let cluster = makeCluster(visitCounts: [3, 3, 3])
        XCTAssertEqual(cluster.summary.leadingEmojis, "01")
    }

    func testClusterOfWarmAndHotPlacesIsHot() {
        let cluster = makeCluster(visitCounts: [5, 12])
        XCTAssertEqual(cluster.summary.intensity, .hot)
    }
}
