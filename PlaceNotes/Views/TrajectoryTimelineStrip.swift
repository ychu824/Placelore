import SwiftUI

struct TrajectoryTimelineStrip: View {
    let visits: [Visit]
    let selectedVisitID: Visit.ID?
    let onTapVisit: (Visit) -> Void

    private var rows: [VisitRow] {
        let placed = visits.compactMap { visit -> (Visit, Place)? in
            guard let place = visit.place else { return nil }
            return (visit, place)
        }
        return placed.enumerated().map { index, pair in
            let nextArrival = index + 1 < placed.count ? placed[index + 1].0.arrivalDate : nil
            return VisitRow(visit: pair.0, place: pair.1, nextArrival: nextArrival)
        }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(rows, id: \.visit.id) { row in
                    TimelineCard(
                        row: row,
                        isSelected: row.visit.id == selectedVisitID
                    ) {
                        onTapVisit(row.visit)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .frame(height: 88)
        // The strip is a fixed-height overlay on the map; past this size a
        // card can no longer hold a time on one line.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
    }
}

private struct VisitRow {
    let visit: Visit
    let place: Place
    let nextArrival: Date?
}

private struct TimelineCard: View {
    let row: VisitRow
    let isSelected: Bool
    let onTap: () -> Void

    private var arrivalString: String {
        DateText.time(row.visit.arrivalDate)
    }

    private var durationString: String {
        row.visit.effectiveDurationString(cappedAt: row.nextArrival)
    }

    private var spokenSummary: String {
        [row.place.displayName, arrivalString, durationString].joined(separator: ", ")
    }

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 4) {
                Text(row.place.emoji)
                    .font(.title2)
                Text(arrivalString)
                    .font(.caption.bold())
                    .foregroundStyle(.theme(.textPrimary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(durationString)
                    .font(.caption2)
                    .foregroundStyle(.theme(.textSecondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 84, height: 76)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spokenSummary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label {
                Text(spokenSummary)
            } icon: {
                Text(row.place.emoji)
            }
        }
    }
}
