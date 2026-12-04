import Foundation

@MainActor
final class TabRouter: ObservableObject {
    @Published private(set) var selection: AppTab = .journal
    @Published private(set) var visited: Set<AppTab> = [.journal]
    @Published private(set) var popRequests: [AppTab: Int] = [:]

    func tap(_ tab: AppTab) {
        if tab == selection {
            popRequests[tab, default: 0] += 1
        } else {
            selection = tab
            visited.insert(tab)
        }
    }
}
