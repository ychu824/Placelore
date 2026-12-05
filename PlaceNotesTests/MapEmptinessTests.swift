import XCTest
@testable import PlaceNotes

final class MapEmptinessTests: XCTestCase {

    private let park = PlaceFilters(category: "Park")

    private func reason(
        placesOnMap: Int = 0,
        ofAnyTime hasPlacesOfAnyTime: Bool,
        filters: PlaceFilters = PlaceFilters(),
        range: MapTimeRange
    ) -> MapEmptiness? {
        MapEmptiness.reason(
            placesOnMap: placesOnMap,
            hasPlacesOfAnyTime: hasPlacesOfAnyTime,
            filters: filters,
            range: range
        )
    }

    func testAMapWithAPlaceHasNothingToExplain() {
        for range in MapTimeRange.allCases {
            XCTAssertNil(reason(placesOnMap: 1, ofAnyTime: true, range: range), "\(range)")
            XCTAssertNil(reason(placesOnMap: 1, ofAnyTime: true, filters: park, range: range), "\(range)")
        }
    }

    func testAnEmptyRangeWithOlderPlacesIsNamed() {
        XCTAssertEqual(reason(ofAnyTime: true, range: .month), .noneInMonth)
        XCTAssertEqual(reason(ofAnyTime: true, range: .year), .noneInYear)
    }

    /// "None in the past 30 days" says there are older ones, and its
    /// button would lead to a second empty map.
    func testWithNoPlaceOfAnyTimeNoRangeIsNamed() {
        for range in MapTimeRange.allCases {
            XCTAssertEqual(reason(ofAnyTime: false, range: range), .noPlaces, "\(range)")
        }
    }

    /// The list beside the map shows them: "no place matches" would be
    /// false, and clearing the filters is not what brings them.
    func testFiltersThatOlderPlacesMatchNameTheRange() {
        XCTAssertEqual(reason(ofAnyTime: true, filters: park, range: .month), .noMatchInMonth)
        XCTAssertEqual(reason(ofAnyTime: true, filters: PlaceFilters(city: "Tokyo"), range: .month), .noMatchInMonth)
        XCTAssertEqual(reason(ofAnyTime: true, filters: PlaceFilters(state: "WA"), range: .year), .noMatchInYear)
    }

    func testFiltersThatNoPlaceOfAnyTimeMatchesAreNamed() {
        for range in MapTimeRange.allCases {
            XCTAssertEqual(reason(ofAnyTime: false, filters: park, range: range), .noMatch, "\(range)")
        }
        XCTAssertEqual(reason(ofAnyTime: false, filters: PlaceFilters(city: "Seattle"), range: .month), .noMatch)
        XCTAssertEqual(reason(ofAnyTime: false, filters: PlaceFilters(state: "WA"), range: .month), .noMatch)
    }

    /// All time is the longest look there is: nothing said of any time
    /// widens it.
    func testOnAllTimeNoRangeIsNamedWhateverIsSaidOfAnyTime() {
        XCTAssertEqual(reason(ofAnyTime: true, range: .allTime), .noPlaces)
        XCTAssertEqual(reason(ofAnyTime: true, filters: park, range: .allTime), .noMatch)
    }

    func testEachReasonOffersWhatFillsTheMap() {
        XCTAssertEqual(
            MapEmptiness.allCases,
            [.noMatch, .noMatchInMonth, .noMatchInYear, .noneInMonth, .noneInYear, .noPlaces]
        )
        XCTAssertEqual(
            MapEmptiness.allCases.map(\.remedy),
            [.clearFilters, .showAllTime, .showAllTime, .showAllTime, .showAllTime, nil]
        )
    }

    func testEachReasonHasItsOwnWords() {
        XCTAssertEqual(MapEmptiness.allCases.map(\.title.key), [
            "No Matching Places",
            "No Matching Places in the Past 30 Days",
            "No Matching Places in the Past Year",
            "No Places in the Past 30 Days",
            "No Places in the Past Year",
            "No Places Yet",
        ])
        XCTAssertEqual(MapEmptiness.allCases.map { $0.detail?.key }, [
            "No place matches the filters that are on.",
            nil,
            nil,
            nil,
            nil,
            "Places you stay at or take a photo at are shown here.",
        ])
    }

    func testTheButtonsHaveTheirWords() {
        XCTAssertEqual(MapEmptiness.Remedy.clearFilters.title.key, "Clear filters")
        XCTAssertEqual(MapEmptiness.Remedy.showAllTime.title.key, "Show all time")
    }

    /// As the list's own "no match" and the filter menu do.
    func testAReasonOfTheFiltersCarriesTheirSymbol() {
        let filters = "line.3.horizontal.decrease.circle"
        let noPin = "mappin.slash"
        XCTAssertEqual(MapEmptiness.allCases.map(\.symbolName), [filters, filters, filters, noPin, noPin, noPin])
    }

    func testVoiceOverIsToldTheTitleAndTheDetail() {
        XCTAssertEqual(
            MapEmptiness.noMatch.announcement,
            "No Matching Places, No place matches the filters that are on."
        )
        XCTAssertEqual(MapEmptiness.noneInMonth.announcement, "No Places in the Past 30 Days")
    }
}
