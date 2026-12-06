import SwiftUI

struct LogbookVisitRow: View {
    let visit: Visit
    let place: Place
    let nextSameDayArrival: Date?
    var feedbackVerdict: PredictionVerdict? = nil
    /// Under Today the day is in the header, and a stay's note says more
    /// than the place's category does.
    var isUnderToday = false
    // Pass these two by name: a trailing closure goes to the first, and
    // without the second the row offers no way to mark or correct the stay.
    var onMarkAccurate: (() -> Void)?
    var onOpenFeedback: (() -> Void)?

    var body: some View {
        // The delete of a stay draws its row again before the list has let
        // go of it.
        if visit.isLive, place.isLive {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        let note = isUnderToday ? StayEntries.note(for: visit) : nil
        let hasPhoto = !isUnderToday && StayEntries.photoCount(for: visit) > 0
        VStack(alignment: .leading, spacing: 6) {
            PlaceRowLayout(glyph: PlaceGlyph(place: place)) {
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

                    if let note {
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
struct StayNoteLine: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let note: StayNote
    /// How many lines the text may take beside the count.
    var textLines = 1

    var body: some View {
        // At the accessibility sizes the count leaves the text no room on
        // its line.
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: textLines > 1 ? .lastTextBaseline : .center, spacing: 4))
        layout {
            if let line = note.firstLine {
                Text(line)
                    .multilineTextAlignment(.leading)
                    .lineLimit(isStacked ? max(2, textLines) : textLines)
            }
            if note.photoCount > 0 {
                if note.firstLine != nil, !isStacked {
                    Text(verbatim: "·")
                        .accessibilityHidden(true)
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
            VisitDuration(visit: visit, cap: nextSameDayArrival)
            #if DEBUG
            ConfidenceBadge(confidence: visit.confidence, accuracy: visit.medianAccuracyMeters)
            #endif
        }
    }
}

/// A stay still open grows by the minute, as the card above the list does.
/// A closed one is drawn once.
private struct VisitDuration: View {
    @Environment(\.isOnScreen) private var isOnScreen

    let visit: Visit
    let cap: Date?

    var body: some View {
        // Drawn by the minute, and on its own: its row is not asked whether
        // the stay is still there.
        if visit.isLive {
            if visit.departureDate == nil, cap == nil {
                TimelineView(.animation(minimumInterval: 60, paused: !isOnScreen)) { context in
                    Text(visit.effectiveDurationString(cappedAt: nil, now: context.date))
                        .visitDurationStyle()
                }
            } else {
                Text(visit.effectiveDurationString(cappedAt: cap))
                    .visitDurationStyle()
            }
        }
    }
}

extension Text {
    func visitDurationStyle() -> some View {
        font(.themeNumeral(.caption))
            .foregroundStyle(.theme(.accent))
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
