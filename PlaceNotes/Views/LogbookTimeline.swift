import SwiftUI
import SwiftData

struct LogbookTimeline: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isOnScreen) private var isOnScreen
    @Query private var places: [Place]
    @Query(filter: #Predicate<Visit> { $0.departureDate == nil }) private var openVisits: [Visit]
    @EnvironmentObject var settings: AppSettings

    @StateObject private var viewModel = LogbookViewModel()

    @Query private var feedbackRecords: [PredictionFeedback]
    @State private var visitForFeedback: Visit?
    @State private var visitToDelete: Visit?
    @State private var showDeleteConfirmation = false
    @State private var refreshID = UUID()
    @State private var trajectoryDay: Date?
    @State private var selectedTrip: Trip?
    @State private var selectedPlace: Place?
    @State private var stayForNote: Visit?

    /// Re-runs the refresh when a visit is added anywhere, when a stay
    /// closes (only then is it known whether it was long enough to list),
    /// and when a note is written: a note lists a stay that was too short.
    /// Keying on `places.count` alone misses all three. It is kept for a
    /// stay moved to a place made for it: the refresh the correction asks
    /// for can come before the new place is among `places`, and moving a
    /// stay leaves the totals as they were.
    private var visitRefreshKey: [Int] {
        [
            places.count,
            places.reduce(0) { $0 + $1.visits.count },
            places.reduce(0) { $0 + $1.journalEntries.count },
            openVisits.count,
        ]
    }

    private var feedbackVerdictsByVisit: [UUID: PredictionVerdict] {
        Dictionary(feedbackRecords.map { ($0.visitID, $0.verdict) }, uniquingKeysWith: { first, _ in first })
    }

    private var rowActions: LogbookRowActions {
        let feedbackIsOn = settings.predictionFeedbackEnabled
        return LogbookRowActions(
            // The verdict reaches the row through the query. Building the
            // list again for it sent the reader back to the top.
            markAccurate: feedbackIsOn ? { visit in
                PredictionFeedbackRecorder.record(.accurate, for: visit, in: modelContext)
            } : nil,
            openFeedback: feedbackIsOn ? { visitForFeedback = $0 } : nil,
            showDay: { trajectoryDay = Calendar.current.startOfDay(for: $0.arrivalDate) },
            delete: { visit in
                visitToDelete = visit
                showDeleteConfirmation = true
            }
        )
    }

    var body: some View {
        let verdicts = feedbackVerdictsByVisit
        let actions = rowActions
        let today = viewModel.today
        let sections = viewModel.sections
        let week = viewModel.week
        let onThisDay = viewModel.onThisDay
        List {
            // A header and not a row: a row is clipped to its section's
            // rounded corners, and at the large text sizes they cut into
            // the first and the last letter.
            Section {
            } header: {
                JournalStatusLine()
                    .textCase(nil)
                    .listRowInsets(EdgeInsets())
                    .accessibilityRemoveTraits(.isHeader)
            }
            .listSectionSpacing(Theme.Spacing.cardGap)

            if viewModel.showsWeek {
                Section {
                    WeekStripView(days: week) { day in
                        trajectoryDay = day
                    }
                    .listRowInsets(EdgeInsets())
                }
                .listRowBackground(Color.clear)
                .listSectionSpacing(Theme.Spacing.cardGap)
            }

            CurrentStaySection(
                onOpenPlace: { selectedPlace = $0 },
                onAddNote: { stayForNote = $0 }
            )

            if !viewModel.hasLoaded {
                // Not known to be empty yet: saying so would flash by.
            } else if today.isEmpty && sections.isEmpty {
                Section {
                    LogbookEmptyState()
                        .frame(maxWidth: .infinity, minHeight: 360)
                        .listRowInsets(EdgeInsets())
                }
                .listRowBackground(Color.clear)
            } else {
                if !today.isEmpty {
                    Section {
                        LogbookRows(visits: today, isUnderToday: true, verdicts: verdicts, actions: actions)
                    } header: {
                        TodayHeader {
                            trajectoryDay = Calendar.current.startOfDay(for: Date())
                        }
                    }
                    .themeListRow()
                }
                // Read here and not in the card: this is drawn again when
                // the stay or what was written about it changes.
                if let onThisDay, let content = OnThisDay.content(of: onThisDay) {
                    Section {
                        OnThisDayCard(content: content) {
                            if let place = OnThisDay.place(of: onThisDay) {
                                selectedPlace = place
                            }
                        }
                        .listRowInsets(EdgeInsets())
                    }
                    .listRowBackground(Color.clear)
                }
                ForEach(sections) { section in
                    LogbookSectionView(section: section, verdicts: verdicts, actions: actions) { trip in
                        selectedTrip = trip
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .themeListGround()
        .id(refreshID)
        .refreshable {
            refresh()
            refreshID = UUID()
        }
        .background(.theme(.background))
        .task(id: visitRefreshKey) {
            refresh()
        }
        .onReturnToScreen {
            refresh()
        }
        // Today is a day on the calendar: it moves at midnight, and while
        // the app was away. Behind another tab, the return refreshes it.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, isOnScreen {
                refresh()
            }
        }
        .onReceive(DayChanges.publisher) { _ in
            if isOnScreen {
                refresh()
            }
        }
        .onChange(of: settings.tripMinDistanceKm) { _, _ in
            refresh()
        }
        .onChange(of: settings.tripMinDays) { _, _ in
            refresh()
        }
        .onChange(of: settings.minStayMinutes) { _, _ in
            refresh()
        }
        .navigationDestination(item: $trajectoryDay) { day in
            DayTrajectoryView(day: day)
        }
        .navigationDestination(item: $selectedTrip) { trip in
            TripDetailView(trip: trip) {
                refresh()
            }
        }
        .navigationDestination(for: Place.self) { place in
            PlaceDetailView(place: place)
        }
        .navigationDestination(item: $selectedPlace) { place in
            PlaceDetailView(place: place)
        }
        .sheet(item: $visitForFeedback) { visit in
            // The rows read the stay's place as it is. Building the list
            // again for it sent the reader back to the top.
            AlternativePlacePicker(visit: visit) {
                refresh()
            }
        }
        // Presented from here and not from the card: the card goes when the
        // stay closes, and would take a half-written note with it.
        .sheet(item: $stayForNote) { stay in
            if stay.isLive, let place = stay.place, place.isLive {
                JournalEntryEditorView(place: place, visit: stay)
            } else {
                ContentUnavailableView("Place unavailable", systemImage: "mappin.slash")
            }
        }
        .alert("Delete Visit?", isPresented: $showDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                if let visit = visitToDelete {
                    if let place = visit.place,
                       let index = place.visits.firstIndex(where: { $0.id == visit.id }) {
                        place.visits.remove(at: index)
                    }
                    ModelDeletion.delete(visit, in: modelContext)
                    try? modelContext.save()
                    visitToDelete = nil
                    refresh()
                }
            }
            Button("Cancel", role: .cancel) {
                visitToDelete = nil
            }
        } message: {
            Text("This visit will be permanently deleted.")
        }
    }

    private func refresh() {
        viewModel.refresh(places: places, settings: settings)
    }
}

struct LogbookRowActions {
    let markAccurate: ((Visit) -> Void)?
    let openFeedback: ((Visit) -> Void)?
    let showDay: (Visit) -> Void
    let delete: (Visit) -> Void
}

private struct LogbookSectionView: View {
    let section: LogbookSection
    let verdicts: [UUID: PredictionVerdict]
    let actions: LogbookRowActions
    let onOpenTrip: (Trip) -> Void

    var body: some View {
        switch section {
        case .trip(let trip):
            Section {
                // A NavigationLink row draws its chevron outside the card.
                Button {
                    onOpenTrip(trip)
                } label: {
                    TripHeroCard(trip: trip)
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets())
            }
            .listRowBackground(Color.clear)
        case .thisWeek(let visits):
            Section {
                LogbookRows(visits: visits, verdicts: verdicts, actions: actions)
            } header: {
                Label("This week", systemImage: "calendar")
                    .logbookHeader()
            }
            .themeListRow()
        case .earlier(let year, let month, let visits):
            Section {
                LogbookRows(visits: visits, verdicts: verdicts, actions: actions)
            } header: {
                Text(Self.monthTitle(year: year, month: month))
                    .logbookHeader()
            }
            .themeListRow()
        }
    }

    private static func monthTitle(year: Int, month: Int) -> String {
        let date = Calendar.current.date(from: DateComponents(year: year, month: month)) ?? Date()
        return DateText.fullMonthYear(date)
    }
}

private struct TodayHeader: View {
    let onShowRoute: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.small) {
                title
                Spacer(minLength: 0)
                routeButton
            }
            VStack(alignment: .leading, spacing: 0) {
                title
                routeButton
            }
        }
    }

    private var title: some View {
        Label("Today", systemImage: "sun.max")
            .logbookHeader()
            .accessibilityAddTraits(.isHeader)
    }

    private var routeButton: some View {
        Button(action: onShowRoute) {
            Label("Day route", systemImage: "map")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.theme(.accent))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .textCase(nil)
    }
}

