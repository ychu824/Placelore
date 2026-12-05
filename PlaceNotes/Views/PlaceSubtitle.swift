import SwiftUI

/// A place's category and where it is, under its name. Side by side on one
/// line; stacked at accessibility text sizes, where side by side leaves each
/// a few characters per line and they break inside words.
struct PlaceSubtitle: View {
    let category: String?
    let location: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 6))
        layout {
            if let category, !category.isEmpty {
                Text(PlaceCategorizer.localizedLabel(for: category))
                    .layoutPriority(1)
            }
            if let location, !location.isEmpty {
                Text(location)
            }
        }
        .font(.caption)
        .foregroundStyle(.theme(.textSecondary))
        .lineLimit(isStacked ? nil : 1)
    }
}
