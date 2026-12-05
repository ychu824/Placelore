import SwiftUI

/// Side by side, the figures leave a large-text name a few characters per
/// line and it breaks inside words, so at accessibility sizes they go under
/// the name.
struct PlaceRowLayout<Leading: View, Trailing: View>: View {
    private let glyph: PlaceGlyph
    private let leading: Leading
    private let trailing: (HorizontalAlignment) -> Trailing

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        glyph: PlaceGlyph,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: @escaping (HorizontalAlignment) -> Trailing
    ) {
        self.glyph = glyph
        self.leading = leading()
        self.trailing = trailing
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: Theme.Spacing.cardGap) {
                glyph
                VStack(alignment: .leading, spacing: 3) {
                    leading
                    trailing(.leading)
                }
            }
        } else {
            HStack(spacing: Theme.Spacing.cardGap) {
                glyph
                leading
                Spacer()
                trailing(.trailing)
            }
        }
    }
}
