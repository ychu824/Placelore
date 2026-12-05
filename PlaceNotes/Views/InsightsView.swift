import SwiftUI
import SwiftData
import Charts

struct InsightsView: View {
    @Query private var places: [Place]
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var viewModel = ReportViewModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isOnScreen) private var isOnScreen

    private static let topPlaceLimit = 5

    private var refreshKey: [Int] {
        MonthlyReport.dataKey(for: places) + [settings.minStayMinutes]
    }

    var body: some View {
        Group {
            if let report = viewModel.report, !report.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        ReportHeaderView(report: report)
                        TimeOfDayChartView(report: report)
                        // A month of stays all shorter than the minimum has
                        // visits to count but no place to rank.
                        if !report.topPlaces.isEmpty {
                            TopPlacesSection(topPlaces: Array(report.topPlaces.prefix(Self.topPlaceLimit)))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 20)
                }
            } else {
                ContentUnavailableView(
                    "No visits this month",
                    systemImage: "chart.bar",
                    description: Text("Your month in review appears here once you have visited a place.")
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.theme(.background))
        .navigationTitle(Text("tab.insights"))
        .onAppear {
            viewModel.generateReport(places: places)
        }
        .onReturnToScreen {
            viewModel.generateReport(places: places)
        }
        .onChange(of: refreshKey) { _, _ in
            viewModel.generateReport(places: places)
        }
        // The report is for the current month, and the month can change
        // while the app is in the background or while this screen is open.
        // Behind another tab there is nobody to show it to, and returning
        // builds it again.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, isOnScreen {
                viewModel.generateReport(places: places)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            if isOnScreen {
                viewModel.generateReport(places: places)
            }
        }
    }
}

struct ReportHeaderView: View {
    let report: MonthlyReport

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(report.month)
                .font(.title2.bold())

            LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Spacing.cardGap), GridItem(.flexible(), spacing: Theme.Spacing.cardGap)], spacing: Theme.Spacing.cardGap) {
                StatCard(title: "Total Visits", value: "\(report.totalVisits)", icon: "mappin")
                StatCard(title: "Total Time", value: DurationText.short(minutes: report.totalTrackedMinutes), icon: "clock")
                StatCard(title: "Places visited", value: "\(report.placesVisited)", icon: "mappin.and.ellipse")
                StatCard(title: "Most Active", value: report.preferredTimeOfDay.localizedName, icon: "sun.max.fill")
            }
        }
    }
}

struct StatCard: View {
    let title: LocalizedStringKey
    let value: String
    let icon: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
            Text(value)
                .font(.themeNumeral(.title3))
            Text(title)
                .font(.caption)
                .foregroundStyle(.theme(.textSecondary))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .padding(.horizontal, 8)
        .themeCard(radius: Theme.Radius.tile)
    }
}

struct TimeOfDayChartView: View {
    let report: MonthlyReport

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Visits by Time of Day")
                .font(.headline)

            Chart {
                ForEach(TimeOfDay.allCases, id: \.self) { time in
                    BarMark(
                        x: .value("Time", time.localizedName),
                        y: .value("Visits", report.visitsByTimeOfDay[time] ?? 0)
                    )
                    .foregroundStyle(Color.accentColor)
                    .cornerRadius(6)
                }
            }
            .frame(height: 180)
        }
        .padding(Theme.Spacing.cardPadding)
        .themeCard(radius: Theme.Radius.tile)
    }
}

struct TopPlacesSection: View {
    let topPlaces: [PlaceRanking]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Top Places")
                .font(.headline)

            VStack(spacing: 0) {
                ForEach(Array(topPlaces.enumerated()), id: \.element.id) { index, ranking in
                    NavigationLink {
                        PlaceDetailView(place: ranking.place)
                    } label: {
                        HStack(spacing: 12) {
                            Text("#\(index + 1)")
                                .font(.caption.bold())
                                .foregroundStyle(.theme(.textSecondary))
                                .frame(width: 24, alignment: .leading)

                            Text(ranking.place.displayName)
                                .font(.subheadline)
                                .foregroundStyle(.theme(.textPrimary))
                                .lineLimit(1)

                            Spacer()

                            Text("\(ranking.qualifiedStays) stays")
                                .font(.caption)
                                .foregroundStyle(.theme(.textSecondary))

                            Text(DurationText.short(minutes: ranking.totalMinutes))
                                .font(.themeNumeral(.caption, weight: .bold))
                                .foregroundStyle(.theme(.accent))

                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < topPlaces.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .padding(Theme.Spacing.cardPadding)
        .themeCard(radius: Theme.Radius.tile)
    }
}
