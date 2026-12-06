import SwiftUI
import SwiftData
import Charts

struct InsightsView: View {
    @Query private var places: [Place]
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var viewModel = ReportViewModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isOnScreen) private var isOnScreen
    @Environment(\.colorScheme) private var colorScheme

    private var refreshKey: [Int] {
        MonthlyReport.dataKey(for: places) + [settings.minStayMinutes]
    }

    var body: some View {
        // A stack and not a group: until the report is built there is
        // nothing inside, a group of nothing is no view, and what hangs on
        // it never runs. The report is built from there.
        ZStack {
            if let report = viewModel.report {
                if report.isEmpty, viewModel.months.count < 2 {
                    InsightsEmptyMonth()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            InsightsMonthHeader(
                                title: report.month,
                                shown: report.monthStart,
                                months: viewModel.months,
                                picture: viewModel.shareContent.map {
                                    InsightsShareImage(content: $0, colorScheme: colorScheme)
                                },
                                onChoose: { viewModel.choose($0, places: places) }
                            )
                            if let content = viewModel.shareContent {
                                InsightsTiles(tiles: content.tiles)
                                TimeOfDayChartView(report: report)
                                // A month of stays all shorter than the
                                // minimum has visits to count but no place
                                // to rank.
                                if !viewModel.topPlaces.isEmpty {
                                    TopPlacesSection(rows: viewModel.topPlaces)
                                }
                            } else {
                                // Only the current month is offered without
                                // stays: an earlier one that lost them gives
                                // way to it.
                                InsightsEmptyMonth()
                                    .padding(.top, 48)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 20)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.theme(.background))
        .navigationTitle(Text("tab.insights"))
        .navigationDestination(for: Place.self) { place in
            PlaceDetailView(place: place)
        }
        .onAppear {
            viewModel.refresh(places: places)
        }
        .onReturnToScreen {
            viewModel.refresh(places: places)
        }
        .onChange(of: refreshKey) { _, _ in
            viewModel.refresh(places: places)
        }
        // The report follows the current month until another is chosen, and
        // the month can change while the app is in the background or while
        // this screen is open. Behind another tab there is nobody to show it
        // to, and returning builds it again.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, isOnScreen {
                viewModel.refresh(places: places)
            }
        }
        .onReceive(DayChanges.publisher) { _ in
            if isOnScreen {
                viewModel.refresh(places: places)
            }
        }
    }
}

private struct InsightsEmptyMonth: View {
    var body: some View {
        ContentUnavailableView(
            "No visits this month",
            systemImage: "chart.bar",
            description: Text("Your month in review appears here once you have visited a place.")
        )
    }
}

private struct InsightsMonthHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: String
    let shown: Date
    let months: [Date]
    /// Nil for a month without stays: there is nothing to share.
    let picture: InsightsShareImage?
    let onChoose: (Date) -> Void

    var body: some View {
        // Beside the share button a large month has no room for its own
        // name, and is broken in the middle of the word.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Theme.Spacing.small))
        layout {
            month
                .frame(maxWidth: .infinity, alignment: .leading)

            if let picture {
                ShareLink(item: picture, preview: SharePreview(title, icon: Image(systemName: "chart.bar.fill"))) {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .labelStyle(.iconOnly)
                        .font(.title3)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityHint("Shares this month as a picture")
            }
        }
    }

    @ViewBuilder
    private var month: some View {
        if months.count > 1 {
            Menu {
                Picker("Month", selection: Binding(get: { shown }, set: onChoose)) {
                    ForEach(months, id: \.self) { month in
                        Text(DateText.fullMonthYear(month)).tag(month)
                    }
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    monthTitle
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.theme(.textSecondary))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityHint("Chooses the month")
            .accessibilityAddTraits(.isHeader)
        } else {
            monthTitle
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var monthTitle: some View {
        Text(title)
            .font(.title2.bold())
            .foregroundStyle(.theme(.textPrimary))
            .multilineTextAlignment(.leading)
    }
}

private struct InsightsTiles: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let tiles: [InsightsTile]

    var body: some View {
        // Two in a row leave a large value a few characters each.
        let column = GridItem(.flexible(), spacing: Theme.Spacing.cardGap)
        LazyVGrid(
            columns: Array(repeating: column, count: dynamicTypeSize.isAccessibilitySize ? 1 : 2),
            spacing: Theme.Spacing.cardGap
        ) {
            ForEach(Array(tiles.enumerated()), id: \.offset) { _, tile in
                VStack(spacing: 6) {
                    Image(systemName: tile.symbol)
                        .font(.title3)
                        .foregroundStyle(.theme(.accent))
                        .accessibilityHidden(true)
                    Text(tile.value)
                        .font(.themeNumeral(.title3))
                        .foregroundStyle(.theme(.textPrimary))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityLabel(tile.spokenValue)
                    Text(tile.label)
                        .font(.caption)
                        .foregroundStyle(.theme(.textSecondary))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .padding(.horizontal, Theme.Spacing.small)
                .themeCard(radius: Theme.Radius.tile)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct TimeOfDayChartView: View {
    let report: MonthlyReport

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Visits by Time of Day")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            Chart {
                ForEach(TimeOfDay.allCases, id: \.self) { time in
                    let count = report.visitsByTimeOfDay[time] ?? 0
                    BarMark(
                        x: .value("Time", time.localizedName),
                        y: .value("Visits", count)
                    )
                    .foregroundStyle(Color.accentColor)
                    .cornerRadius(6)
                    .annotation(position: .top) {
                        if count > 0 {
                            Text(verbatim: "\(count)")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.theme(.textSecondary))
                        }
                    }
                }
            }
            .frame(height: 180)
        }
        .padding(Theme.Spacing.cardPadding)
        .themeCard(radius: Theme.Radius.tile)
    }
}

struct TopPlacesSection: View {
    let rows: [InsightsPlaceRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Top Places")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    // By value: a new month replaces the rows, and a link that
                    // held its screen would take it off the stack with them.
                    NavigationLink(value: row.place) {
                        TopPlaceRow(row: row)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(row.spoken)

                    if index < rows.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .padding(Theme.Spacing.cardPadding)
        .themeCard(radius: Theme.Radius.tile)
    }
}

private struct TopPlaceRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let row: InsightsPlaceRow

    var body: some View {
        // Beside its figures a name is left a few points at the large sizes.
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.small))
        HStack(alignment: .center, spacing: Theme.Spacing.small) {
            VStack(alignment: .leading, spacing: 6) {
                layout {
                    Text(row.name)
                        .font(.subheadline)
                        .foregroundStyle(.theme(.textPrimary))
                        .lineLimit(isLarge ? 2 : 1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if isLarge {
                        // Side by side the two are cut short in a language
                        // that writes them long.
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.small) {
                                figures
                            }
                            VStack(alignment: .leading, spacing: 0) {
                                figures
                            }
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.small) {
                            figures
                        }
                        .lineLimit(1)
                        .layoutPriority(1)
                    }
                }

                Capsule()
                    .fill(.theme(.fill))
                    .frame(height: 4)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule()
                                .fill(.theme(.accent))
                                .frame(width: max(4, proxy.size.width * row.share))
                        }
                    }
            }

            DisclosureChevron(font: .caption2.weight(.semibold))
        }
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var figures: some View {
        Text(row.stays)
            .font(.caption)
            .foregroundStyle(.theme(.textSecondary))
        Text(row.time)
            .font(.themeNumeral(.caption, weight: .bold))
            .foregroundStyle(.theme(.accent))
    }
}
