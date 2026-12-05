import SwiftUI

struct LogbookVisitRow: View {
    let visit: Visit
    let place: Place
    let nextSameDayArrival: Date?
    var feedbackVerdict: PredictionVerdict? = nil
    var onMarkAccurate: (() -> Void)?
    var onOpenFeedback: (() -> Void)?

    private var hasPhoto: Bool {
        let start = visit.arrivalDate.addingTimeInterval(-5 * 60)
        let end = (visit.departureDate ?? visit.arrivalDate).addingTimeInterval(5 * 60)
        return place.journalEntries.contains { entry in
            !entry.photoAssetIdentifiers.isEmpty &&
            entry.date >= start &&
            entry.date <= end
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PlaceRowLayout(glyph: PlaceGlyph(place: place)) {
                nameAndPlace
            } trailing: { alignment in
                VisitTimeColumn(visit: visit, nextSameDayArrival: nextSameDayArrival, alignment: alignment)
            }

            feedbackBar
                .indentedPastPlaceGlyph()
        }
        .padding(.vertical, 2)
    }

    private var nameAndPlace: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(place.displayName)
                    .font(.body.weight(.medium))
                if hasPhoto {
                    Image(systemName: "camera.fill")
                        .font(.caption2)
                        .foregroundStyle(.theme(.textSecondary))
                }
            }

            PlaceSubtitle(category: place.category, location: place.city)
        }
    }

    @ViewBuilder
    private var feedbackBar: some View {
        if onOpenFeedback == nil {
            EmptyView()
        } else if let verdict = feedbackVerdict {
            Button {
                onOpenFeedback?()
            } label: {
                verdictLabel(verdict)
            }
            .buttonStyle(.plain)
        } else {
            HStack(spacing: 16) {
                Button {
                    onMarkAccurate?()
                } label: {
                    Label("Correct", systemImage: "hand.thumbsup")
                        .font(.caption2)
                        .foregroundStyle(.green)
                }
                .buttonStyle(.plain)

                Button {
                    onOpenFeedback?()
                } label: {
                    Label("Wrong", systemImage: "hand.thumbsdown")
                        .font(.caption2)
                        .foregroundStyle(.theme(.textSecondary))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func verdictLabel(_ verdict: PredictionVerdict) -> some View {
        switch verdict {
        case .accurate:
            Label("Marked correct", systemImage: "checkmark.circle.fill")
                .font(.caption2)
                .foregroundStyle(.green)
        case .corrected:
            Label("Corrected", systemImage: "arrow.triangle.swap")
                .font(.caption2)
                .foregroundStyle(.theme(.textSecondary))
        case .wrong:
            Label("Marked wrong", systemImage: "exclamationmark.triangle")
                .font(.caption2)
                .foregroundStyle(.theme(.textSecondary))
        }
    }
}

private struct VisitTimeColumn: View {
    let visit: Visit
    let nextSameDayArrival: Date?
    let alignment: HorizontalAlignment

    var body: some View {
        VStack(alignment: alignment, spacing: 3) {
            Text(DateText.dayAndTime(visit.arrivalDate))
                .font(.caption)
                .foregroundStyle(.theme(.textSecondary))
            Text(visit.effectiveDurationString(cappedAt: nextSameDayArrival))
                .font(.themeNumeral(.caption))
                .foregroundStyle(.theme(.accent))
            #if DEBUG
            ConfidenceBadge(confidence: visit.confidence, accuracy: visit.medianAccuracyMeters)
            #endif
        }
    }
}

#if DEBUG
struct ConfidenceBadge: View {
    let confidence: PlaceConfidence
    let accuracy: Double?

    private var color: Color {
        switch confidence {
        case .high: return .green
        case .medium: return .orange
        case .low: return .red
        }
    }

    private var icon: String {
        switch confidence {
        case .high: return "checkmark.seal.fill"
        case .medium: return "questionmark.diamond.fill"
        case .low: return "exclamationmark.triangle.fill"
        }
    }

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
            Text(confidence.rawValue)
            if let acc = accuracy {
                Text("(\(Int(acc))m)")
            }
        }
        .font(.caption2)
        .foregroundStyle(color)
    }
}
#endif
