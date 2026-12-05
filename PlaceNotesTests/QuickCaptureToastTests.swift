import XCTest
@testable import PlaceNotes

final class QuickCaptureToastTests: XCTestCase {

    func testTheToastOutlastsItsOwnAnnouncementUnderVoiceOver() {
        XCTAssertEqual(QuickCaptureToast.lifetime(isVoiceOverRunning: false), .seconds(4))
        XCTAssertEqual(QuickCaptureToast.lifetime(isVoiceOverRunning: true), .seconds(12))
    }
}
