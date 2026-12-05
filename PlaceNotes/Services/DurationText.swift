import Foundation

enum DurationText {
    static func short(minutes: Int, bundle: Bundle = .main) -> String {
        let total = max(0, minutes)
        let hours = total / 60
        let remainder = total % 60
        guard hours > 0 else {
            return String(localized: "\(remainder)m", bundle: bundle)
        }
        return remainder > 0
            ? String(localized: "\(hours)h \(remainder)m", bundle: bundle)
            : String(localized: "\(hours)h", bundle: bundle)
    }
}
