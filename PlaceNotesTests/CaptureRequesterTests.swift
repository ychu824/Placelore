import XCTest
@testable import PlaceNotes

@MainActor
final class CaptureRequesterTests: XCTestCase {

    private final class Recorder {
        var status: TrackingStatus
        var cameraGranted: Bool
        var fixes: [CaptureGate.TrackingFix] = []
        var permissionAsks = 0
        var captures = 0

        init(status: TrackingStatus, cameraGranted: Bool) {
            self.status = status
            self.cameraGranted = cameraGranted
        }
    }

    private func makeRequester(_ recorder: Recorder) -> CaptureRequester {
        CaptureRequester(
            trackingStatus: { recorder.status },
            applyTrackingFix: { recorder.fixes.append($0) },
            cameraPermission: {
                recorder.permissionAsks += 1
                return recorder.cameraGranted
            },
            beginCapture: { recorder.captures += 1 }
        )
    }

    func testActiveTrackingAndGrantedCameraBeginsCapture() async {
        let recorder = Recorder(status: .active, cameraGranted: true)
        let requester = makeRequester(recorder)

        await requester.request()

        XCTAssertEqual(recorder.captures, 1)
        XCTAssertFalse(requester.showTrackingOffAlert)
        XCTAssertFalse(requester.showCameraPermissionAlert)
    }

    func testPausedTrackingAsksBeforeCapturing() async {
        let recorder = Recorder(status: .paused, cameraGranted: true)
        let requester = makeRequester(recorder)

        await requester.request()

        XCTAssertTrue(requester.showTrackingOffAlert)
        XCTAssertEqual(recorder.captures, 0)
        XCTAssertEqual(recorder.permissionAsks, 0)
    }

    func testDisabledTrackingAsksBeforeCapturing() async {
        let recorder = Recorder(status: .disabled, cameraGranted: true)
        let requester = makeRequester(recorder)

        await requester.request()

        XCTAssertTrue(requester.showTrackingOffAlert)
        XCTAssertEqual(recorder.captures, 0)
        XCTAssertEqual(recorder.permissionAsks, 0)
    }

    func testDeniedCameraShowsThePermissionAlert() async {
        let recorder = Recorder(status: .active, cameraGranted: false)
        let requester = makeRequester(recorder)

        await requester.request()

        XCTAssertTrue(requester.showCameraPermissionAlert)
        XCTAssertEqual(recorder.captures, 0)
    }

    func testLogAnywayCapturesAndLeavesTrackingAlone() async {
        let recorder = Recorder(status: .paused, cameraGranted: true)
        let requester = makeRequester(recorder)

        await requester.captureIgnoringTracking()

        XCTAssertEqual(recorder.captures, 1)
        XCTAssertEqual(recorder.fixes, [])
    }

    func testTurnOnTrackingResumesAPausedState() async {
        let recorder = Recorder(status: .paused, cameraGranted: true)
        let requester = makeRequester(recorder)

        await requester.turnOnTrackingAndCapture()

        XCTAssertEqual(recorder.fixes, [.resume])
        XCTAssertEqual(recorder.captures, 1)
    }

    func testTurnOnTrackingEnablesADisabledState() async {
        let recorder = Recorder(status: .disabled, cameraGranted: true)
        let requester = makeRequester(recorder)

        await requester.turnOnTrackingAndCapture()

        XCTAssertEqual(recorder.fixes, [.enable])
        XCTAssertEqual(recorder.captures, 1)
    }

    func testASecondRequestWhileOneIsPendingDoesNothing() async {
        let recorder = Recorder(status: .active, cameraGranted: true)
        var release: CheckedContinuation<Bool, Never>?
        let requester = CaptureRequester(
            trackingStatus: { recorder.status },
            applyTrackingFix: { recorder.fixes.append($0) },
            cameraPermission: {
                recorder.permissionAsks += 1
                return await withCheckedContinuation { release = $0 }
            },
            beginCapture: { recorder.captures += 1 }
        )

        let first = Task { await requester.request() }
        for _ in 0..<1000 where release == nil { await Task.yield() }
        XCTAssertNotNil(release, "the first request never asked for the camera")

        await requester.request()
        release?.resume(returning: true)
        await first.value

        XCTAssertEqual(recorder.captures, 1)
        XCTAssertEqual(recorder.permissionAsks, 1)
    }
}
