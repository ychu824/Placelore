import SwiftUI

/// Heat tier of a place, from its visit count.
enum FlameIntensity: Comparable {
    case none
    case warm
    case hot
    case blazing

    init(visitCount: Int) {
        switch visitCount {
        case 20...: self = .blazing
        case 10...: self = .hot
        case 5...:  self = .warm
        default:    self = .none
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .none:    return ""
        case .warm:    return "Warm"
        case .hot:     return "Hot"
        case .blazing: return "Blazing"
        }
    }
}
