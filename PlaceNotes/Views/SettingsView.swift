import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import os

private let logger = Logger(subsystem: "dev.placelore.app", category: "SettingsView")

struct CSVFile: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var places: [Place]
    @Query private var customCategories: [CustomCategory]
    @Query private var feedbackRecords: [PredictionFeedback]
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var trackingViewModel: TrackingViewModel

    @State private var showMinStayInput = false
    @State private var minStayInputText = ""
    @State private var showClearDataConfirmation = false
    @State private var storageSizeText = String(localized: "Calculating…")
    @State private var rawSampleCount: Int = 0
    /// Counted via `fetchCount` instead of an `@Query` — Settings only needs
    /// the number, not every Visit row materialized in memory.
    @State private var visitCount: Int = 0
    @State private var showRetentionInput = false
    @State private var retentionInputText = ""
    @State private var exportData: Data = Data()
    @State private var showExporter = false
    @State private var pendingRetention: RetentionChange?
    @State private var showRetentionConfirmation = false
    @State private var isExporting = false
    @State private var showExportFailure = false
    @State private var journalPhotoCount: Int = 0
    @State private var showSaveAllPhotosConfirmation = false
    @StateObject private var photoSaveViewModel = PhotoLibrarySaveViewModel()
    #if DEBUG
    @State private var feedbackExportData: Data = Data()
    @State private var showFeedbackExporter = false
    #endif

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    var body: some View {
        Form {
            Section {
                Button {
                    minStayInputText = "\(settings.minStayMinutes)"
                    showMinStayInput = true
                } label: {
                    HStack {
                        Text("Minimum Stay")
                            .foregroundStyle(.theme(.textPrimary))
                        Spacer()
                        Text("\(settings.minStayMinutes) min")
                            .font(.body.bold())
                            .foregroundStyle(Color.accentColor)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                }
            } header: {
                Text("Stay Threshold")
            } footer: {
                Text("Controls both when a visit is recorded and which visits count as qualified stays. A lower value records more places but may include brief stops.")
            }
            .themeListRow()

            Section {
                ForEach(Array(settings.milestoneVisitCounts), id: \.self) { count in
                    HStack {
                        Image(systemName: "bell.fill")
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 24)
                        Text("Visit #\(count)")
                    }
                }
            } header: {
                Text("Milestone Notifications")
            } footer: {
                Text("You'll be notified when any place reaches these visit counts.")
            }
            .themeListRow()

            Section {
                Picker("Appearance", selection: $settings.appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }

                NavigationLink {
                    AppIconPickerView()
                } label: {
                    HStack {
                        Text("App Icon")
                        Spacer()
                        Text(AppIconManager.currentOption.displayName)
                            .foregroundStyle(.theme(.textSecondary))
                    }
                }
            } header: {
                Text("Appearance")
            } footer: {
                Text("System matches your device's Light/Dark setting.")
            }
            .themeListRow()

            Section("Tracking Status") {
                LabeledContent("Status", value: trackingViewModel.statusText)

                if let remaining = trackingViewModel.pauseTimeRemainingText {
                    LabeledContent("Resumes", value: remaining)
                }
            }
            .themeListRow()

            Section {
                LabeledContent("Places", value: "\(places.count)")
                LabeledContent("Visits", value: "\(visitCount)")
                LabeledContent("Total Tracked Time", value: totalTrackedTimeText)
                LabeledContent("Storage Used", value: storageSizeText)
                    .onAppear { refreshDataCounts() }
                    .onChange(of: places.count) { refreshDataCounts() }
            } header: {
                Text("Data Storage")
            } footer: {
                if settings.predictionFeedbackEnabled {
                    Text("Places and visits are stored on-device. Prediction feedback may be uploaded in batches to improve place matching.")
                } else {
                    Text("Places and visits are stored on-device.")
                }
            }
            .themeListRow()

            Section {
                LabeledContent("Journal Photos", value: "\(journalPhotoCount)")
                Button {
                    showSaveAllPhotosConfirmation = true
                } label: {
                    HStack {
                        Text("Save All to Photos")
                        Spacer()
                        if photoSaveViewModel.isSaving {
                            ProgressView()
                        }
                    }
                }
                .disabled(journalPhotoCount == 0 || photoSaveViewModel.isSaving)
            } header: {
                Text("Photos")
            } footer: {
                Text("Adds a copy of each journal photo to the Photos app, using its entry's date and place when available.")
            }
            .themeListRow()
            .onAppear { refreshJournalPhotoCount() }

            Section {
                LabeledContent("Samples Collected", value: "\(rawSampleCount)")
                Button {
                    retentionInputText = "\(settings.rawLocationRetentionDays)"
                    showRetentionInput = true
                } label: {
                    HStack {
                        Text("Retention Period")
                            .foregroundStyle(.theme(.textPrimary))
                        Spacer()
                        Text("\(settings.rawLocationRetentionDays) days")
                            .font(.body.bold())
                            .foregroundStyle(Color.accentColor)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                }
                Button("Export CSV") {
                    exportRawSamples()
                }
                .disabled(rawSampleCount == 0 || isExporting)
            } header: {
                Text("Raw Location Data")
            } footer: {
                Text("Raw GPS samples are stored for ST-DBSCAN analysis and deleted automatically after the retention period.")
            }
            .themeListRow()
            .onAppear { refreshRawSampleCount() }

            #if DEBUG
            if settings.predictionFeedbackEnabled {
                Section {
                    LabeledContent("Feedback Collected", value: "\(feedbackRecords.count)")
                    LabeledContent("Predicted Correctly", value: feedbackPrecisionText)
                    LabeledContent("Pending Upload", value: "\(pendingFeedbackUploadCount)")
                    Button("Export Feedback CSV") {
                        exportFeedback()
                    }
                    .disabled(feedbackRecords.isEmpty)
                } header: {
                    Text("Prediction Feedback")
                } footer: {
                    Text("Your “correct / wrong” verdicts on recorded places are logged here. Uploads happen automatically in batches; CSV export is for local debugging.")
                }
                .themeListRow()
            }
            #endif

            Section {
                Button(role: .destructive) {
                    showClearDataConfirmation = true
                } label: {
                    HStack {
                        Spacer()
                        Text("Delete All Data")
                        Spacer()
                    }
                }
                .disabled(places.isEmpty && visitCount == 0 && feedbackRecords.isEmpty && rawSampleCount == 0)
            }
            .themeListRow()

            Section("About") {
                LabeledContent("Version", value: appVersion)
            }
            .themeListRow()

            #if DEBUG
            Section {
                Toggle("Prediction Feedback Enabled", isOn: $settings.predictionFeedbackEnabled)
            } footer: {
                Text("Master switch for the place-prediction feedback feature (verdict UI, local recording, and Azure uploads). Off by default while the pipeline is paused.")
            }
            .themeListRow()

            Section {
                Button("Seed Sample Trajectory") {
                    DebugSeed.seedSampleTrajectories(in: modelContext)
                    refreshRawSampleCount()
                    refreshDataCounts()
                }
                Button("Seed Open Visit") {
                    DebugSeed.seedOpenVisitNow(in: modelContext)
                    refreshRawSampleCount()
                    refreshDataCounts()
                }
                Button(role: .destructive) {
                    DebugSeed.clearAllData(in: modelContext)
                    refreshCounts()
                } label: {
                    Text("Clear All Data (Debug)")
                }
            } header: {
                Text("Debug")
            } footer: {
                Text("Seeds 4 days of synthetic trajectory data anchored to today: golden path, samples-but-no-visits, visits-but-no-samples, and a >10 min phone-off gap. All samples marked accepted to demonstrate the feature.")
            }
            .themeListRow()
            #endif
        }
        .themeListGround()
        .navigationTitle("Settings")
        .onReturnToScreen { refreshCounts() }
        .alert("Delete All Data?", isPresented: $showClearDataConfirmation) {
            Button("Delete All", role: .destructive) {
                clearAllData()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently delete all \(places.count) places, \(visitCount) visits, and every raw location sample. This cannot be undone.")
        }
        .confirmationDialog(
            "Save \(journalPhotoCount) photos to your Photos library?",
            isPresented: $showSaveAllPhotosConfirmation,
            titleVisibility: .visible
        ) {
            Button("Save All to Photos") {
                saveAllPhotosToLibrary()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Photos you've already saved will be duplicated.")
        }
        .saveToPhotosAlert(photoSaveViewModel)
        .alert("Set Minimum Stay", isPresented: $showMinStayInput) {
            TextField("Minutes", text: $minStayInputText)
                .keyboardType(.numberPad)

            Button("Apply") {
                applyMinStay()
            }
            .disabled(SettingsInput.clampedValue(minStayInputText, in: 1...1440) == nil)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter the minimum number of minutes a visit must last to be recorded (1–1440).\n\nCurrently set to \(settings.minStayMinutes) min.")
        }
        .alert("Set Retention Period", isPresented: $showRetentionInput) {
            TextField("Days", text: $retentionInputText)
                .keyboardType(.numberPad)

            Button("Apply") {
                applyRetentionDays()
            }
            .disabled(SettingsInput.clampedValue(retentionInputText, in: 1...365) == nil)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Raw GPS samples older than this many days will be deleted automatically (1–365).\n\nCurrently set to \(settings.rawLocationRetentionDays) days.")
        }
        .alert("Delete Older Samples?", isPresented: $showRetentionConfirmation, presenting: pendingRetention) { change in
            Button("Delete", role: .destructive) {
                confirmRetention(change)
            }
            Button("Cancel", role: .cancel) {}
        } message: { change in
            Text("\(change.staleCount) samples older than \(change.days) days will be deleted now. This cannot be undone.")
        }
        .fileExporter(
            isPresented: $showExporter,
            document: CSVFile(data: exportData),
            contentType: .commaSeparatedText,
            defaultFilename: "location_samples_\(formattedDate())"
        ) { result in
            if case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled {
                logger.error("Saving the raw sample export failed: \(error.localizedDescription)")
            }
        }
        .alert("Export Failed", isPresented: $showExportFailure) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The location samples could not be read, so nothing was exported.")
        }
        #if DEBUG
        .fileExporter(
            isPresented: $showFeedbackExporter,
            document: CSVFile(data: feedbackExportData),
            contentType: .commaSeparatedText,
            defaultFilename: "prediction_feedback_\(formattedDate())"
        ) { _ in }
        #endif
    }

    #if DEBUG
    private var feedbackPrecisionText: String {
        guard !feedbackRecords.isEmpty else { return "—" }
        let accurateCount = feedbackRecords.filter { $0.verdict == .accurate }.count
        let pct = Int((Double(accurateCount) / Double(feedbackRecords.count) * 100).rounded())
        return "\(pct)% (\(accurateCount)/\(feedbackRecords.count))"
    }

    private var pendingFeedbackUploadCount: Int {
        feedbackRecords.filter { $0.uploadedAt == nil }.count
    }

    private func exportFeedback() {
        let descriptor = FetchDescriptor<PredictionFeedback>(sortBy: [SortDescriptor(\.createdAt)])
        let records = (try? modelContext.fetch(descriptor)) ?? []
        feedbackExportData = PredictionFeedbackExporter.exportCSV(from: records)
        showFeedbackExporter = true
    }
    #endif

    private func refreshCounts() {
        refreshJournalPhotoCount()
        refreshRawSampleCount()
        refreshDataCounts()
    }

    private func refreshRawSampleCount() {
        rawSampleCount = (try? modelContext.fetchCount(FetchDescriptor<RawLocationSample>())) ?? 0
    }

    private func refreshJournalPhotoCount() {
        let entries = (try? modelContext.fetch(FetchDescriptor<JournalEntry>())) ?? []
        journalPhotoCount = PhotoLibraryExporter.savableItems(from: entries).count
    }

    private func saveAllPhotosToLibrary() {
        let descriptor = FetchDescriptor<JournalEntry>(sortBy: [SortDescriptor(\.date)])
        let entries = (try? modelContext.fetch(descriptor)) ?? []
        photoSaveViewModel.save(PhotoLibraryExporter.savableItems(from: entries))
    }

    private func refreshDataCounts() {
        visitCount = (try? modelContext.fetchCount(FetchDescriptor<Visit>())) ?? 0
        refreshStorageSize()
    }

    private func exportRawSamples() {
        isExporting = true
        Task {
            defer { isExporting = false }
            do {
                exportData = try await LocationExporter.exportCSV(from: modelContext)
                showExporter = true
            } catch {
                logger.error("Raw sample export failed: \(error.localizedDescription)")
                showExportFailure = true
            }
        }
    }

    private struct RetentionChange {
        let days: Int
        let staleCount: Int
    }

    private func applyRetentionDays() {
        guard let days = SettingsInput.clampedValue(retentionInputText, in: 1...365) else { return }
        let staleCount: Int
        do {
            staleCount = try RawSampleRetention.staleCount(in: modelContext, olderThanDays: days)
        } catch {
            logger.error("Counting stale raw samples failed: \(error.localizedDescription)")
            staleCount = 0
        }
        guard staleCount > 0 else {
            settings.rawLocationRetentionDays = days
            return
        }
        // A shorter period deletes samples for good, and one wrong digit is
        // enough to shorten it to a day: nothing goes without a yes.
        pendingRetention = RetentionChange(days: days, staleCount: staleCount)
        showRetentionConfirmation = true
    }

    private func confirmRetention(_ change: RetentionChange) {
        settings.rawLocationRetentionDays = change.days
        do {
            try RawSampleRetention.purge(in: modelContext, olderThanDays: change.days)
        } catch {
            logger.error("Failed to delete stale raw samples: \(error.localizedDescription)")
        }
        refreshRawSampleCount()
    }

    private func formattedDate() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private func applyMinStay() {
        guard let value = SettingsInput.clampedValue(minStayInputText, in: 1...1440) else { return }
        settings.minStayMinutes = value
    }

    private func clearAllData() {
        let allVisits = (try? modelContext.fetch(FetchDescriptor<Visit>())) ?? []
        for visit in allVisits {
            modelContext.delete(visit)
        }
        for place in places {
            modelContext.delete(place)
        }
        for category in customCategories {
            modelContext.delete(category)
        }
        for record in feedbackRecords {
            modelContext.delete(record)
        }
        // Raw GPS samples are the most privacy-sensitive data in the store;
        // "Delete All Data" must not leave the movement trace behind.
        do {
            try modelContext.delete(model: RawLocationSample.self)
            try modelContext.save()
            PhotoStorage.deleteAll()
        } catch {
            // The photos stay: entries that were not deleted still point at them.
            logger.error("Deleting all data failed: \(error.localizedDescription)")
        }
        refreshCounts()
    }

    private func refreshStorageSize() {
        storageSizeText = estimateDataSize()
    }

    /// Estimates storage used by tracked places data only.
    /// Each Place row: UUID (16B) + name ~50B + nickname ~50B + lat/lon 16B + category ~20B ≈ 152B
    /// Each Visit row: UUID (16B) + 2 dates 16B + foreign key 16B ≈ 48B
    /// SQLite overhead ~40% for indexes, page alignment, etc.
    private func estimateDataSize() -> String {
        let placeBytes = places.reduce(0) { total, place in
            var bytes = 16  // UUID
            bytes += (place.name.utf8.count)
            bytes += (place.nickname?.utf8.count ?? 0)
            bytes += 16     // latitude + longitude (Double x2)
            bytes += (place.category?.utf8.count ?? 0)
            return total + bytes
        }

        // UUID + arrivalDate + departureDate + foreign key per Visit row
        let visitBytes = visitCount * (16 + 8 + 8 + 16)

        let rawBytes = placeBytes + visitBytes
        // Account for SQLite overhead (indexes, page headers, alignment)
        let estimatedBytes = Int64(Double(rawBytes) * 1.4)

        if estimatedBytes == 0 {
            return "0 KB"
        }

        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: max(estimatedBytes, 1))
    }

    private var totalTrackedTimeText: String {
        DurationText.short(minutes: places.reduce(0) { $0 + $1.totalTrackedMinutes })
    }
}
