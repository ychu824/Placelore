import SwiftUI
import SwiftData

struct PlaceDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isOnScreen) private var isOnScreen
    let place: Place

    /// Read for its updates alone. On iOS 17 a deleted model tells no one
    /// that it is gone, and this screen would go on showing the place.
    @Query private var stored: [Place]

    @State private var showNewEntry = false
    @State private var entryToEdit: JournalEntry?
    @State private var entryToDelete: JournalEntry?
    @State private var showDeleteConfirmation = false
    @State private var editRequest: PlaceEditRequest?
    @State private var isLeaving = false
    /// The figures of a stay still open, a date written without its year,
    /// and the charts' last twelve months are of the moment they were drawn:
    /// they are drawn again when the tab comes back, the app does, or the
    /// day changes.
    @State private var redraws = 0
    @State private var showsAllVisits = false

    private var sortedEntries: [JournalEntry] {
        place.journalEntries.sorted { $0.date > $1.date }
    }

    private var allPhotoFilenames: [String] {
        place.journalEntries.flatMap { $0.photoAssetIdentifiers }
    }

    init(place: Place) {
        self.place = place
        let id = place.persistentModelID
        _stored = Query(filter: #Predicate<Place> { $0.persistentModelID == id })
    }

    var body: some View {
        let _ = stored.count
        let _ = redraws
        // The place can be deleted while this screen is pushed in a tab
        // that is kept alive behind another one.
        Group {
            if place.isLive {
                livePlace
            } else if isLeaving {
                // Deleted from here, and on its way off the stack: saying
                // that it is unavailable would flash by.
                Color.theme(.background)
                    .ignoresSafeArea()
            } else {
                ContentUnavailableView("Place unavailable", systemImage: "mappin.slash")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.theme(.background))
            }
        }
        // Outside the live branch: the delete dialog is still closing when
        // the place is gone.
        .placeEditing($editRequest) {
            isLeaving = true
            dismiss()
        }
        // From state and outside the live branch: a link in the card would
        // take the list off the stack with it when the fourth stay goes.
        .navigationDestination(isPresented: $showsAllVisits) {
            PlaceVisitsList(place: place)
        }
        .onReturnToScreen {
            redraws += 1
        }
        // The app was away: the row of an open stay goes on by the minute,
        // and the tiles are of the moment they were drawn.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, isOnScreen {
                redraws += 1
            }
        }
        // A date of this year is written without its year, and the charts
        // end at this month: either can end while the screen is open.
        .onReceive(DayChanges.publisher) { _ in
            if isOnScreen {
                redraws += 1
            }
        }
    }

    private var livePlace: some View {
        let now = Date()
        let summary = PlaceSummary(place, now: now)
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PlaceDetailHeader(place: place, heat: summary.heat)

                PlaceStatTiles(summary: summary, lastVisit: summary.lastVisitText(now: now))

                PlaceVisitsCard(visits: PlaceVisits.newestFirst(of: place), now: now) {
                    showsAllVisits = true
                }

                Divider()

                PlaceStatsCharts(place: place, month: Calendar.current.dateInterval(of: .month, for: now)?.start ?? now)

                if !allPhotoFilenames.isEmpty {
                    Divider()
                    photosSection
                }

                Divider()

                PlaceJournalHeader(counts: summary.journalCountsText()) {
                    showNewEntry = true
                }

                journalEntries
            }
            .padding()
        }
        .background(.theme(.background))
        .navigationTitle(place.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showNewEntry = true
                } label: {
                    Label("New Entry", systemImage: "square.and.pencil")
                }

                Menu {
                    Button {
                        editRequest = PlaceEditRequest(.rename, place)
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button {
                        editRequest = PlaceEditRequest(.recategorize, place)
                    } label: {
                        Label("Change Category", systemImage: "tag")
                    }
                    Button(role: .destructive) {
                        editRequest = PlaceEditRequest(.delete, place)
                    } label: {
                        Label("Delete Place", systemImage: "trash")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showNewEntry) {
            JournalEntryEditorView(place: place)
        }
        .sheet(item: $entryToEdit) { entry in
            JournalEntryEditorView(place: place, existingEntry: entry)
        }
        .alert("Delete Entry?", isPresented: $showDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                if let entry = entryToDelete {
                    JournalEntryDeletion.delete(entry, in: modelContext)
                    try? modelContext.save()
                    entryToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) {
                entryToDelete = nil
            }
        } message: {
            Text("This journal entry will be permanently deleted.")
        }
    }

    // MARK: - Photos Section

    private var photosSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Photos")
                    .font(.headline)
                Spacer()
                Text("\(allPhotoFilenames.count)")
                    .font(.subheadline)
                    .foregroundStyle(.theme(.textSecondary))
            }

            PhotoGridView(
                photoFilenames: allPhotoFilenames,
                makeExportItem: { PhotoLibraryExporter.item(for: $0, in: place.journalEntries) }
            )
        }
    }

    // MARK: - Journal Section

    @ViewBuilder
    private var journalEntries: some View {
        VStack(alignment: .leading, spacing: 16) {
            if sortedEntries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "book")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                    Text("No journal entries yet")
                        .font(.subheadline)
                        .foregroundStyle(.theme(.textSecondary))
                    Text("Tap + to write about this place")
                        .font(.caption)
                        .foregroundStyle(.theme(.textSecondary))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
            } else {
                ForEach(sortedEntries) { entry in
                    JournalEntryCard(entry: entry) {
                        entryToEdit = entry
                    } onDelete: {
                        entryToDelete = entry
                        showDeleteConfirmation = true
                    }
                }
            }
        }
    }

}

