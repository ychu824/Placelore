import XCTest
import SwiftUI
@testable import PlaceNotes

final class ThemeNumeralTests: XCTestCase {

    func testBundledFontsAreRegistered() {
        let family = UIFont.fontNames(forFamilyName: "Space Grotesk")
        XCTAssertNotNil(UIFont(name: "SpaceGrotesk-Medium", size: 17), "registered: \(family)")
        XCTAssertNotNil(UIFont(name: "SpaceGrotesk-Bold", size: 17), "registered: \(family)")
    }

    func testNumeralUsesTheBundledFontWhenAvailable() {
        XCTAssertEqual(
            ThemeNumeral.font(.title3, weight: .bold) { _ in true },
            Font.custom("SpaceGrotesk-Bold", size: 20, relativeTo: .title3)
        )
        XCTAssertEqual(
            ThemeNumeral.font(.caption, weight: .medium) { _ in true },
            Font.custom("SpaceGrotesk-Medium", size: 12, relativeTo: .caption)
        )
    }

    func testNumeralFallsBackWhenFontIsUnavailable() {
        XCTAssertEqual(
            ThemeNumeral.font(.title3, weight: .bold) { _ in false },
            Font.system(.title3, design: .rounded).weight(.bold)
        )
        XCTAssertEqual(
            ThemeNumeral.font(.caption, weight: .medium) { _ in false },
            Font.system(.caption, design: .rounded).weight(.medium)
        )
    }

    func testNumeralBaseSizesMatchTextStyles() {
        let expected: [(Font.TextStyle, CGFloat)] = [
            (.largeTitle, 34), (.title, 28), (.title2, 22), (.title3, 20), (.headline, 17), (.body, 17),
            (.callout, 16), (.subheadline, 15), (.footnote, 13), (.caption, 12), (.caption2, 11),
        ]
        for (style, size) in expected {
            XCTAssertEqual(ThemeNumeral.baseSize(for: style), size, "\(style)")
        }
    }
}
