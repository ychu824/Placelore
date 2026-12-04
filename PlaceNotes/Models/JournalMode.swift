import Foundation

enum JournalMode: String, CaseIterable {
    case timeline
    case photos

    var title: LocalizedStringResource {
        switch self {
        case .timeline: return "Timeline"
        case .photos: return "Photos"
        }
    }
}
