import SwiftUI

/// Lists the places of a map cluster that zooming in cannot separate.
struct ClusterPlacesSheet: View {
    let rankings: [PlaceRanking]
    let onSelect: (Place) -> Void

    var body: some View {
        NavigationStack {
            List(rankings.mostVisitedFirst) { ranking in
                Button {
                    onSelect(ranking.place)
                } label: {
                    HStack(spacing: 12) {
                        PlaceGlyph(mapMarkOf: ranking.place)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(ranking.place.displayName)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.theme(.textPrimary))
                            Text("\(ranking.totalVisits) visits")
                                .font(.caption)
                                .foregroundStyle(.theme(.textSecondary))
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                }
                .themeListRow()
            }
            .themeListGround()
            .navigationTitle(Text("\(rankings.count) places"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
