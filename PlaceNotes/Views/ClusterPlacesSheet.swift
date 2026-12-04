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
                        Text(ranking.place.emoji)
                            .font(.title3)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(ranking.place.displayName)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                            Text("\(ranking.totalVisits) visits")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .navigationTitle(Text("\(rankings.count) places"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
