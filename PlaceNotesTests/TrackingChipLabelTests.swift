import SwiftUI
import XCTest
@testable import PlaceNotes

@MainActor
final class TrackingChipLabelTests: XCTestCase {

    private func width(offered: CGFloat, size: DynamicTypeSize) -> CGFloat {
        let label = TrackingChipLabel(
            status: .paused,
            statusText: "Tracking Paused",
            remainingText: "Resumes in 23h 59m"
        )
        .environment(\.dynamicTypeSize, size)
        let host = UIHostingController(rootView: label)
        return host.sizeThatFits(in: CGSize(width: offered, height: 10_000)).width
    }

    func testThePausedLabelWrapsInsideTheWidthItIsGiven() {
        for size in [DynamicTypeSize.large, .xLarge, .accessibility5] {
            XCTAssertLessThanOrEqual(width(offered: 200, size: size), 200, "\(size)")
        }
    }
}
