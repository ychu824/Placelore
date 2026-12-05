import SwiftUI

/// A button inside a card. Plain, because a list row hands its taps to every
/// default-styled button in it.
struct CardActionButton: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isEnabled) private var isEnabled

    let title: LocalizedStringKey
    var systemImage: String?
    var isProminent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            label
                .font(.subheadline.weight(isProminent ? .semibold : .medium))
                .multilineTextAlignment(.leading)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.75)
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(.theme(isProminent ? .onAccent : .accent))
                .background(.theme(isProminent ? .accent : .fill), in: Capsule())
                .contentShape(Capsule())
                // A plain button does not dim itself while disabled.
                .opacity(isEnabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var label: some View {
        if let systemImage {
            Label(title, systemImage: systemImage)
        } else {
            Text(title)
        }
    }
}
