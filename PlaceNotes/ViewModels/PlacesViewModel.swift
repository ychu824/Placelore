import Foundation
import SwiftData

@MainActor
final class PlacesViewModel: ObservableObject {
    @Published var monthlyPlaces: [PlaceRanking] = []

    private let settings: AppSettings

    init(settings: AppSettings = .shared) {
        self.settings = settings
    }

    func refresh(places: [Place]) {
        let now = Date()
        let calendar = Calendar.current
        guard let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: now) else {
            monthlyPlaces = []
            return
        }

        monthlyPlaces = ReportGenerator.frequentPlaces(
            from: places,
            since: thirtyDaysAgo,
            minStayMinutes: settings.minStayMinutes
        )
    }
}
