import SwiftUI
import SwiftData

struct LogbookView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var places: [Place]
    @EnvironmentObject var settings: AppSettings

    @StateObject private var viewModel = LogbookViewModel()

    @Query private var feedbackRecords: [PredictionFeedback]
    @State private var visitForFeedback: Visit?
    @State private var visitToDelete: Visit?
    @State private var showDeleteConfirmation = false
    @State private var refreshID = UUID()
    @State private var trajectoryDay: Date?
    @State private var selectedTrip: Trip?

    /// Re-runs the refresh when a visit is added anywhere — keying on
    /// `places.count` alone misses new visits at already-known places.
    private var visitRefreshKey: Int {
        places.reduce(0) { $0 + $1.visits.count }
    }

    private var feedbackVerdictsByVisit: [UUID: PredictionVerdict] {
        Dictionary(feedbackRecords.map { ($0.visitID, $0.verdict) }, uniquingKeysWith: { first, _ in first })
    }

    var body: some View {
        let verdicts = feedbackVerdictsByVisit
        NavigationStack {
            Group {
                if viewModel.sections.isEmpty {
                    ContentUnavailableView(
                        "No Visits Yet",
                        systemImage: "book.closed",
                        description: Text("Your logbook will fill up as you visit places with tracking enabled.")
                    )
                } else {
                    List {
                        ForEach(viewModel.sections) { section in
                            sectionView(section, verdicts: verdicts)
                        }
                    }
                    .listStyle(.insetGrouped)
                    .themeListGround()
                    .id(refreshID)
                    .refreshable {
                        viewModel.refresh(places: places, settings: settings)
                        refreshID = UUID()
                    }
                }
            }
            .background(.theme(.background))
            .navigationTitle("Logbook")
            .task(id: visitRefreshKey) {
                viewModel.refresh(places: places, settings: settings)
            }
            .onChange(of: settings.tripMinDistanceKm) { _, _ in
                viewModel.refresh(places: places, settings: settings)
            }
            .onChange(of: settings.tripMinDays) { _, _ in
                viewModel.refresh(places: places, settings: settings)
            }
            .onChange(of: settings.minStayMinutes) { _, _ in
                viewModel.refresh(places: places, settings: settings)
            }
            .navigationDestination(item: $trajectoryDay) { day in
                DayTrajectoryView(day: day)
            }
            .navigationDestination(item: $selectedTrip) { trip in
                TripDetailView(trip: trip)
            }
            .sheet(item: $visitForFeedback) { visit in
                AlternativePlacePicker(visit: visit) {
                    viewModel.refresh(places: places, settings: settings)
                    refreshID = UUID()
                }
            }
            .alert("Delete Visit?", isPresented: $showDeleteConfirmation) {
                Button("Delete", role: .destructive) {
                    if let visit = visitToDelete {
                        if let place = visit.place,
                           let index = place.visits.firstIndex(where: { $0.id == visit.id }) {
                            place.visits.remove(at: index)
                        }
                        JournalEntryDeletion.cleanupPhotos(for: visit)
                        modelContext.delete(visit)
                        try? modelContext.save()
                        visitToDelete = nil
                        viewModel.refresh(places: places, settings: settings)
                    }
                }
                Button("Cancel", role: .cancel) {
                    visitToDelete = nil
                }
            } message: {
                Text("This visit will be permanently deleted.")
            }
        }
    }

    @ViewBuilder
    private func sectionView(_ section: LogbookSection, verdicts: [UUID: PredictionVerdict]) -> some View {
        switch section {
        case .trip(let trip):
            Section {
                // A NavigationLink row draws its chevron outside the card.
                Button {
                    selectedTrip = trip
                } label: {
                    TripHeroCard(trip: trip)
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets())
            }
            .listRowBackground(Color.clear)
        case .thisWeek(let visits):
            Section {
                ForEach(Array(visits.enumerated()), id: \.element.id) { idx, visit in
                    visitRow(visit: visit, all: visits, index: idx, verdicts: verdicts)
                }
            } header: {
                Label("This week", systemImage: "calendar")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .textCase(nil)
            }
            .themeListRow()
        case .earlier(let year, let month, let visits):
            Section {
                ForEach(Array(visits.enumerated()), id: \.element.id) { idx, visit in
                    visitRow(visit: visit, all: visits, index: idx, verdicts: verdicts)
                }
            } header: {
                Text(earlierHeader(year: year, month: month))
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .textCase(nil)
            }
            .themeListRow()
        }
    }

    @ViewBuilder
    private func visitRow(visit: Visit, all: [Visit], index: Int, verdicts: [UUID: PredictionVerdict]) -> some View {
        if let place = visit.place {
            let nextSameDay: Date? = {
                let nextIdx = index - 1
                guard nextIdx >= 0 else { return nil }
                let next = all[nextIdx]
                return Calendar.current.isDate(next.arrivalDate, inSameDayAs: visit.arrivalDate) ? next.arrivalDate : nil
            }()
            NavigationLink {
                PlaceDetailView(place: place)
            } label: {
                LogbookVisitRow(
                    visit: visit,
                    place: place,
                    nextSameDayArrival: nextSameDay,
                    feedbackVerdict: verdicts[visit.id],
                    onMarkAccurate: settings.predictionFeedbackEnabled ? {
                        PredictionFeedbackRecorder.record(.accurate, for: visit, in: modelContext)
                        viewModel.refresh(places: places, settings: settings)
                        refreshID = UUID()
                    } : nil,
                    onOpenFeedback: settings.predictionFeedbackEnabled ? {
                        visitForFeedback = visit
                    } : nil
                )
            }
            .buttonStyle(.plain)
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                Button {
                    trajectoryDay = Calendar.current.startOfDay(for: visit.arrivalDate)
                } label: {
                    Label("Map", systemImage: "map")
                }
                .tint(Color.theme(.accentSolid))
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button {
                    visitToDelete = visit
                    showDeleteConfirmation = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .tint(.red)
            }
        }
    }

    private func earlierHeader(year: Int, month: Int) -> String {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        let date = Calendar.current.date(from: comps) ?? Date()
        return DateText.fullMonthYear(date)
    }
}
