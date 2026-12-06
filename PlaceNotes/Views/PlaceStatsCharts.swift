import SwiftUI
import Charts

struct PlaceStatsCharts: View {
    let place: Place
    /// The start of this month, handed in by the screen: the last twelve
    /// months end at it. A new month draws the charts again, and nothing
    /// else that the screen redraws for does.
    let month: Date

    private var visits: [Visit] { place.visits }
    private var monthData: [VisitStats.MonthBucket] { VisitStats.monthBuckets(for: visits, endingAt: month) }
    private var hourData: [VisitStats.HourBucket] { VisitStats.hourBuckets(for: visits) }
    private var weekdayData: [VisitStats.WeekdayBucket] { VisitStats.weekdayBuckets(for: visits) }
    private var insight: PlaceInsight.Insight? { PlaceInsight.summarize(visits: visits, now: month) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            chartCard(title: "Visits per month") { monthChart }
            chartCard(title: "Time of day") { hourChart }
            if let insight {
                insightBanner(insight)
            }
            chartCard(title: "Day of week") { weekdayChart }
        }
    }

    @ViewBuilder
    private func chartCard<Content: View>(
        title: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.theme(.textSecondary))
            content()
                .frame(height: 140)
        }
        .padding()
        .themeCard(radius: Theme.Radius.tile)
    }

    private func insightBanner(_ insight: PlaceInsight.Insight) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Rectangle()
                .fill(.theme(.accent))
                .frame(width: 3)
            HStack(spacing: 6) {
                Text(insight.emoji)
                Text(insight.text)
                    .font(.footnote)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .padding(.trailing, 12)
        .background(.theme(.fill))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }

    private var monthChart: some View {
        Chart(monthData) { bucket in
            BarMark(
                x: .value("Month", bucket.label),
                y: .value("Visits", bucket.count)
            )
            .foregroundStyle(Color.accentColor)
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                AxisValueLabel()
                AxisTick()
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading)
        }
    }

    private var hourChart: some View {
        Chart(hourData) { bucket in
            BarMark(
                x: .value("Hour", bucket.id),
                y: .value("Visits", bucket.count)
            )
            .foregroundStyle(Color.accentColor)
        }
        .chartXAxis {
            AxisMarks(values: [0, 6, 12, 18]) { value in
                AxisValueLabel {
                    if let hour = value.as(Int.self) {
                        Text(hourLabel(hour))
                    }
                }
                AxisTick()
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading)
        }
    }

    private var weekdayChart: some View {
        Chart(weekdayData) { bucket in
            BarMark(
                x: .value("Weekday", bucket.label),
                y: .value("Visits", bucket.count)
            )
            .foregroundStyle(Color.accentColor)
        }
        .chartYAxis {
            AxisMarks(position: .leading)
        }
    }

    private func hourLabel(_ hour: Int) -> String {
        switch hour {
        case 0:  return String(localized: "12a")
        case 6:  return String(localized: "6a")
        case 12: return String(localized: "12p")
        case 18: return String(localized: "6p")
        default: return "\(hour)"
        }
    }
}
