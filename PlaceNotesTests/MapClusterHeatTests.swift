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

    /// Hundreds of places of a few visits each would pulse in every pill:
    /// the pulse is a single place's, wherever it is drawn.
    func testAClusterPulsesOnlyForAPlaceThatPulsesOnItsOwn() {
        let manyQuiet = makeCluster(visitCounts: [6, 6, 6, 6])
        XCTAssertEqual(manyQuiet.summary.intensity, .blazing)
        XCTAssertFalse(HeatMotion.pulses(manyQuiet.summary.hottestPlaceIntensity, reduceMotion: false, isOnScreen: true))

        let withAFavourite = makeCluster(visitCounts: [1, 21])
        XCTAssertTrue(HeatMotion.pulses(withAFavourite.summary.hottestPlaceIntensity, reduceMotion: false, isOnScreen: true))
    }

    /// Drawn in the middle of their places, two clusters could come closer
    /// than a cell and their pills cover each other.
    func testNoTwoPinsAreCloserThanACellOnBothAxes() {
        var state: UInt64 = 7
        func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 33) / Double(1 << 31)
        }
        let rankings = (0..<300).map { index -> PlaceRanking in
            let place = Place(name: "P\(index)", latitude: 37.3 + next() * 0.7, longitude: -122.5 + next() * 0.6)
            context.insert(place)
            return PlaceRanking(place: place, qualifiedStays: 1, totalMinutes: 60)
        }
        let cell = ClusterCell(latitude: 0.05, longitude: 0.08)

        let pins = ClusterItem.annotations(for: rankings, cell: cell).map(\.coordinate)

        XCTAssertGreaterThan(pins.count, 10)
        for first in pins.indices {
            for second in pins.indices where second > first {
                let apart = abs(pins[first].latitude - pins[second].latitude) >= cell.latitude
                    || abs(pins[first].longitude - pins[second].longitude) >= cell.longitude
                XCTAssertTrue(apart, "pins \(first) and \(second) cover each other")
            }
        }
    }

    /// Given most visited first, on the place its pill leads with.
    func testAClusterIsDrawnOnTheFirstOfItsPlaces() {
        let home = makeRanking(name: "Home", visitCount: 9)
        let shop = makeRanking(name: "Shop", visitCount: 1)
        shop.place.latitude = home.place.latitude + 0.01

        let pins = ClusterItem.annotations(for: [home, shop], cell: ClusterCell(latitude: 0.05, longitude: 0.08))

        XCTAssertEqual(pins.count, 1)
        XCTAssertEqual(pins.first?.coordinate.latitude, home.place.latitude)
        XCTAssertEqual(pins.first?.coordinate.longitude, home.place.longitude)
    }

    /// A cluster keeps its places and moves to another of them: kept, the
    /// pin would stay where it was.
    func testAPinThatMovedIsDrawnAgain() {
        let home = makeRanking(name: "Home", visitCount: 9)
        let shop = makeRanking(name: "Shop", visitCount: 1)
        shop.place.latitude = home.place.latitude + 0.01
        let before: [any MapAnnotationItem] = [ClusterItem(coordinate: shop.place.coordinate, rankings: [shop, home])]
        let after: [any MapAnnotationItem] = [ClusterItem(coordinate: home.place.coordinate, rankings: [home, shop])]

        let eastward: [any MapAnnotationItem] = [ClusterItem(
            coordinate: CLLocationCoordinate2D(latitude: home.place.latitude, longitude: home.place.longitude + 0.01),
            rankings: [home, shop]
        )]

        XCTAssertFalse(ClusterItem.drawsTheSame(before, after))
        XCTAssertFalse(ClusterItem.drawsTheSame(eastward, after))
        XCTAssertTrue(ClusterItem.drawsTheSame(after, after))
        XCTAssertFalse(ClusterItem.drawsTheSame(after, []))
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
