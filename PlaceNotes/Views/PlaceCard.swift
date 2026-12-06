import SwiftUI

/// What a map shows of the place whose pin was tapped: its figures, and the
/// two things to do with it.
struct PlaceCard: View {
    let place: Place
    let onOpen: () -> Void
    let onAddNote: () -> Void

    /// VoiceOver is taken to the card when it comes up: it comes up far, in
    /// the reading order, from the pin that was tapped.
    @AccessibilityFocusState private var isSummaryFocused: Bool

    var body: some View {
        // The place can be deleted while its card is up.
        if place.isLive {
            let summary = PlaceSummary(place)
            let line = summary.detailLine()
            VStack(alignment: .leading, spacing: Theme.Spacing.cardGap) {
                // The buttons always show. Over a map too short for all
                // that is said of the place, less is said, and then it
                // scrolls.
                ViewThatFits(in: .vertical) {
                    PlaceCardSummary(place: place, summary: summary, line: line, isCompact: false, focus: $isSummaryFocused)
                    PlaceCardSummary(place: place, summary: summary, line: line, isCompact: true, focus: $isSummaryFocused)
                    ScrollView {
                        PlaceCardSummary(place: place, summary: summary, line: line, isCompact: true, focus: $isSummaryFocused)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                PlaceCardActions(onOpen: onOpen, onAddNote: onAddNote)
            }
            .padding(Theme.Spacing.cardPadding)
            .themeCard()
            .accessibilityElement(children: .contain)
            .task(id: place.persistentModelID) {
                isSummaryFocused = true
            }
        }
    }
}

private struct PlaceCardSummary: View {
    let place: Place
    let summary: PlaceSummary
    /// Written by the card: a summary of the same stays is the same summary
    /// in a new year, and this would not be drawn again.
    let line: String?
    /// The name, where it is and how often: the rest is on the place's own
    /// screen.
    let isCompact: Bool
    let focus: AccessibilityFocusState<Bool>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            PlaceRowLayout(glyph: PlaceGlyph(mapMarkOf: place)) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(place.displayName)
                        .font(.headline)
                        .foregroundStyle(.theme(.textPrimary))
                        .lineLimit(2)

                    if place.displayName != place.name, !isCompact {
                        Text(place.name)
                            .font(.caption2)
                            .foregroundStyle(.theme(.textSecondary))
                            .accessibilityLabel(Text("Original name: \(place.name)"))
                    }

                    PlaceSubtitle(category: place.category, location: place.cityAndState)
                }
            } trailing: { _ in
                // A place a photo made has no stay yet, and "0 visits" says
                // it was never there.
                if summary.visitCount > 0 {
                    Text("\(summary.visitCount) visits")
                        .font(.themeNumeral(.title3))
                        .foregroundStyle(.theme(.accent))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }

            if !isCompact {
                PlaceCardFigures(heat: summary.heat, line: line)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityFocused(focus)
    }
}

private struct PlaceCardFigures: View {
    let heat: FlameIntensity
    let line: String?

    var body: some View {
        if heat != .none || line != nil {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.small) {
                    parts
                }
                .lineLimit(1)
                VStack(alignment: .leading, spacing: 4) {
                    parts
                }
            }
        }
    }

    @ViewBuilder
    private var parts: some View {
        HeatChip(intensity: heat)
        if let line {
            Text(line)
                .font(.caption)
                .foregroundStyle(.theme(.textSecondary))
        }
    }
}

private struct PlaceCardActions: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let onOpen: () -> Void
    let onAddNote: () -> Void

    var body: some View {
        // By text size and not by fit: a button that fills its share of the
        // row always fits, so `ViewThatFits` would keep them side by side.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Theme.Spacing.small))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.small))
        layout {
            CardActionButton(title: "Open place", isProminent: true, action: onOpen)
            CardActionButton(title: "Add note", systemImage: "square.and.pencil", action: onAddNote)
        }
    }
}
