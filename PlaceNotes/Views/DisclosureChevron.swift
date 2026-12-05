import SwiftUI

/// The arrow at the end of a row that opens something. Hidden from
/// VoiceOver: the row is already announced as a button, and the arrow read
/// out is noise after every one.
struct DisclosureChevron: View {
    var font: Font = .caption

    var body: some View {
        Image(systemName: "chevron.right")
            .font(font)
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}
