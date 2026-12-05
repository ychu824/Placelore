import Foundation

@MainActor
final class CaptureRequester: ObservableObject {
    @Published var showTrackingOffAlert = false
    @Published var showCameraPermissionAlert = false

    private let trackingStatus: @MainActor () -> TrackingStatus
    private let applyTrackingFix: @MainActor (CaptureGate.TrackingFix) -> Void
    private let isLocationDenied: @MainActor () -> Bool
    private let cameraPermission: @MainActor () async -> Bool
    private let beginCapture: @MainActor () -> Void
    private var isRequesting = false

    init(
        trackingStatus: @escaping @MainActor () -> TrackingStatus,
        applyTrackingFix: @escaping @MainActor (CaptureGate.TrackingFix) -> Void,
        isLocationDenied: @escaping @MainActor () -> Bool,
        cameraPermission: @escaping @MainActor () async -> Bool,
        beginCapture: @escaping @MainActor () -> Void
    ) {
        self.trackingStatus = trackingStatus
        self.applyTrackingFix = applyTrackingFix
        self.isLocationDenied = isLocationDenied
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

    /// A capture at a place the caller already knows. There is a stay to
    /// attach the photo to, so tracking is not in question; the camera is.
    func request(beginning capture: @escaping @MainActor () -> Void) async {
        await openCamera(then: capture)
    }

    func captureIgnoringTracking() async {
        await openCamera()
    }

    func turnOnTrackingAndCapture() async {
        let fix = CaptureGate.fix(for: trackingStatus())
        if fix != .notNeeded {
            applyTrackingFix(fix)
            // The fix raises its own alert when location access is denied,
            // and the camera would cover it.
            guard !isLocationDenied() else { return }
        }
        await openCamera()
    }

    private func openCamera(then capture: (@MainActor () -> Void)? = nil) async {
        guard !isRequesting else { return }
        isRequesting = true
        defer { isRequesting = false }
        if await cameraPermission() {
            (capture ?? beginCapture)()
        } else {
            showCameraPermissionAlert = true
        }
    }
}
