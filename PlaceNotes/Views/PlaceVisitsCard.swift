import SwiftUI
import SwiftData

struct PlaceVisitsCard: View {
    static let shownCount = 3

    /// Handed in and not read here: on iOS 17 a stay added to the place
    /// tells no one, and a card given the same place again is not drawn
    /// again.
    let visits: [Visit]
    let now: Date
    let onSeeAll: () -> Void

    var body: some View {
        if !visits.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Spacing.cardGap) {
                PlaceVisitsHeader(count: visits.count, onSeeAll: onSeeAll)

                VStack(alignment: .leading, spacing: 0) {
                    // By the store's own identifier: the `id` of a stay is
                    // read from the store, and a deleted one has none.
                    ForEach(Array(visits.prefix(Self.shownCount).enumerated()), id: \.element.persistentModelID) { index, visit in
                        if index > 0 {
                            Divider()
                        }
                        PlaceVisitRow(visit: visit, now: now)
                            .padding(.vertical, Theme.Spacing.small)
                    }
                }
                .padding(.horizontal, Theme.Spacing.cardPadding)
                .padding(.vertical, 4)
                .themeCard(radius: Theme.Radius.tile)
            }
        }
    }
}

private struct PlaceVisitsHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let count: Int
    let onSeeAll: () -> Void

    var body: some View {
        // By text size and not by fit: `ViewThatFits` builds each of its
        // layouts, and the button would be there twice.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.small))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.small))
        layout {
            Text("Visit history")
                .font(.headline)
                .foregroundStyle(.theme(.textPrimary))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)

            if count > PlaceVisitsCard.shownCount {
                Button(action: onSeeAll) {
                    Text("See all \(count)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.theme(.accent))
                        // One line is under 44 points tall. The shape to
                        // tap is taller than the line, and the header is
                        // as tall with the button as without it.
                        .padding(.vertical, Theme.Spacing.cardGap)
                        .contentShape(Rectangle())
                        .padding(.vertical, -Theme.Spacing.cardGap)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the visit history")
            }
        }
    }
}

struct PlaceVisitRow: View {
    @Environment(\.isOnScreen) private var isOnScreen

    let visit: Visit
    /// When its screen was drawn. A row handed the stay it already has is
    /// not written again: the line of a stay since lost, or of the day
    /// before New Year, would stay as it was first written.
    let now: Date

    var body: some View {
        // No line for a stay deleted elsewhere: its row is drawn again
        // before the list has let go of it.
        if let line = PlaceVisits.line(for: visit, now: now) {
            if line.isOpen {
                // "Since" and the length are of one moment.
                TimelineView(.animation(minimumInterval: 60, paused: !isOnScreen)) { context in
                    if let line = PlaceVisits.line(for: visit, now: context.date) {
                        PlaceVisitLineView(line: line)
                    }
                }
            } else {
                PlaceVisitLineView(line: line)
            }
        }
    }
}

private struct PlaceVisitLineView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let line: PlaceVisitLine

    var body: some View {
        // By text size and not by fit: each row would choose for itself,
        // and one card would hold both.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.small))
        layout {
            Text(line.when)
                .font(.subheadline)
                .foregroundStyle(.theme(.textPrimary))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(line.spokenWhen)

            if let length = line.length {
                Text(length)
                    .visitDurationStyle()
                    .fixedSize()
                    .accessibilityLabel(line.spokenLength ?? length)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
