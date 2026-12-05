import SwiftUI

/// Stacks when one line cannot hold both parts: squeezed side by side, each
/// gets a few characters per line and breaks inside words.
struct PlaceSubtitle: View {
    let category: String?
    let location: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                parts
            }
            .lineLimit(1)
            VStack(alignment: .leading, spacing: 2) {
                parts
            }
        }
        .font(.caption)
        .foregroundStyle(.theme(.textSecondary))
    }

    @ViewBuilder
    private var parts: some View {
        if let category, !category.isEmpty {
            Text(PlaceCategorizer.localizedLabel(for: category))
        }
        if let location, !location.isEmpty {
            Text(location)
        }
    }
}