private struct LogbookRows: View {
    let visits: [Visit]
    var isUnderToday = false
    let verdicts: [UUID: PredictionVerdict]
    let actions: LogbookRowActions

    var body: some View {
        ForEach(Array(visits.enumerated()), id: \.element.id) { index, visit in
            if let place = visit.place {
                // By value: at midnight a stay leaves Today, and a link that
                // held its screen would take it off the stack with the row.
                NavigationLink(value: place) {
                    LogbookVisitRow(
                        visit: visit,
                        place: place,
                        nextSameDayArrival: nextSameDayArrival(after: index),
                        feedbackVerdict: verdicts[visit.id],
                        isUnderToday: isUnderToday,
                        onMarkAccurate: actions.markAccurate.map { mark in { mark(visit) } },
                        onOpenFeedback: actions.openFeedback.map { open in { open(visit) } }
                    )
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button {
                        actions.showDay(visit)
                    } label: {
                        Label("Day route", systemImage: "map")
                    }
                    .tint(Color.theme(.accentSolid))
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        actions.delete(visit)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .tint(.red)
                }
            }
        }
    }

    /// The rows run newest first, so the stay that came next is the row above.
    private func nextSameDayArrival(after index: Int) -> Date? {
        guard index > 0 else { return nil }
        let next = visits[index - 1]
        return Calendar.current.isDate(next.arrivalDate, inSameDayAs: visits[index].arrivalDate) ? next.arrivalDate : nil
    }
}

extension View {
    func logbookHeader() -> some View {
        font(.headline)
            .foregroundStyle(.theme(.textPrimary))
            .textCase(nil)
    }
}
