import Foundation

enum DurationText {
    static func short(minutes: Int) -> String {
        let total = max(0, minutes)
        let hours = total / 60
        let remainder = total % 60
        guard hours > 0 else { return "\(remainder)m" }
        return remainder > 0 ? "\(hours)h \(remainder)m" : "\(hours)h"
    }
}
