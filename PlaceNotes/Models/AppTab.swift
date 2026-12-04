import Foundation

enum AppTab: String, CaseIterable {
    case journal
    case places
    case insights

    var title: LocalizedStringResource {
        switch self {
        case .journal: return "tab.journal"
        case .places: return "tab.places"
        case .insights: return "tab.insights"
        }
    }

    var symbol: String {
        switch self {
        case .journal: return "book.fill"
        case .places: return "map.fill"
        case .insights: return "chart.bar.fill"
        }
    }
}
