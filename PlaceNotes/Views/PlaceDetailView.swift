import SwiftUI
import SwiftData

struct PlaceDetailView: View {
    @Environment(\.modelContext) private var modelContext
    let place: Place

    /// Read for its updates alone. On iOS 17 a deleted model tells no one
    /// that it is gone, and this screen would go on showing the place.
    @Query private var stored: [Place]

    @State private var showNewEntry = false
    @State private var entryToEdit: JournalEntry?
    @State private var entryToDelete: JournalEntry?
    @State private var showDeleteConfirmation = false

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
        // The place can be deleted while this screen is pushed in a tab
        // that is kept alive behind another one.
        if place.isLive {
            livePlace
        } else {
            ContentUnavailableView("Place unavailable", systemImage: "mappin.slash")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.theme(.background))
        }
    }

    private var livePlace: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                placeHeader

                statsRow

                Divider()

                PlaceStatsCharts(place: place)

                if !allPhotoFilenames.isEmpty {
                    Divider()
                    photosSection
                }

                Divider()

                journalSection
            }
            .padding()
        }
        .background(.theme(.background))
        .navigationTitle(place.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showNewEntry = true
                } label: {
                    Image(systemName: "square.and.pencil")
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

    // MARK: - Place Header

    private var placeHeader: some View {
        HStack(spacing: 14) {
            Text(place.emoji)
                .font(.system(size: 44))

            VStack(alignment: .leading, spacing: 4) {
                Text(place.displayName)
                    .font(.title2.bold())

                if let subtitle = visitsSinceSubtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.theme(.textSecondary))
                }

                if place.nickname != nil {
                    Text(place.name)
                        .font(.caption)
                        .foregroundStyle(.theme(.textSecondary))
                }

                HStack(spacing: 8) {
                    if let category = place.category {
                        Text(PlaceCategorizer.localizedLabel(for: category))
                            .font(.subheadline)
                            .foregroundStyle(.theme(.textSecondary))
                    }
                    if let city = place.city {
                        Text(city)
                            .font(.subheadline)
                            .foregroundStyle(.theme(.textSecondary))
                    }
                }
            }
        }
    }

    private var visitsSinceSubtitle: String? {
        guard !place.visits.isEmpty,
              let firstVisit = place.visits.map(\.arrivalDate).min() else { return nil }
        let count = place.visits.count
        return "\(String(localized: "\(count) visits")) · \(String(localized: "since \(DateText.monthYear(firstVisit))"))"
    }

    // MARK: - Stats

    private var statsRow: some View {
        HStack(spacing: 0) {
            statItem(value: DurationText.short(minutes: place.totalTrackedMinutes), label: "Total Time")
            Spacer()
            statItem(value: "\(place.journalEntries.count)", label: "Entries")
        }
        .padding()
        .themeCard(radius: Theme.Radius.tile)
    }

    private func statItem(value: String, label: LocalizedStringKey) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.themeNumeral(.title3))
            Text(label)
                .font(.caption)
                .foregroundStyle(.theme(.textSecondary))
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

    private var journalSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Journal")
                    .font(.headline)
                Spacer()
                Button {
                    showNewEntry = true
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.title3)
                }
            }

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
