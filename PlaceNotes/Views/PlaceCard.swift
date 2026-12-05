import SwiftUI

/// What a map shows of the place whose pin was tapped: its figures, and the
/// two things to do with it.
struct PlaceCard: View {
    let place: Place
    let onOpen: () -> Void
    let onAddNote: () -> Void

    var body: some View {
        // The place can be deleted while its card is up.
        if place.isLive {
            VStack(alignment: .leading, spacing: Theme.Spacing.cardGap) {
                PlaceCardSummary(place: place, summary: PlaceSummary(place))
                PlaceCardActions(onOpen: onOpen, onAddNote: onAddNote)
            }
            .padding(Theme.Spacing.cardPadding)
            .themeCard()
        }
    }
}

private struct PlaceCardSummary: View {
    let place: Place
    let summary: PlaceSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            PlaceRowLayout(glyph: PlaceGlyph(mapMarkOf: place)) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(place.displayName)
                        .font(.headline)
                        .foregroundStyle(.theme(.textPrimary))
                        .lineLimit(2)

                    if place.displayName != place.name {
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
                }
            }

            PlaceCardFigures(heat: summary.heat, line: summary.detailLine())
        }
        .accessibilityElement(children: .combine)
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
