import XCTest
@testable import PlaceNotes

final class HeatPaletteTests: XCTestCase {

    func testEachHeatLevelHasItsOwnColours() {
        XCTAssertNil(FlameIntensity.none.palette)
        XCTAssertEqual(FlameIntensity.warm.palette, HeatPalette(edge: .heatWarm, fill: .heatWarmFill, text: .heatWarmText))
        XCTAssertEqual(FlameIntensity.hot.palette, HeatPalette(edge: .heatHot, fill: .heatHotFill, text: .heatHotText))
        XCTAssertEqual(FlameIntensity.blazing.palette, HeatPalette(edge: .heatBlazing, fill: .heatBlazingFill, text: .heatBlazingText))
    }

    func testPulseOnlyForBlazingWithoutReduceMotion() {
        XCTAssertTrue(HeatMotion.pulses(.blazing, reduceMotion: false, isOnScreen: true))
        XCTAssertFalse(HeatMotion.pulses(.blazing, reduceMotion: true, isOnScreen: true))
        XCTAssertFalse(HeatMotion.pulses(.hot, reduceMotion: false, isOnScreen: true))
        XCTAssertFalse(HeatMotion.pulses(.none, reduceMotion: false, isOnScreen: true))
    }

    func testAPillBehindAnotherTabDoesNotPulse() {
        XCTAssertFalse(HeatMotion.pulses(.blazing, reduceMotion: false, isOnScreen: false))
    }
}
