import SwiftUI

struct FloatingTabBar: View {
    static let height: CGFloat = 64

    let selection: AppTab
    let onTap: (AppTab) -> Void
    let onCapture: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    TabBarItem(tab: tab, isSelected: tab == selection) {
                        onTap(tab)
                    }
                }
            }
            .padding(6)
            .frame(height: Self.height)
            .background(.regularMaterial, in: Capsule())
            .overlay {
                Capsule().strokeBorder(Color.theme(.cardBorder), lineWidth: 1)
            }
            .shadow(color: .theme(.cardShadow), radius: 12, x: 0, y: 4)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isTabBar)

            captureButton
        }
        .padding(.horizontal, 20)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var captureButton: some View {
        Button(action: onCapture) {
            Image(systemName: "camera.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.theme(.onAccent))
                .frame(width: 56, height: 56)
                .background(.theme(.accent), in: Circle())
                .shadow(color: .theme(.cardShadow), radius: 12, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Capture photo")
    }
}

/// Softens whatever scrolls behind the floating bar, so rows do not show
/// through the gaps around it.
struct TabBarScrim: View {
    var body: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .mask {
                LinearGradient(
                    stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.5)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct TabBarItem: View {
    let tab: AppTab
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 18, weight: .semibold))
                Text(tab.title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.theme(isSelected ? .accent : .textSecondary))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isSelected {
                    Capsule().fill(Color.theme(.fill))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tab.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label {
                Text(tab.title)
            } icon: {
                Image(systemName: tab.symbol)
            }
        }
    }
}
