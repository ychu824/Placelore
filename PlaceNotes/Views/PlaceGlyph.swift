import SwiftUI

/// The leading mark of a place row: its own emoji when the person chose one,
/// otherwise its category's symbol. The column grows with the text size, so
/// a large emoji is not squeezed into a width sized for the default.
struct PlaceGlyph: View {
    static let baseWidth: CGFloat = 28

    private let emoji: String?
    private let symbol: String
    private let tint: ThemeColor
    @ScaledMetric(relativeTo: .title3) private var width = PlaceGlyph.baseWidth

    init(place: Place) {
        emoji = place.customEmoji == nil ? nil : place.emoji
        symbol = PlaceCategorizer.icon(for: place.category)
        tint = .accent
    }

    init(category: String?, tint: ThemeColor = .accent) {
        emoji = nil
        symbol = PlaceCategorizer.icon(for: category)
        self.tint = tint
    }

    var body: some View {
        Group {
            if let emoji {
                Text(emoji)
            } else {
                Image(systemName: symbol)
                    .foregroundStyle(.theme(tint))
            }
        }
        .font(.title3)
        .frame(width: width)
        .accessibilityHidden(true)
    }
}