// MARK: - Journal Entry Card

struct JournalEntryCard: View {
    @Environment(\.modelContext) private var modelContext
    let entry: JournalEntry
    var onEdit: () -> Void
    var onDelete: () -> Void

    @State private var pendingPhotoDelete: String?
    @State private var showPhotoDeleteAlert = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Photos
            if !entry.photoAssetIdentifiers.isEmpty {
                PhotoGridView(
                    photoFilenames: entry.photoAssetIdentifiers,
                    onContextDelete: { filename in
                        pendingPhotoDelete = filename
                        showPhotoDeleteAlert = true
                    },
                    makeExportItem: { PhotoLibraryExporter.item(for: $0, in: [entry]) }
                )
            }

            // Title
            if !entry.title.isEmpty {
                Text(entry.title)
                    .font(.headline)
            }

            // Body
            if !entry.body.isEmpty {
                Text(entry.body)
                    .font(.body)
                    .foregroundStyle(Color.theme(.textPrimary).opacity(0.85))
                    .lineLimit(8)
            }

            // Date and actions
            HStack {
                Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.theme(.textSecondary))

                Spacer()

                Menu {
                    Button {
                        onEdit()
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.subheadline)
                        .foregroundStyle(.theme(.textSecondary))
                }
            }
        }
        .padding()
        .themeCard(radius: Theme.Radius.tile)
        .alert("Delete this photo?", isPresented: $showPhotoDeleteAlert) {
            Button("Delete", role: .destructive) {
                if let filename = pendingPhotoDelete {
                    entry.photoAssetIdentifiers.removeAll { $0 == filename }
                    PhotoStorage.deleteImage(filename: filename)
                    try? modelContext.save()
                    pendingPhotoDelete = nil
                }
            }
            Button("Cancel", role: .cancel) {
                pendingPhotoDelete = nil
            }
        } message: {
            Text("This photo will be permanently removed from this entry.")
        }
    }
}

// MARK: - Header

private struct PlaceDetailHeader: View {
    let place: Place
    let heat: FlameIntensity

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(place.emoji)
                .font(.system(size: 44))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(place.displayName)
                    .font(.title2.bold())
                    .foregroundStyle(.theme(.textPrimary))

                if place.displayName != place.name {
                    Text(place.name)
                        .font(.caption)
                        .foregroundStyle(.theme(.textSecondary))
                        .accessibilityLabel(Text("Original name: \(place.name)"))
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Spacing.small) {
                        details
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        details
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var details: some View {
        PlaceSubtitle(category: place.category, location: place.cityAndState)
        HeatChip(intensity: heat)
    }
}

// MARK: - Tiles

private struct PlaceStatTiles: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let summary: PlaceSummary
    /// Written by the screen: a summary of the same stays is the same
    /// summary in a new year, and the tiles would not be drawn again.
    let lastVisit: String?

    var body: some View {
        // Three in a row leave a large value a few characters each.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Theme.Spacing.small))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.small))
        layout {
            PlaceStatTile(value: "\(summary.visitCount)", label: "Visits")
            PlaceStatTile(value: DurationText.short(minutes: summary.totalMinutes), label: "Total Time")
            PlaceStatTile(value: lastVisit ?? "—", label: "Last Visit")
                // A dash, read aloud, says nothing: the count before it does.
                .accessibilityHidden(summary.lastArrival == nil)
        }
    }
}

private struct PlaceStatTile: View {
    let value: String
    let label: LocalizedStringKey

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.themeNumeral(.title3))
                .foregroundStyle(.theme(.textPrimary))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.caption)
                .foregroundStyle(.theme(.textSecondary))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Spacing.cardGap)
        .padding(.horizontal, Theme.Spacing.small)
        .themeCard(radius: Theme.Radius.tile)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Journal Header

private struct PlaceJournalHeader: View {
    let counts: String?
    let onAdd: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.small) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Journal")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if let counts {
                    Text(counts)
                        .font(.caption)
                        .foregroundStyle(.theme(.textSecondary))
                }
            }
            Spacer()
            Button(action: onAdd) {
                Label("New Entry", systemImage: "plus.circle")
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
    }
}
