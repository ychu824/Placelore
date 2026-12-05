import XCTest
@testable import PlaceNotes

final class CaptureGateTests: XCTestCase {

    func testOnlyActiveTrackingCapturesWithoutAsking() {
        XCTAssertEqual(CaptureGate.decision(for: .active), .capture)
        XCTAssertEqual(CaptureGate.decision(for: .paused), .confirmTrackingOff)
        XCTAssertEqual(CaptureGate.decision(for: .disabled), .confirmTrackingOff)
    }

    func testTurningTrackingOnResumesAPauseAndEnablesWhenDisabled() {
        XCTAssertEqual(CaptureGate.fix(for: .paused), .resume)
        XCTAssertEqual(CaptureGate.fix(for: .disabled), .enable)
        XCTAssertEqual(CaptureGate.fix(for: .active), .notNeeded)
    }
}
