import Foundation

@MainActor
final class ReportViewModel: ObservableObject {
    @Published private(set) var report: MonthlyReport?
    /// Where each month to choose from starts, newest first.
    @Published private(set) var months: [Date] = []
    /// The month's figures in values, read when the report is built and not
    /// while the screen is drawn: the screen is drawn again before a deleted
    /// place has left the report. Nil for a month without stays.
    @Published private(set) var shareContent: InsightsShareContent?
    /// The month's top places, their texts read when the report is built
    /// for the same reason.
    @Published private(set) var topPlaces: [InsightsPlaceRow] = []

    /// Nil while the current month is shown: the report then moves on with
    /// the calendar.
    private var chosenMonth: Date?
    private let settings: AppSettings

    init(settings: AppSettings = .shared) {
        self.settings = settings
    }

    func refresh(places: [Place], now: Date = Date(), calendar: Calendar = .current) {
        let offered = ReportGenerator.months(of: places, now: now, calendar: calendar)
        let current = calendar.dateInterval(of: .month, for: now)?.start
        // A month whose stays were deleted is no longer offered, and there
        // would be no way out of it.
        if let chosenMonth, chosenMonth == current || !offered.contains(chosenMonth) {
            self.chosenMonth = nil
        }
        if months != offered {
            months = offered
        }
        let report = ReportGenerator.generateMonthlyReport(
            places: places,
            minStayMinutes: settings.minStayMinutes,
            referenceDate: chosenMonth ?? now,
            now: now,
            calendar: calendar
        )
        self.report = report
        shareContent = report.isEmpty ? nil : InsightsShare.content(of: report)
        topPlaces = InsightsShare.rows(of: report)
    }

    func choose(_ month: Date, places: [Place], now: Date = Date(), calendar: Calendar = .current) {
        chosenMonth = month
        refresh(places: places, now: now, calendar: calendar)
    }
}
