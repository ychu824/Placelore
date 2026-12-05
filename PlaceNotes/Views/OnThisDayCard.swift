import SwiftUI

/// The stay of an earlier year, on its day. Opens its place.
struct OnThisDayCard: View {
    let content: OnThisDayContent
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            OnThisDayLabel(content: content)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the place")
    }
}

private struct OnThisDayLabel: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let content: OnThisDayContent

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
                OnThisDayEyebrow(yearsAgo: content.yearsAgo)
                Text(content.placeName)
                    .font(.headline)
                    .foregroundStyle(.theme(.textPrimary))
                    .multilineTextAlignment(.leading)
                    .lineLimit(isStacked ? 3 : 2)
                if let note = content.note {
                    StayNoteLine(note: note, textLines: 2)
                } else {
                    Text(content.fallbackLine)
                        .font(.caption)
                        .foregroundStyle(.theme(.textSecondary))
                        .accessibilityLabel(content.spokenFallbackLine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let photo = content.photo {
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
