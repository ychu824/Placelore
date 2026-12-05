import SwiftUI

struct LogbookVisitRow: View {
    let visit: Visit
    let place: Place
    let nextSameDayArrival: Date?
    var feedbackVerdict: PredictionVerdict? = nil
    /// Under Today the day is in the header, and a stay's note says more
    /// than the place's category does.
    var isUnderToday = false
    var onMarkAccurate: (() -> Void)?
    var onOpenFeedback: (() -> Void)?

    var body: some View {
        let note = StayEntries.note(for: visit)
        VStack(alignment: .leading, spacing: 6) {
            PlaceRowLayout(glyph: PlaceGlyph(place: place)) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(place.displayName)
                            .font(.body.weight(.medium))
                        if !isUnderToday, (note?.photoCount ?? 0) > 0 {
                            Image(systemName: "camera.fill")
                                .font(.caption2)
                                .foregroundStyle(.theme(.textSecondary))
                        }
                    }

                    if isUnderToday, let note {
                        StayNoteLine(note: note)
                    } else {
                        PlaceSubtitle(category: place.category, location: place.city)
                    }
                }
            } trailing: { alignment in
                VisitTimeColumn(
                    visit: visit,
                    nextSameDayArrival: nextSameDayArrival,
                    showsDay: !isUnderToday,
                    alignment: alignment
                )
            }

            feedbackBar
                .indentedPastPlaceGlyph()
        }
        .padding(.vertical, 2)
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

/// What was written and photographed during a stay, in one line. The
/// count stays whole when the text is cut short.
private struct StayNoteLine: View {
    let note: StayNote

    var body: some View {
        HStack(spacing: 4) {
            if let line = note.firstLine {
                Text(line)
                    .lineLimit(1)
            }
            if note.photoCount > 0 {
                if note.firstLine != nil {
                    Text(verbatim: "·")
                }
                Text("\(note.photoCount) photos")
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .font(.caption)
        .foregroundStyle(.theme(.textSecondary))
        .accessibilityElement(children: .combine)
    }
}

private struct VisitTimeColumn: View {
    let visit: Visit
    let nextSameDayArrival: Date?
    let showsDay: Bool
    let alignment: HorizontalAlignment

    var body: some View {
        VStack(alignment: alignment, spacing: 3) {
            Text(showsDay ? DateText.dayAndTime(visit.arrivalDate) : DateText.time(visit.arrivalDate))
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
