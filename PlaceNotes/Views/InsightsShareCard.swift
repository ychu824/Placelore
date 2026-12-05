import SwiftUI

/// A month as a picture to share. Of a fixed width and of plain shapes: it
/// is drawn off the screen, where a chart, a lazy grid or a scroll view
/// draws nothing.
struct InsightsShareCard: View {
    private static let margin: CGFloat = 24

    let content: InsightsShareContent

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "PLACELORE")
                    .font(.caption.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(.theme(.accent))
                Text(content.month)
                    .font(.title.bold())
                    .foregroundStyle(.theme(.textPrimary))
            }

            // Each at its own height: the stack otherwise takes a few points
            // off the tallest, and the one text there that may shrink does.
            InsightsShareTiles(tiles: content.tiles)
                .fixedSize(horizontal: false, vertical: true)

            if !content.topPlaces.isEmpty {
                InsightsShareTopPlaces(
                    title: content.topPlacesTitle,
                    places: content.topPlaces,
                    barWidth: InsightsShareImage.width - 2 * (Self.margin + Theme.Spacing.cardPadding)
                )
                .fixedSize(horizontal: false, vertical: true)
            }

            InsightsShareTimeOfDay(title: content.timeOfDayTitle, slots: content.timeOfDay)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Self.margin)
        .frame(width: InsightsShareImage.width, alignment: .leading)
        .background(.theme(.background))
    }
}

private struct InsightsShareTiles: View {
    let tiles: [InsightsTile]

    var body: some View {
        Grid(horizontalSpacing: Theme.Spacing.cardGap, verticalSpacing: Theme.Spacing.cardGap) {
            ForEach(Array(stride(from: 0, to: tiles.count, by: 2)), id: \.self) { first in
                GridRow {
                    ForEach(Array(tiles[first..<min(first + 2, tiles.count)].enumerated()), id: \.offset) { _, tile in
                        VStack(spacing: 4) {
                            Text(tile.value)
                                .font(.themeNumeral(.title3))
                                .foregroundStyle(.theme(.textPrimary))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text(tile.label)
                                .font(.caption)
                                .foregroundStyle(.theme(.textSecondary))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .padding(.horizontal, Theme.Spacing.small)
                        .themeCard(radius: Theme.Radius.tile)
                    }
                }
            }
        }
    }
}

private struct InsightsShareTopPlaces: View {
    let title: String
    let places: [InsightsShareContent.TopPlace]
    let barWidth: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.cardGap) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.theme(.textPrimary))

            // By position: two places can have one name.
            ForEach(Array(places.enumerated()), id: \.offset) { _, place in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.small) {
                        Text(place.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.theme(.textPrimary))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(place.detail)
                            .font(.caption)
                            .foregroundStyle(.theme(.textSecondary))
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                    Capsule()
                        .fill(.theme(.accent))
                        .frame(width: max(6, barWidth * place.share), height: 6)
                        .frame(width: barWidth, alignment: .leading)
                        .background(Capsule().fill(.theme(.fill)))
                }
            }
        }
        .padding(Theme.Spacing.cardPadding)
        .themeCard(radius: Theme.Radius.tile)
    }
}

private struct InsightsShareTimeOfDay: View {
    private static let tallest: CGFloat = 72

    let title: String
    let slots: [InsightsShareContent.TimeSlot]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.cardGap) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.theme(.textPrimary))

            HStack(alignment: .bottom, spacing: Theme.Spacing.cardGap) {
                ForEach(Array(slots.enumerated()), id: \.offset) { _, slot in
                    VStack(spacing: 6) {
                        Text(verbatim: "\(slot.count)")
                            .font(.themeNumeral(.subheadline))
                            .foregroundStyle(.theme(.textPrimary))
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(.theme(slot.count > 0 ? .accent : .fill))
                            .frame(height: max(4, Self.tallest * slot.share))
                        Text(slot.name)
                            .font(.caption2)
                            .foregroundStyle(.theme(.textSecondary))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(Theme.Spacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard(radius: Theme.Radius.tile)
    }
}
