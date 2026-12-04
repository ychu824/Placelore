import Foundation

@MainActor
final class CaptureRequester: ObservableObject {
    @Published var showTrackingOffAlert = false
    @Published var showCameraPermissionAlert = false

    private let trackingStatus: @MainActor () -> TrackingStatus
    private let applyTrackingFix: @MainActor (CaptureGate.TrackingFix) -> Void
    private let cameraPermission: @MainActor () async -> Bool
    private let beginCapture: @MainActor () -> Void
    private var isRequesting = false

    init(
        trackingStatus: @escaping @MainActor () -> TrackingStatus,
        applyTrackingFix: @escaping @MainActor (CaptureGate.TrackingFix) -> Void,
        cameraPermission: @escaping @MainActor () async -> Bool,
        beginCapture: @escaping @MainActor () -> Void
    ) {
        self.trackingStatus = trackingStatus
        self.applyTrackingFix = applyTrackingFix
        self.cameraPermission = cameraPermission
        self.beginCapture = beginCapture
    }

    func request() async {
        guard !isRequesting else { return }
        switch CaptureGate.decision(for: trackingStatus()) {
        case .capture:
            await openCamera()
        case .confirmTrackingOff:
            showTrackingOffAlert = true
        }
    }

    func captureIgnoringTracking() async {
        await openCamera()
    }

    func turnOnTrackingAndCapture() async {
        let fix = CaptureGate.fix(for: trackingStatus())
        if fix != .none {
            applyTrackingFix(fix)
        }
        await openCamera()
    }

    private func openCamera() async {
        guard !isRequesting else { return }
        isRequesting = true
        defer { isRequesting = false }
        if await cameraPermission() {
            beginCapture()
        } else {
            showCameraPermissionAlert = true
        }
    }
}
