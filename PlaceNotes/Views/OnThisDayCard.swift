import SwiftUI

/// The stay of an earlier year, on its day. Opens its place.
struct OnThisDayCard: View {
    let pick: OnThisDayPick
    let onOpen: (Place) -> Void

    var body: some View {
        // The delete of a stay draws its card again before the list has let
        // go of it.
        if pick.visit.isLive, let place = pick.visit.place, place.isLive {
            Button {
                onOpen(place)
            } label: {
                OnThisDayLabel(visit: pick.visit, place: place, yearsAgo: pick.yearsAgo)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the place")
        }
    }
}

private struct OnThisDayLabel: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let visit: Visit
    let place: Place
    let yearsAgo: Int

    private static let photoSide: CGFloat = 64

    var body: some View {
        // By text size and not by fit: beside the photo the lines are cut
        // short long before they stop fitting.
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.cardGap))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Spacing.cardGap))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                OnThisDayEyebrow(yearsAgo: yearsAgo)
                Text(place.displayName)
                    .font(.headline)
                    .foregroundStyle(.theme(.textPrimary))
                    .multilineTextAlignment(.leading)
                    .lineLimit(isStacked ? 3 : 2)
                if let note = StayEntries.note(for: visit) {
                    StayNoteLine(note: note)
                } else {
                    Text(OnThisDay.fallbackLine(for: visit))
                        .font(.caption)
                        .foregroundStyle(.theme(.textSecondary))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let photo = StayEntries.firstPhoto(for: visit) {
                PhotoThumbnailView(filename: photo)
                    .frame(width: Self.photoSide, height: Self.photoSide)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                    .accessibilityHidden(true)
            }
        }
        .padding(Theme.Spacing.cardPadding)
        .themeCard()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct OnThisDayEyebrow: View {
    let yearsAgo: Int

    var body: some View {
        // Two texts: read as one, the dot between them is spoken. On two
        // lines when one does not hold both.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                title
                Text(verbatim: "·")
                    .accessibilityHidden(true)
                years
            }
            .lineLimit(1)
            VStack(alignment: .leading, spacing: 0) {
                title
                years
            }
            .lineLimit(2)
        }
        .font(.caption.weight(.semibold))
        .textCase(.uppercase)
        .foregroundStyle(.theme(.accent))
    }

    private var title: some View {
        Text("On this day")
    }

    private var years: some View {
        Text(OnThisDay.yearsAgoText(yearsAgo))
    }
}
