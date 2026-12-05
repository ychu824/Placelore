import XCTest
import SwiftUI
@testable import PlaceNotes

final class PlacesFilterMenuTests: XCTestCase {

    private final class Box {
        var range = MapTimeRange.month
    }

    private func binding(to box: Box) -> Binding<MapTimeRange> {
        Binding(get: { box.range }, set: { box.range = $0 })
    }

    func testTheChosenValueIsTheOneCheckedAndNoOther() {
        let box = Box()
        box.range = .year

        XCTAssertTrue(binding(to: box).isSelected(.year).wrappedValue)
        XCTAssertFalse(binding(to: box).isSelected(.month).wrappedValue)
        XCTAssertFalse(binding(to: box).isSelected(.allTime).wrappedValue)
    }

    func testCheckingAValueChoosesIt() {
        let box = Box()

        binding(to: box).isSelected(.allTime).wrappedValue = true

        XCTAssertEqual(box.range, .allTime)
    }

    /// A tap on the choice already made: the menu sends "off".
    func testUncheckingTheChosenValueLeavesItChosen() {
        let box = Box()
        box.range = .year

        binding(to: box).isSelected(.year).wrappedValue = false

        XCTAssertEqual(box.range, .year)
    }

    func testUncheckingAnotherValueChangesNothing() {
        let box = Box()
        box.range = .year

        binding(to: box).isSelected(.month).wrappedValue = false

        XCTAssertEqual(box.range, .year)
    }
}
