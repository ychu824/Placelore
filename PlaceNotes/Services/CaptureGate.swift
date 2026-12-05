import Foundation

enum CaptureGate {
    enum Decision: Equatable {
        case capture
        case confirmTrackingOff
    }

    enum TrackingFix: Equatable {
        case resume
        case enable
        case notNeeded
    }

    static func decision(for status: TrackingStatus) -> Decision {
        status == .active ? .capture : .confirmTrackingOff
    }

    static func fix(for status: TrackingStatus) -> TrackingFix {
        switch status {
        case .paused: return .resume
        case .disabled: return .enable
        case .active: return .notNeeded
        }
    }
}
