import SwiftUI
import SwiftData

struct AlternativePlacePicker: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings
    let visit: Visit
    var onPlaceChanged: (() -> Void)?

    @State private var pendingCandidate: PlaceCandidate?
    @State private var showConfirmation = false

    var body: some View {
        // Decoded once per render — `visit.alternativePlaces` JSON-decodes on
        // every access.
        let alternatives = visit.alternativePlaces
        NavigationStack {
            List {
                Group {
                    if let place = visit.place {
                        Section("We recorded") {
                            HStack {
                                PlaceGlyph(place: place)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(place.displayName)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.theme(.textPrimary))
                                    PlaceSubtitle(category: place.category, location: nil)
                                }
                                Spacer()
                            }

                            if settings.predictionFeedbackEnabled {
                                Button {
                                    markAccurate()
                                } label: {
                                    Label("This is correct", systemImage: "hand.thumbsup")
                                        .foregroundStyle(.green)
                                }
                            }
                        }
                    }

                    if !alternatives.isEmpty {
                        Section("Did you mean?") {
                            ForEach(alternatives) { candidate in
                                Button {
                                    pendingCandidate = candidate
                                    showConfirmation = true
                                } label: {
                                    HStack {
                                        PlaceGlyph(category: candidate.category, tint: .textSecondary)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(candidate.name)
                                                .font(.body.weight(.medium))
                                                .foregroundStyle(.theme(.textPrimary))
                                            PlaceSubtitle(
                                                category: candidate.category,
                                                location: String(localized: "\(Int(candidate.distanceMeters))m away")
                                            )
                                        }
                                        Spacer()
                                    }
                                }
                            }
                        }
                    }

                    if settings.predictionFeedbackEnabled {
                        Section {
                            Button(role: .destructive) {
                                markWrong()
                            } label: {
                                Label(
                                    alternatives.isEmpty ? "This is wrong" : "None of these — still wrong",
                                    systemImage: "hand.thumbsdown"
                                )
                            }
                        } footer: {
                            Text("Your feedback is logged to measure how well place prediction is working.")
                        }
                    }
                }
                .themeListRow()
            }
            .themeListGround()
            .navigationTitle(settings.predictionFeedbackEnabled ? "How did we do?" : "Change Place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .alert("Change place?", isPresented: $showConfirmation) {
                Button("Cancel", role: .cancel) {
                    pendingCandidate = nil
                }
                Button("Change") {
                    if let candidate = pendingCandidate {
                        reassignVisit(to: candidate)
                    }
                }
            } message: {
                if let candidate = pendingCandidate {
                    Text("Change this visit from \"\(visit.place?.displayName ?? String(localized: "Unknown Place"))\" to \"\(candidate.name)\"?")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func markAccurate() {
        PredictionFeedbackRecorder.record(.accurate, for: visit, in: modelContext)
        onPlaceChanged?()
        dismiss()
    }

    private func markWrong() {
        PredictionFeedbackRecorder.record(.wrong, for: visit, in: modelContext)
        onPlaceChanged?()
        dismiss()
    }

    private func reassignVisit(to candidate: PlaceCandidate) {
        // Record the corrected feedback while `visit.place` still holds the
        // original prediction, so the snapshot captures what failed.
        PredictionFeedbackRecorder.record(
            .corrected,
            for: visit,
            correctedName: candidate.name,
            correctedCategory: candidate.category,
            correctionSource: "alternative",
            in: modelContext
        )

        StayCorrection.move(visit, to: candidate, in: modelContext)
        onPlaceChanged?()
        dismiss()
    }
}
